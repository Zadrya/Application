// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/surfaces/data/surface_record.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';
import 'package:zadrya/features/surfaces/domain/surface_file_rule.dart';

export 'package:zadrya/features/surfaces/domain/surface_file_rule.dart'
    show WidgetPresence;

part 'surface_store.g.dart';

/// Why the shared file is not as it was asked to be.
///
/// The iOS handler (`ios/Runner/SurfaceStore.swift`) sends the same names as
/// [PlatformException.code].
enum SurfaceStoreFailure {
  /// The system gave no directory to share with the widgets: nothing was
  /// written, and nothing is known about an earlier file.
  noContainer,

  /// The directory could not be excluded from backups (ADR 0012): nothing was
  /// written, and nothing is left there.
  notExcluded,

  /// The file could not be written: nothing is left there, not even the
  /// content before.
  writeFailed,

  /// Something could not be deleted, and may still be there.
  deleteFailed,

  /// The platform did not answer as expected: something may be there.
  unavailable,

  /// The app's own record that a file may exist ([SurfaceRecord]) could not be
  /// written, so the write did not start.
  notRecorded,

  /// The file was written, but the system did not take a new drawing of a
  /// widget, which may show the content before, with a name that is hidden by
  /// now.
  notDrawn,
}

/// What [SurfaceStore.delete] achieved.
enum SurfaceDeletion {
  /// There is no file.
  done,

  /// A file may be left. On iOS it is in a container that the system does not
  /// give this build, in this process nor in an earlier one; or in this one
  /// alone, when no note could be left for a later one. Until a start finds the
  /// container again, only removing the app deletes it.
  outOfReach,

  /// There is no file, but the system did not take a new drawing of a widget,
  /// which may still show the last content. Another try can help, and so does
  /// removing the widget.
  notDrawn,
}

/// What [SurfaceStore.widgets] answers. `hasFile` is null when the platform
/// does not say: that is no reason to believe anything else about the file.
typedef SurfacePresence = ({WidgetPresence widgets, bool? hasFile});

/// The shared file could not be written, protected or deleted. It carries
/// nothing of the content, nor of the platform's error.
final class SurfaceStoreException implements Exception {
  /// Creates the error.
  const new(this.failure);

  /// What went wrong.
  final SurfaceStoreFailure failure;

  @override
  String toString() => 'SurfaceStoreException(${failure.name})';
}

/// The one file the app shares with its widgets, outside the encrypted
/// database (docs/adr/0057-ios-widget-extension.md).
///
/// It decides nothing: whoever writes must first meet the conditions of ADR
/// 0053 (Conditions for storing it), above all that a widget is installed.
abstract interface class SurfaceStore {
  /// The implementation for [platform] (default: the current one).
  factory forPlatform([TargetPlatform? platform]) =>
      switch (platform ?? defaultTargetPlatform) {
        TargetPlatform.iOS => MethodChannelSurfaceStore(),
        TargetPlatform.android => PrivateSurfaceStore(),
        _ => const NoSurfaceStore(),
      };

  /// Replaces the file with [content], in a directory excluded from backups,
  /// and has the widgets drawn again. Records first that a file may exist, and
  /// writes nothing if it cannot. Throws a [SurfaceStoreException].
  Future<void> write(SurfaceContent content);

  /// Excludes the directory from backups again, if there is one; every start
  /// calls it (ADR 0012). A directory that cannot be excluded is deleted, and
  /// so is a file that an earlier [delete] could not reach.
  ///
  /// Throws a [SurfaceStoreException] when a file may be left unprotected,
  /// also when the platform gave no clear answer. No container is a clear
  /// one, and not a failure: a build without the app group has to start.
  Future<void> protect();

  /// Deletes the file and its directory, and has the widgets drawn again.
  ///
  /// Throws a [SurfaceStoreException] when something may be left and another
  /// try can help. [SurfaceStoreFailure.noContainer] asks for a new process:
  /// if that one finds no container either, the answer is
  /// [SurfaceDeletion.outOfReach], so that nobody waits for ever. It is the
  /// answer at once when no note can be left for that process.
  Future<SurfaceDeletion> delete();

  /// Tries once more to delete the file of an earlier journal, while there is
  /// no journal that could have written one, and answers what may be left of
  /// it. A recorded file is noted before it tries, so that a later [protect]
  /// deletes the file and does not take it for the one of a new journal, also
  /// when the platform never answers or the app is killed meanwhile. No
  /// answer in time is what the platform can leave behind. Never throws.
  Future<SurfaceDeletion> deleteOld();

  /// Whether a widget that shows the file is installed, and whether there is a
  /// file. Never throws.
  Future<SurfacePresence> widgets();
}

