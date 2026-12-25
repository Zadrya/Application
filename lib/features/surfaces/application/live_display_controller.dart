// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/features/surfaces/application/surface_content_provider.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/live_display_record.dart';
import 'package:zadrya/features/surfaces/domain/live_display_rule.dart';

export 'package:zadrya/features/surfaces/data/live_display_port.dart'
    show LiveDisplayState;

part 'live_display_controller.g.dart';

/// Keeps the live display up to date, and is the only one that starts,
/// changes or ends it, apart from the wipe (docs/adr/0062-live-display.md,
/// "The controller"). [liveDisplayPlanFor] decides each step.
///
/// Its state is what the system said last, or null while it has said nothing:
/// the question and the row in Settings exist only where there can be a live
/// display.
///
/// While no journal is open yet, or none any more, it only ends what a wipe
/// may have left. Everything else needs a ready launch, and reads nothing of
/// the journal until the user has asked for a live display and the system has
/// one. Nothing waits for it, and no failure is logged. `ZadryaApp` keeps it
/// for the whole run.
@Riverpod(keepAlive: true)
class LiveDisplayController extends _$LiveDisplayController {
  /// How long a new content waits for the changes that come with it.
  static const burst = Duration(milliseconds: 300);

  /// When a call that failed, or an answer that did not come, is tried again.
  /// The last wait repeats while the app runs, and any other reason to look
  /// begins again with the first.
  static const retries = [
    Duration(seconds: 5),
    Duration(seconds: 30),
    Duration(minutes: 2),
  ];

  /// How long the system may take to say what is on show: names that were
  /// hidden wait for it.
  static const lookLimit = Duration(seconds: 2);

  /// When it looks again for one that a wipe may have left, after the first
  /// look: iOS can list one late (docs/adr/0057-ios-widget-extension.md).
  static const leftoverLooks = [Duration(seconds: 3), Duration(seconds: 10)];

  late LiveDisplayPort _port;
  late WorkInFlight _work;

  /// One number for each time the launch is ready, or leaves it: work of an
  /// earlier one never begins another call.
  int _run = 0;

  /// What is listened to while the launch is ready, or null.
  List<ProviderSubscription<Object?>>? _watched;

  /// Only while the user wants a live display and there can be one.
  ProviderSubscription<SurfaceContent?>? _content;

  /// Only what a call of this run of the launch confirmed.
  LiveDisplayHeld _held = const HeldUnknown();

  /// Null until it has been read, once for each run.
  LiveDisplayRecord? _record;

  /// Whether what [_record] will say of the one on show is over: it was ended
  /// before the record could be read.
  bool _isShownOver = false;

  /// What the database holds of [_record].
  LiveDisplayRecord? _stored;

  /// Whether the user has just turned it on, so that the system may ask.
  bool _mayAsk = false;

  /// Whether that has been done, and the system has not yet said what came of
  /// it.
  bool _hasAsked = false;

  /// Who waits for what comes of the next yes ([isNextYesForbidden]).
  Completer<bool>? _nextYes;
  Future<void> _last = Future.value();

  /// Whether a pass waits for its turn: it sees every change until then.
  bool _isQueued = false;
  Timer? _burst;
  Timer? _end;
  Timer? _retry;
  int _retried = 0;

  /// Whether the launch is where no journal is open: nothing may be on show.
  bool _hasNoJournal = false;
  Timer? _leftover;

  @override
  LiveDisplayState? build() {
    _port = ref.watch(liveDisplayPortProvider);
    _work = ref.watch(workInFlightProvider);
    ref.onDispose(_work.register(stop));
    // Not `ref.listen`: Riverpod pauses it while nothing listens to this
    // notifier.
    final launch = ref.container.listen(
      launchControllerProvider,
      (_, launch) => _follow(launch),
      fireImmediately: true,
    );
    final lifecycle = AppLifecycleListener(
      onShow: _refresh,
      // One only starts in the foreground, which comes after `onShow`.
      onResume: _sync,
    );
    ref.onDispose(() {
      launch.close();
      lifecycle.dispose();
      _close();
    });
    return null;
  }

  /// The [StopWork] of the wipe: begins nothing more, and completes once the
  /// system has answered the last call. The wipe then ends the live display.
  /// Without an answer it never completes: the wipe waits
  /// [WorkInFlight.timeout], deletes the key and the files all the same, and
  /// ends as unfinished, for the next start to finish.
  Future<void> stop() {
    _close();
    return _last;
  }

