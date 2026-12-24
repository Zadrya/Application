// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/features/surfaces/application/surface_content_provider.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_file_rule.dart';

part 'surface_writer.g.dart';

/// Keeps the file the widgets read up to date, and is the only one that calls
/// [SurfaceStore.write]
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
/// to date").
///
/// It works only while the launch is ready: a file found before the onboarding
/// is done is of an earlier journal (ADR 0057), so nothing may write one then.
/// It asks whether a widget that shows the file is installed each time the
/// launch becomes ready, when the app comes back, and before every write;
/// without one it reads nothing of the journal. [surfaceStepFor] decides what
/// happens to the file.
///
/// Nothing waits for it, and no failure is logged or shown. `ZadryaApp` keeps
/// it for the whole run.
@Riverpod(keepAlive: true)
class SurfaceWriter extends _$SurfaceWriter {
  /// How long a new content waits for the changes that come with it.
  static const burst = Duration(milliseconds: 300);

  /// When a step that failed, or an answer that did not come, is tried again.
  /// The last wait repeats while the app runs, and any other reason to look
  /// at the file begins again with the first.
  static const retries = [
    Duration(seconds: 5),
    Duration(seconds: 30),
    Duration(minutes: 2),
  ];

  /// How long the system may take to say whether a widget is installed: names
  /// that were hidden wait for it.
  static const presenceLimit = Duration(seconds: 2);

  late SurfaceStore _store;
  late WorkInFlight _work;

  /// One number for each time the launch is ready, or leaves it: work of an
  /// earlier one never begins another write.
  int _run = 0;

  /// What is listened to while the launch is ready, or null.
  List<ProviderSubscription<Object?>>? _watched;

  /// Only while a widget is installed.
  ProviderSubscription<SurfaceContent?>? _content;

  /// Only what a call of this run of the launch confirmed: what an earlier
  /// process meant to write may never have been written.
  SurfaceFileState _file = const FileUnknown();
  Future<void> _last = Future.value();

  /// Whether a pass waits for its turn: it sees every change until then.
  bool _isQueued = false;
  Timer? _burst;
  Timer? _end;
  Timer? _retry;
  int _retried = 0;

  @override
  void build() {
    _store = ref.watch(surfaceStoreProvider);
    _work = ref.watch(workInFlightProvider);
    ref.onDispose(_work.register(stop));
    // Not `ref.listen`: Riverpod pauses it while nothing listens to this
    // notifier.
    final launch = ref.container.listen(
      launchControllerProvider,
      (_, launch) => _follow(launch),
      fireImmediately: true,
    );
    // Also after the app was only hidden: the user may have added a widget, or
    // removed the last one.
    final lifecycle = AppLifecycleListener(onShow: _refresh);
    ref.onDispose(() {
      launch.close();
      lifecycle.dispose();
      _close();
    });
  }

  /// The [StopWork] of the wipe: begins nothing more, and completes once the
  /// store has answered the last write, so that nothing is queued on the
  /// platform either. The wipe then deletes the file. Without an answer it
  /// never completes: the wipe waits [WorkInFlight.timeout], deletes the key
  /// and the files all the same, and ends as unfinished, for the next start to
  /// finish.
  Future<void> stop() {
    _close();
    return _last;
  }

  void _follow(LaunchState launch) {
    _close();
    if (launch is! LaunchReady) return;
    final run = _run;
    // The providers over the launch are told of it after this, or before.
    scheduleMicrotask(() {
      if (run == _run) _open();
    });
  }

  void _open() {
    final container = ref.container;
    _file = const FileUnknown();
    _watched = [
      // First: the two after it pause it each time they rebuild.
      container.listen(hideSubstanceNamesSettingProvider, (_, _) {}),
      // At once: names that are hidden now do not wait for the content.
      for (final names in [
        substanceNamesVisibleProvider,
        substanceNamesDecidedProvider,
      ])
        container.listen(names, (_, _) => _sync(), onError: (_, _) => _sync()),
      container.listen(languagePreferenceSettingProvider, (_, _) => _again()),
    ];
    _sync();
  }

  void _close() {
    _run++;
    _isQueued = false;
    _burst?.cancel();
    _burst = null;
    _retry?.cancel();
    _watched?.forEach((subscription) => subscription.close());
    _watched = null;
    _unfollowContent();
  }

  /// The app came back.
  void _refresh() {
    if (_watched == null) return;
    if (_content != null) {
      ref.container.read(surfaceContentProvider.notifier).refresh();
    }
    _sync();
  }

  /// The content may be another one now.
  void _again() {
    if (_content != null) ref.container.invalidate(surfaceContentProvider);
  }

  void _followContent() {
    if (_content != null) return;
    _content = ref.container.listen(
      surfaceContentProvider,
      (_, content) => _contentChanged(content),
      // Never its text, which can hold a name.
      onError: (_, _) => _sync(),
      fireImmediately: true,
    );
  }