/// The iOS implementation, over the `io.github.zadrya.app/surfaces` channel.
final class MethodChannelSurfaceStore implements SurfaceStore {
  /// Creates the implementation. [_timeout] is how long [widgets]
  /// and [deleteOld] wait. There
  /// is one instance in a process ([surfaceStoreProvider]).
  new({
    this._record = const SurfaceRecord.forApp(),
    this._timeout = const Duration(seconds: 10),
  });

  /// The name of the platform channel, shared with the Swift handler.
  static const channelName = 'io.github.zadrya.app/surfaces';

  static const _channel = MethodChannel(channelName);

  final SurfaceRecord _record;
  final Duration _timeout;

  /// The last call that has to end before the next begins: a delete must not
  /// remove the record of a write that came after it. The Swift side runs one
  /// at a time too, so this holds up nothing that would not wait there.
  Future<void> _last = Future.value();

  /// Whether this process is the one that could not delete a file that may
  /// exist, and noted it. Only the answer of another process, after it, ends
  /// the matter.
  bool _missedHere = false;

  @override
  Future<void> write(SurfaceContent content) => _inTurn(() async {
    final said = await _record.read();
    // Every time: an earlier record may never have reached the disk, or may
    // say that the file is out of reach.
    try {
      await _record.markMayExist();
    } on Exception {
      throw const SurfaceStoreException(SurfaceStoreFailure.notRecorded);
    }
    try {
      await _call('write', encodeSurfaceContent(content));
    } on SurfaceStoreException catch (error) {
      if (said == SurfaceRecordState.none &&
          error.failure == SurfaceStoreFailure.noContainer) {
        // The handler looks for the container before it writes anything, so
        // there is still no file, and nothing for a wipe to warn about.
        try {
          await _record.remove();
        } on Exception {
          // At worst a wipe says that a file may be left.
        }
      }
      rethrow;
    }
  });

  @override
  Future<void> protect() => _inTurn(() async {
    if (await _record.read() == SurfaceRecordState.outOfReach) {
      // What it speaks of should have been deleted: a wipe may have told the
      // user that it could not.
      try {
        await _deleteAndForget();
      } on SurfaceStoreException catch (error) {
        if (error.failure != SurfaceStoreFailure.noContainer) rethrow;
      }
      return;
    }
    try {
      await _call('protect');
    } on SurfaceStoreException catch (error) {
      if (error.failure != SurfaceStoreFailure.noContainer) rethrow;
    }
  });

  @override
  Future<SurfaceDeletion> delete() => _inTurn(() async {
    try {
      await _deleteAndForget();
      return SurfaceDeletion.done;
    } on SurfaceStoreException catch (error) {
      if (error.failure != SurfaceStoreFailure.noContainer) rethrow;
      switch (await _record.read()) {
        case SurfaceRecordState.none:
          return SurfaceDeletion.done;
        case SurfaceRecordState.outOfReach when !_missedHere:
          return SurfaceDeletion.outOfReach;
        case SurfaceRecordState.mayExist || SurfaceRecordState.outOfReach:
          _missedHere = true;
          if (await _noteOutOfReach()) rethrow;
          // No later process can know that this one tried.
          return SurfaceDeletion.outOfReach;
      }
    }
  });

  @override
  Future<SurfaceDeletion> deleteOld() => _inTurn(() async {
    final said = await _record.read();
    if (said == SurfaceRecordState.none) return SurfaceDeletion.done;
    final isNoted =
        said == SurfaceRecordState.outOfReach || await _noteOutOfReach();
    try {
      await _deleteAndForget();
      return SurfaceDeletion.done;
    } on SurfaceStoreException {
      if (said == SurfaceRecordState.mayExist) {
        _missedHere = true;
        // The disk may have room by now.
        if (!isNoted) await _noteOutOfReach();
      }
      return SurfaceDeletion.outOfReach;
    }
  }).timeout(_timeout, onTimeout: () => SurfaceDeletion.outOfReach);

  /// Deletes the file and then, only once that is confirmed, the record. A
  /// record that cannot be removed is no failure: the file is gone, and the
  /// worst it can do is have a later start or wipe look for it again.
  Future<void> _deleteAndForget() async {
    await _call('delete');
    try {
      await _record.remove();
    } on Exception {
      // See above.
    }
  }

  /// Leaves the note for a later process, and reads it back: only one that can
  /// be read says anything.
  Future<bool> _noteOutOfReach() async {
    try {
      await _record.markOutOfReach();
    } on Exception {
      return false;
    }
    return await _record.read() == SurfaceRecordState.outOfReach;
  }

  /// Runs [action] once every earlier call has ended, however it ended.
  Future<T> _inTurn<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<SurfacePresence> widgets() async {
    try {
      return _presenceOf(
        await _channel.invokeMethod<Object?>('widgets').timeout(_timeout),
      );
    } on Exception {
      return (widgets: WidgetPresence.unknown, hasFile: null);
    }
  }