  /// Completes once the user has turned the live display on, and has answered
  /// the question of the system, if there is one: whether the phone does not
  /// allow it. To be called before the yes is stored. False when the launch
  /// ends first, when it is asked again, or after [forgetNextYes]. It does
  /// not complete without a yes.
  Future<bool> isNextYesForbidden() {
    _settleNextYes(isForbidden: false);
    return (_nextYes = Completer<bool>()).future;
  }

  /// Ends the wait of [isNextYesForbidden]: that yes was not stored, so a later
  /// one is not its own.
  void forgetNextYes() => _settleNextYes(isForbidden: false);

  void _settleNextYes({required bool isForbidden}) {
    _nextYes?.complete(isForbidden);
    _nextYes = null;
  }

  void _follow(LaunchState launch) {
    _close();
    if (launch is LaunchWelcome || launch is LaunchChoice) {
      _hasNoJournal = true;
      _endLeftover();
    }
    if (launch is! LaunchReady) return;
    final run = _run;
    // The providers over the launch are told of it after this, or before.
    scheduleMicrotask(() {
      if (run == _run) _open();
    });
  }

  void _open() {
    final container = ref.container;
    _held = const HeldUnknown();
    _record = null;
    _isShownOver = false;
    _stored = null;
    _mayAsk = false;
    _watched = [
      // First: the two after it pause it each time they rebuild.
      container.listen(hideSubstanceNamesSettingProvider, (_, _) {}),
      // At once: names that are hidden now do not wait for the content.
      for (final names in [
        substanceNamesVisibleProvider,
        substanceNamesDecidedProvider,
      ])
        container.listen(names, (_, _) => _sync(), onError: (_, _) => _sync()),
      container.listen<AsyncValue<SettingRead<bool>>>(
        liveDisplayWantedSettingProvider,
        (before, now) {
          // Only the user turns it on while the app runs. A read that failed
          // says nothing of what was wanted.
          final wasNotWanted = switch (_wishOf(before)) {
            LiveDisplayWish.no => true,
            LiveDisplayWish.none => !before!.hasError,
            LiveDisplayWish.yes || LiveDisplayWish.unread => false,
          };
          if (wasNotWanted && _wishOf(now) == LiveDisplayWish.yes) {
            _mayAsk = true;
          }
          _sync();
        },
      ),
    ];
    _sync();
  }

  void _close() {
    _run++;
    _isQueued = false;
    _hasAsked = false;
    _settleNextYes(isForbidden: false);
    _burst?.cancel();
    _burst = null;
    _retry?.cancel();
    _hasNoJournal = false;
    _leftover?.cancel();
    _watched?.forEach((subscription) => subscription.close());
    _watched = null;
    _unfollowContent();
  }

  /// The app came back.
  void _refresh() {
    if (_hasNoJournal) _endLeftover();
    if (_watched == null) return;
    if (_content != null) {
      ref.container.read(surfaceContentProvider.notifier).refresh();
    }
    _sync();
  }

  /// Without a journal: ends what is on show, and looks again after
  /// [leftoverLooks]. Reads nothing of the app, and tells nobody.
  void _endLeftover([int looks = 0]) {
    _leftover?.cancel();
    _leftover = looks == leftoverLooks.length
        ? null
        : Timer(leftoverLooks[looks], () => _endLeftover(looks + 1));
    if (_isQueued) return;
    _isQueued = true;
    final run = _run;
    _last = _last.then((_) async {
      if (_isStopped(run)) return;
      _isQueued = false;
      final state = await _look();
      if (_isStopped(run)) return;
      switch (state) {
        case LiveDisplayState.unsupported:
          _leftover?.cancel();
        case LiveDisplayState.onShow || LiveDisplayState.endedBySystem:
          // One that fails is ended by a later look, or not at all.
          await _called(_port.end);
        case LiveDisplayState.notAllowed ||
            LiveDisplayState.nothing ||
            LiveDisplayState.endedByUser ||
            LiveDisplayState.unknown:
          break;
      }
    });
  }