  void _unfollowContent() {
    _content?.close();
    _content = null;
    _end?.cancel();
  }

  void _contentChanged(SurfaceContent? content) {
    _end?.cancel();
    if (content == null) return;
    if (content is ActiveContent) {
      // Another experience may still be active then.
      final left = content.showUntil.difference(ref.read(clockProvider).now());
      _end = Timer(
        left < const Duration(seconds: 1) ? const Duration(seconds: 1) : left,
        _again,
      );
    }
    _burst ??= Timer(burst, _sync);
  }

  /// Brings the file up to date, after what is under way.
  void _sync({bool isRetry = false}) {
    if (_watched == null) return;
    if (!isRetry) _retried = 0;
    _burst?.cancel();
    _burst = null;
    _retry?.cancel();
    if (_isQueued) return;
    _isQueued = true;
    final run = _run;
    _last = _last.then((_) async {
      if (_isStopped(run)) return;
      _isQueued = false;
      var isDone = false;
      try {
        isDone = await _pass(run);
      } on Object {
        // Never its text. A pass that failed is tried again, and [_last] never
        // fails: no later pass would run, and the stop would never end well.
      }
      if (isDone || _isStopped(run)) return;
      _retry?.cancel();
      _retry = Timer(retries[_retried], () {
        if (_retried < retries.length - 1) _retried++;
        _sync(isRetry: true);
      });
    });
  }

  bool _isStopped(int run) => run != _run || _work.isHeld || !ref.mounted;

  /// One step. False, or an error, when it has to be tried again.
  Future<bool> _pass(int run) async {
    final (widgets: presence, :hasFile) = await _presence();
    if (_isStopped(run)) return true;
    // Removing the last widget deletes it on Android without the app: one that
    // was placed again since would stay empty.
    if (hasFile == false && _file is FileHolds) _file = const NoFile();
    switch (presence) {
      case WidgetPresence.installed:
        _followContent();
      case WidgetPresence.none:
        _unfollowContent();
      case WidgetPresence.unknown:
        break;
    }
    // Read now, not when the pass was asked for: the latest wins.
    final (:content, :hasFailed) = _readContent();
    final step = surfaceStepFor(
      presence: presence,
      namesVisible: _readNamesVisible(),
      content: content,
      file: _file,
    );
    var isDone = presence != WidgetPresence.unknown && !hasFailed;
    switch (step) {
      case KeepFile():
        break;
      case DeleteFile():
        isDone = await _delete() && isDone;
      case WriteFile(:final content):
        final write = await _write(content);
        isDone = write == _Write.done && isDone;
        // What was there before may be left, with a name that is hidden now.
        if (write == _Write.failed && !_isStopped(run)) await _delete();
    }
    return isDone;
  }

  /// The content now. One that failed is not known, which leaves the rule free
  /// to take a hidden name off.
  ({SurfaceContent? content, bool hasFailed}) _readContent() {
    try {
      return (content: _content?.read(), hasFailed: false);
    } on Object {
      return (content: null, hasFailed: true);
    }
  }

  /// Whether names may be shown, or null before that is known. An error hides
  /// them.
  bool? _readNamesVisible() {
    final container = ref.container;
    try {
      return container.read(substanceNamesDecidedProvider)
          ? container.read(substanceNamesVisibleProvider)
          : null;
    } on Object {
      return false;
    }
  }

  Future<SurfacePresence> _presence() async {
    try {
      return await _store.widgets().timeout(presenceLimit);
    } on Object {
      return (widgets: WidgetPresence.unknown, hasFile: null);
    }
  }

  Future<_Write> _write(SurfaceContent content) async {
    _file = const FileUnknown();
    try {
      await _store.write(content);
    } on Object catch (error) {
      // Never its text, and never as a success.
      return error is SurfaceStoreException &&
              error.failure == SurfaceStoreFailure.notDrawn
          ? _Write.notDrawn
          : _Write.failed;
    }
    _file = FileHolds(content);
    return _Write.done;
  }

  Future<bool> _delete() async {
    _file = const FileUnknown();
    try {
      // Every answer by name, so that a new one has to be decided here.
      switch (await _store.delete()) {
        case SurfaceDeletion.done:
          _file = const NoFile();
          return true;
        // A widget may still show the last content: the file stays unknown, so
        // that the next pass asks again.
        case SurfaceDeletion.outOfReach || SurfaceDeletion.notDrawn:
          return false;
      }
    } on Object {
      return false;
    }
  }
}

/// How a write ended.
enum _Write {
  /// The file holds the content, and every widget was given it.
  done,

  /// The file holds the content, but a widget may show the one before. It is
  /// written again; deleting it would only empty the other widgets.
  notDrawn,

  /// The file before it may be left.
  failed,
}