  /// What the platform's [answer] says: here the name of a [WidgetPresence].
  /// Only the app deletes the file on iOS, so it is not asked for that.
  SurfacePresence _presenceOf(Object? answer) =>
      (widgets: _widgetsNamed(answer), hasFile: null);

  static WidgetPresence _widgetsNamed(Object? name) =>
      WidgetPresence.values.asNameMap()[name] ?? WidgetPresence.unknown;

  Future<void> _call(String method, [Uint8List? bytes]) async {
    final Object? done;
    try {
      done = await _channel.invokeMethod<Object?>(method, bytes);
    } on PlatformException catch (error) {
      throw SurfaceStoreException(
        SurfaceStoreFailure.values.asNameMap()[error.code] ??
            SurfaceStoreFailure.unavailable,
      );
    } on MissingPluginException {
      throw const SurfaceStoreException(SurfaceStoreFailure.unavailable);
    }
    if (done != true) {
      throw const SurfaceStoreException(SurfaceStoreFailure.unavailable);
    }
  }
}

/// The Android implementation, over the same channel, answered in
/// `SurfaceStore.kt` (docs/adr/0058-android-widget.md).
///
/// The file is in the app's own private storage, which is always there: every
/// delete is confirmed or fails. So the [SurfaceRecord] never says that a file
/// may exist, only that a widget did not take the drawing that clears it: its
/// "out of reach" is about that drawing.
final class PrivateSurfaceStore extends MethodChannelSurfaceStore {
  /// Creates the implementation; see [MethodChannelSurfaceStore].
  new({super.record, super.timeout});

  @override
  Future<void> write(SurfaceContent content) => _inTurn(() async {
    await _call('write', encodeSurfaceContent(content));
    await _forgetDrawing();
  });

  /// Nothing to do: the manifest keeps the whole app out of backups and device
  /// transfer (ADR 0012), so no start has to wait for an answer.
  @override
  Future<void> protect() async {}

  @override
  Future<SurfaceDeletion> delete() => _inTurn(_deleteAndNote);

  Future<SurfaceDeletion> _deleteAndNote() async {
    try {
      await _call('delete');
    } on SurfaceStoreException catch (error) {
      if (error.failure != SurfaceStoreFailure.notDrawn) rethrow;
      // Without the note only the later starts say nothing: the wipe says it.
      await _noteOutOfReach();
      return SurfaceDeletion.notDrawn;
    }
    await _forgetDrawing();
    return SurfaceDeletion.done;
  }

  /// Every widget has a new drawing, so none shows an old one.
  Future<void> _forgetDrawing() async {
    try {
      await _record.remove();
    } on Exception {
      // It is read only after a wipe, whose delete replaces it.
    }
  }

  /// Only the exact note is a reason to say anything: a user who never wiped
  /// must not read that a journal was deleted, whatever fails here.
  @override
  Future<SurfaceDeletion> deleteOld() {
    var isNoted = false;
    return _inTurn(() async {
      isNoted = await _record.read() == SurfaceRecordState.outOfReach;
      if (!isNoted) return SurfaceDeletion.done;
      try {
        return await _deleteAndNote();
      } on SurfaceStoreException catch (error) {
        return error.failure == SurfaceStoreFailure.deleteFailed
            ? SurfaceDeletion.outOfReach
            : SurfaceDeletion.notDrawn;
      }
    }).timeout(
      _timeout,
      onTimeout: () =>
          isNoted ? SurfaceDeletion.notDrawn : SurfaceDeletion.done,
    );
  }

  /// Android deletes the file itself when the last widget is removed, also
  /// while no Dart code runs, so it says whether there is one.
  @override
  SurfacePresence _presenceOf(Object? answer) => answer is Map
      ? (
          widgets: MethodChannelSurfaceStore._widgetsNamed(answer['presence']),
          hasFile: switch (answer['hasFile']) {
            final bool hasFile => hasFile,
            _ => null,
          },
        )
      : (widgets: WidgetPresence.unknown, hasFile: null);
}

/// The implementation for a platform without widgets: there is nothing to
/// protect or delete, and nothing can be written.
final class NoSurfaceStore implements SurfaceStore {
  /// Creates the implementation.
  const new();

  @override
  Future<void> write(SurfaceContent content) async =>
      throw const SurfaceStoreException(SurfaceStoreFailure.noContainer);

  @override
  Future<void> protect() async {}

  @override
  Future<SurfaceDeletion> delete() async => SurfaceDeletion.done;

  @override
  Future<SurfaceDeletion> deleteOld() async => SurfaceDeletion.done;

  @override
  Future<SurfacePresence> widgets() async =>
      (widgets: WidgetPresence.none, hasFile: null);
}

/// The app's [SurfaceStore]; tests override it.
@Riverpod(keepAlive: true)
SurfaceStore surfaceStore(Ref ref) => SurfaceStore.forPlatform();