  void _followContent() {
    _content ??= ref.container.listen(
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
        () {
          if (_content != null) {
            ref.container.invalidate(surfaceContentProvider);
          }
          // Not only once the next content is there: this one is over.
          _sync();
        },
      );
    }
    _burst ??= Timer(burst, _sync);
  }

  /// Brings the live display up to date, after what is under way.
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
    // Also without an answer: iOS may list one only after a wipe was reported
    // as complete (docs/adr/0062-live-display.md, "What a wipe may leave").
    var state = await _look();
    if (_isStopped(run)) return true;
    if (state != LiveDisplayState.unknown) this.state = state;
    if (state == LiveDisplayState.unsupported) {
      _unfollowContent();
      return true;
    }
    final isWanted =
        _wishOf(ref.container.read(liveDisplayWantedSettingProvider)) ==
        LiveDisplayWish.yes;
    if (_mayAsk && isWanted && state != LiveDisplayState.unknown) {
      _mayAsk = false;
      _hasAsked = true;
      if (state == LiveDisplayState.notAllowed) {
        await _ask();
        if (_isStopped(run)) return true;
        state = await _look();
        if (_isStopped(run)) return true;
        if (state != LiveDisplayState.unknown) this.state = state;
      }
    }
    if (_hasAsked && state != LiveDisplayState.unknown) {
      _hasAsked = false;
      // Read again: it may have been turned off since the question.
      final isStillWanted =
          _wishOf(ref.container.read(liveDisplayWantedSettingProvider)) ==
          LiveDisplayWish.yes;
      _settleNextYes(
        isForbidden: isStillWanted && state == LiveDisplayState.notAllowed,
      );
    }
    if (_record == null) {
      final record = await _readRecord();
      if (_isStopped(run)) return true;
      _stored = record;
      _record = _isShownOver ? record?.withShown(null) : record;
    }
    if (!isWanted || state == LiveDisplayState.notAllowed) {
      _unfollowContent();
    } else {
      _followContent();
    }
    if (state != LiveDisplayState.onShow && state != LiveDisplayState.unknown) {
      if (state != LiveDisplayState.endedBySystem) _held = const HeldNothing();
    } else if (state == LiveDisplayState.onShow && _held is HeldNothing) {
      _held = const HeldUnknown();
    }
    final areNamesHidden = await _areNamesHiddenInJournal();
    if (_isStopped(run)) return true;
    // Read now, not when the pass was asked for: the latest wins.
    final container = ref.container;
    final now = container.read(clockProvider).now();
    final (:content, :hasFailed) = _readContent();
    final record = _record;
    final plan = liveDisplayPlanFor(
      now: now,
      wish: _wishOf(container.read(liveDisplayWantedSettingProvider)),
      namesVisible: areNamesHidden ?? true ? false : _readNamesVisible(),
      content: content,
      // One that was ended by hand may be in a record that cannot be read:
      // nothing starts, as when the system does not answer.
      state: record == null ? LiveDisplayState.unknown : state,
      held: _held,
      record: record ?? LiveDisplayRecord.empty,
      maxLife: _port.maxLife,
      isInForeground: _isInForeground,
    );
    if (record != null) _record = plan.record;
    var isDone =
        record != null &&
        state != LiveDisplayState.unknown &&
        !hasFailed &&
        areNamesHidden != null;
    switch (plan.step) {
      case KeepDisplay():
        break;
      case EndDisplay():
        isDone = await _endDisplay() && isDone;
      case StartDisplay(:final content):
        isDone = await _start(content, now, run, state) && isDone;
      case UpdateDisplay(:final content):
        isDone = await _update(content, now, run) && isDone;
    }
    if (_isStopped(run)) return true;
    return await _storeRecord() && isDone;
  }

  /// Whether [content] may be given to the system now. When it has a name and
  /// the one on show has none, the note of it is stored first: an app killed
  /// before it hears that the name is on the screen, or that hears of a failure
  /// although it is, still knows that it may be there.
  Future<bool> _mayGive(ActiveContent content, int run) async {
    if (content is! ActiveWithNames) return true;
    final shown = _record?.shown;
    if (shown != null) _record = _record!.withShown(shown.withName());
    if (!await _storeRecord()) return false;
    if (_isStopped(run)) return false;
    // Hidden meanwhile: the next pass is on its way.
    return await _areNamesHiddenInJournal() == false &&
        !_isStopped(run) &&
        (_readNamesVisible() ?? false);
  }

  /// Whether the database says that names are hidden. The answer without names
  /// stores two settings at once, and the providers can tell of the wish for a
  /// live display before they tell of the names. Null when it cannot be read,
  /// which hides them.
  Future<bool?> _areNamesHiddenInJournal() async {
    try {
      return (await ref.container
              .read(settingsRepositoryProvider)
              .read(SettingKey.hideSubstanceNames))
          .value;
    } on Object {
      return null;
    }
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

  Future<LiveDisplayState> _look() async {
    try {
      return await _port.look().timeout(lookLimit);
    } on Object {
      return LiveDisplayState.unknown;
    }
  }

  Future<void> _ask() async {
    try {
      await _port.askPermission();
    } on Object {
      // What the system says next is what counts.
    }
    try {
      // On Android it is the permission of the reminders too, and its dialog
      // only pauses the app, which is no reason of theirs to plan again.
      ref.container.read(reminderSchedulerProvider.notifier).planAgain();
    } on Object {
      // The next reason to plan does it.
    }
  }

  Future<bool> _start(
    ActiveContent content,
    DateTime now,
    int run,
    LiveDisplayState state,
  ) async {
    if (!await _mayGive(content, run)) return false;
    switch (await _called(() => _port.start(content))) {
      case LiveDisplayResult.done:
        _shows(content, ShownDisplay.of(content, startedAt: now));
        return true;
      case final result &&
          (LiveDisplayResult.refused || LiveDisplayResult.notAllowed):
        // The next return to the app tries again, not a timer: the system said
        // no. What is on the screen is still as it was before.
        if (_isStopped(run)) return true;
        if (state == LiveDisplayState.onShow &&
            result == LiveDisplayResult.refused) {
          return await _update(content, now, run);
        }
        return state != LiveDisplayState.onShow &&
                state != LiveDisplayState.endedBySystem ||
            await _endDisplay();
      case LiveDisplayResult.gone || LiveDisplayResult.failed:
        if (!_isStopped(run)) await _endDisplay();
        return false;
    }
  }

  Future<bool> _update(ActiveContent content, DateTime now, int run) async {
    if (!await _mayGive(content, run)) return false;
    switch (await _called(() => _port.update(content))) {
      case LiveDisplayResult.done:
        // One of an earlier process that nothing is remembered of may have
        // lived for hours: it is renewed first where that matters.
        final startedAt = _record!.shown?.startedAt ?? now;
        _shows(content, ShownDisplay.of(content, startedAt: startedAt));
        return true;
      case LiveDisplayResult.gone:
        // Looked at again, to learn why.
        return false;
      case LiveDisplayResult.notAllowed:
        return _isStopped(run) || await _endDisplay();
      case LiveDisplayResult.refused || LiveDisplayResult.failed:
        // What was there before may be left, with a name that is hidden now.
        if (!_isStopped(run)) await _endDisplay();
        return false;
    }
  }

  Future<bool> _endDisplay() async {
    switch (await _called(_port.end)) {
      case LiveDisplayResult.done || LiveDisplayResult.gone:
        _held = const HeldNothing();
        _record = _record?.withShown(null);
        _isShownOver = true;
        return true;
      case LiveDisplayResult.notAllowed ||
          LiveDisplayResult.refused ||
          LiveDisplayResult.failed:
        return false;
    }
  }

  void _shows(ActiveContent content, ShownDisplay shown) {
    _held = HeldContent(content);
    _record = _record!.withShown(shown);
    state = LiveDisplayState.onShow;
  }

  /// Never the text of an error, and never an error as a success.
  Future<LiveDisplayResult> _called(
    Future<LiveDisplayResult> Function() call,
  ) async {
    _held = const HeldUnknown();
    try {
      final result = await call();
      if (result == LiveDisplayResult.notAllowed) {
        state = LiveDisplayState.notAllowed;
      }
      return result;
    } on Object {
      return LiveDisplayResult.failed;
    }
  }

  /// Null when it cannot be read, which is tried again.
  Future<LiveDisplayRecord?> _readRecord() async {
    try {
      final repository = ref.container.read(settingsRepositoryProvider);
      return (await repository.read(SettingKey.liveDisplayRecord)).value;
    } on Object {
      return null;
    }
  }

  Future<bool> _storeRecord() async {
    final record = _record;
    if (record == null || record == _stored) return true;
    try {
      await ref.container
          .read(settingsRepositoryProvider)
          .write(SettingKey.liveDisplayRecord, record);
    } on Object {
      return false;
    }
    _stored = record;
    return true;
  }

  static bool get _isInForeground =>
      switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed => true,
        _ => false,
      };
}

/// What the user answered. Only a stored answer is one.
LiveDisplayWish _wishOf(AsyncValue<SettingRead<bool>>? read) {
  if (read == null || read.isLoading) return LiveDisplayWish.unread;
  if (read.hasError || !read.hasValue) {
    return read.hasError ? LiveDisplayWish.none : LiveDisplayWish.unread;
  }
  final SettingRead(:value, :source) = read.requireValue;
  if (source != SettingSource.stored) return LiveDisplayWish.none;
  return value ? LiveDisplayWish.yes : LiveDisplayWish.no;
}
