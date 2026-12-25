// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/platform/scratch_files.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/key_store.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/onboarding/domain/initialization_failure.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

/// The directories whose contents the wipe deletes besides Application
/// Support (docs/adr/0043-wiping-all-data.md): the temporary and cache
/// directories, the documents directory, and on iOS the process temporary
/// directory (`NSTemporaryDirectory`), which `getTemporaryDirectory` does
/// not return there. The directories themselves stay.
Future<List<Directory>> appScratchDirectories() async => [
  await getTemporaryDirectory(),
  await getApplicationCacheDirectory(),
  await getApplicationDocumentsDirectory(),
  if (Platform.isIOS) Directory.systemTemp,
];

/// What [deletion] leaves of the widgets.
WidgetRemains widgetRemainsOf(SurfaceDeletion deletion) => switch (deletion) {
  SurfaceDeletion.done => WidgetRemains.none,
  SurfaceDeletion.outOfReach => WidgetRemains.file,
  SurfaceDeletion.notDrawn => WidgetRemains.drawing,
};

/// The key and file operations of the UC-14 wipe on the device
/// (docs/adr/0043-wiping-all-data.md), behind `PlatformInitializationPorts`.
///
/// Each operation is idempotent and turns every platform error into an
/// [InitializationFailure]. Each irreversible operation checks its
/// preconditions again and throws a [StateError] when the caller broke one,
/// as the last guard: no file is deleted while a key is stored or without
/// the `wipe-pending` marker, and the markers go only once the key and the
/// database file are gone. The caller makes sure the database is closed, and
/// calls [abandonWipe] only while a valid key is stored.
final class DataWiper {
  /// Creates the wiper. The defaults are the app's; tests replace them.
  new({
    required this._keys,
    required this._directories,
    required this._lostPick,
    required this._notifications,
    required this._surfaces,
    required this._appIcon,
    required this._liveDisplay,
    this._lostPickTimeout = const Duration(seconds: 10),
    Future<List<Directory>> Function()? scratchDirectories,
    void Function(FileSystemEntity entity)? deleteEntity,
    bool? closesAfterIconChange,
  }) : _closesAfterIconChange = closesAfterIconChange ?? Platform.isAndroid,
       _scratchDirectories = scratchDirectories ?? appScratchDirectories,
       _deleteEntity = deleteEntity ?? _deleteFromDisk;

  final DatabaseKeyManager _keys;
  final Future<AppDirectories> Function() _directories;
  final LostPickData _lostPick;
  final LocalNotifications _notifications;
  final SurfaceStore _surfaces;
  final AppIconSwitcher _appIcon;
  final LiveDisplayPort _liveDisplay;

  /// How long [deletePrivateFiles] waits for the file of a lost pick that
  /// Android still copies, for the notifications to be cancelled, for the file
  /// of the widgets to be deleted, and for the live display to end; and
  /// [resetAppIcon] for each answer of the system.
  final Duration _lostPickTimeout;
  final Future<List<Directory>> Function() _scratchDirectories;

  /// Deletes one entry; tests replace it to fail, stop or watch a deletion.
  final void Function(FileSystemEntity entity) _deleteEntity;

  /// Whether the system closes the app a moment after its icon changed, as
  /// Android does (ADR 0059).
  final bool _closesAfterIconChange;

  /// All the note of a completed wipe holds ([AppDirectories.wipeNote]).
  static const _wipeNote = 'completed';

  static void _deleteFromDisk(FileSystemEntity entity) =>
      entity.deleteSync(recursive: entity is Directory);

  /// Whether the `wipe-pending` marker exists and holds the pending content.
  Future<bool> isWipePending() async {
    final dirs = await _directories();
    try {
      return _listed(dirs.database, dirs.wipeMarker) &&
          isPendingWipeMarker(dirs.wipeMarker.readAsBytesSync());
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe marker cannot be checked: $error');
    }
  }

  /// Writes the `wipe-pending` marker next to the database, creating its
  /// directory if needed. Its content says nothing private. The note of an
  /// earlier wipe goes first: this one is told instead.
  Future<void> markWipePending() async {
    final dirs = await _directories();
    await forgetCompletedWipe();
    try {
      dirs.database.createSync(recursive: true);
      // As for the onboarding marker (ADR 0015), `flush` does not sync the
      // directory entry; ADR 0043 (Consequences) covers a power loss.
      _overwriteMarker(dirs.wipeMarker, pendingWipeMarker);
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe marker could not be written: $error');
    }
  }

  /// Deletes the stored key, whatever it holds.
  Future<void> deleteKey() async {
    if (!await isWipePending()) {
      throw StateError('the key is only deleted with the wipe marker');
    }
    try {
      await _keys.destroyKey();
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    }
  }

  /// Deletes every private file but the two markers, the note of this wipe
  /// ([AppDirectories.wipeNote]), which an earlier process may have left when
  /// it was closed, and the record of the file of the widgets
  /// ([AppDirectories.surfaceRecord]), which only the [SurfaceStore] removes,
  /// once that file is certainly gone: everything in
  /// `database/` (SQLite's side files before `zadrya.db`), everything else in
  /// Application Support, then the contents of the scratch directories. Before
  /// them, the live display ([LiveDisplayPort]) and the file of the widgets
  /// ([SurfaceStore]), which no key protects,
  /// every notification ([LocalNotifications]), and what the picker keeps
  /// about a lost pick ([LostPickData]): once that is gone, no copy of its
  /// file can still appear in the cache.
  ///
  /// Answers what may be left of the widgets, where the app cannot reach it.
  ///
  /// Throws when that could not be deleted, or not in time, and when anything
  /// is left in Application Support, or a possible copy of the journal
  /// ([journalCopyNames]) in a scratch directory. Any other scratch entry that
  /// cannot be deleted is left: it is not the app's, and it must not block the
  /// app at every start (ADR 0043).
  Future<WidgetRemains> deletePrivateFiles() async {
    final dirs = await _directories();
    if (!await isWipePending()) {
      throw StateError('files are only deleted with the wipe marker');
    }
    if (await _keyStored()) {
      throw StateError('files are never deleted while a key is stored');
    }
    // First: anyone can read it on a locked phone.
    final liveDisplayFailure = await _endLiveDisplay();
    final surfaces = await _deleteSurfaces();
    final notificationsFailure = await _cancelNotifications();
    final lostPickFailure = await _clearLostPick();
    final List<Directory> scratch;
    try {
      scratch = await _scratchDirectories();
    } on Exception catch (error) {
      throw StorageFailed('the temporary directories are unavailable: $error');
    }
    final kept = {
      dirs.wipeMarker.path,
      dirs.onboardingMarker.path,
      dirs.surfaceRecord.path,
      dirs.wipeNote.path,
    };
    // Everything is tried before the first failure is thrown, so that one
    // file that cannot be deleted does not protect the others.
    final failures = <FileSystemException>[
      ..._deleteDatabaseFiles(dirs, kept),
      ..._emptyDirectory(dirs.support, keep: dirs.database),
      for (final directory in scratch)
        ..._emptyDirectory(
          directory,
          keep: dirs.database,
          isRequired: mayHoldJournalCopy,
        ),
    ];
    if (failures.isNotEmpty) {
      throw StorageFailed(
        'the private files could not be deleted: ${failures.first}',
      );
    }
    if (liveDisplayFailure != null) throw liveDisplayFailure;
    if (surfaces.failure case final failure?) throw failure;
    if (notificationsFailure != null) throw notificationsFailure;
    if (lostPickFailure != null) throw lostPickFailure;
    return surfaces.left;
  }

  /// Ends the live display (ADR 0062), whose content is in the hands of the
  /// system, and returns why it could not. It is no reason to keep the files.
  Future<InitializationFailure?> _endLiveDisplay() async {
    try {
      return switch (await _liveDisplay.end().timeout(_lostPickTimeout)) {
        LiveDisplayResult.done || LiveDisplayResult.gone => null,
        LiveDisplayResult.notAllowed ||
        LiveDisplayResult.refused ||
        LiveDisplayResult.failed => const StorageFailed(
          'the live display is still there',
        ),
      };
    } on TimeoutException {
      return const WorkStillRunning('the live display is being ended');
    } on Exception {
      // Never its text.
      return const StorageFailed('the live display is still there');
    }
  }

  /// Deletes the unencrypted file the widgets read, in a directory shared with
  /// their extension (ADR 0057) or of the app alone (ADR 0058), and returns why
  /// it could not, or what may be left for good. Neither is a reason to keep
  /// the other files.
  Future<({InitializationFailure? failure, WidgetRemains left})>
  _deleteSurfaces() async {
    InitializationFailure failure;
    try {
      final deletion = await _surfaces.delete().timeout(_lostPickTimeout);
      return (failure: null, left: widgetRemainsOf(deletion));
    } on SurfaceStoreException catch (error) {
      failure = error.failure == SurfaceStoreFailure.noContainer
          ? const WidgetFileOutOfReach()
          : const StorageFailed('the file of the widgets is still there');
    } on TimeoutException {
      failure = const WorkStillRunning(
        'the file of the widgets is being deleted',
      );
    }
    return (failure: failure, left: WidgetRemains.none);
  }

  /// Cancels every notification, pending and shown, whose text the system or
  /// the plugin keeps outside the app's directories (ADR 0055), and returns
  /// why it could not. It is no reason to keep the files.
  Future<InitializationFailure?> _cancelNotifications() async {
    try {
      await _notifications.cancelAll(forWipe: true).timeout(_lostPickTimeout);
      return null;
    } on LocalNotificationsUnanswered {
      return const WorkStillRunning('the notifications are being cancelled');
    } on LocalNotificationsException {
      return const StorageFailed('the notifications are still there');
    } on TimeoutException {
      return const WorkStillRunning('the notifications are being cancelled');
    }
  }

  /// Deletes what the picker keeps about a lost pick, and returns why it
  /// could not. It is no reason to keep the other files.
  Future<InitializationFailure?> _clearLostPick() async {
    try {
      await _lostPick.clear().timeout(_lostPickTimeout);
      return null;
    } on LostPickDataException {
      return const StorageFailed('the data of a lost pick is still there');
    } on TimeoutException {
      return const WorkStillRunning('a lost pick is still being copied');
    }
  }

  /// Changes the icon back to the main one, and answers whether it is the one
  /// in use, or the system has no other. The system is not asked to change what
  /// is already so: iOS shows an alert for every change.
  ///
  /// After a change it leaves the note of a completed wipe
  /// ([AppDirectories.wipeNote]) where the system closes the app for it.
  Future<bool> resetAppIcon() async {
    if (await _hasMainIcon()) return true;
    try {
      await _appIcon.choose(AppIcon.main).timeout(_lostPickTimeout);
    } on AppIconException {
      // What the system reports now decides, not what the change answered.
    } on TimeoutException {
      // As above: iOS may answer only once the user closed its alert.
    }
    if (!await _hasMainIcon()) return false;
    if (_closesAfterIconChange) await _noteCompletedWipe();
    return true;
  }

  Future<bool> _hasMainIcon() async {
    try {
      final icon = await _appIcon.current().timeout(_lostPickTimeout);
      return icon == null || icon == AppIcon.main;
    } on AppIconException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  /// Written while the wipe is still pending: whichever of the two the next
  /// start finds, it tells the outcome. Without the note, only the telling is
  /// lost.
  Future<void> _noteCompletedWipe() async {
    try {
      (await _directories()).wipeNote.writeAsStringSync(_wipeNote, flush: true);
    } on FileSystemException {
      // See above.
    }
  }

  /// Whether there is a note of a completed wipe. Anything but the exact
  /// content, such as a write cut short, and a note that cannot be read, say
  /// nothing.
  Future<bool> wasWipeCompleted() async {
    try {
      final note = (await _directories()).wipeNote;
      return String.fromCharCodes(note.readAsBytesSync()) == _wipeNote;
    } on FileSystemException {
      return false;
    } on InitializationFailure {
      return false;
    }
  }

  /// Removes the note of a completed wipe. One that stays is at most told once
  /// more, by a start that ends on the welcome screen.
  Future<void> forgetCompletedWipe() async {
    try {
      _deleteEntity((await _directories()).wipeNote);
    } on FileSystemException {
      // There is none, or it stays: see above.
    } on InitializationFailure {
      // As above.
    }
  }

  /// Removes the `onboarding-pending` marker, then retires and removes the
  /// `wipe-pending` marker, last.
  Future<void> clearWipeMarkers() async {
    final dirs = await _directories();
    if (await _keyStored()) {
      throw StateError('the wipe markers stay while a key is stored');
    }
    try {
      if (_listed(dirs.database, dirs.databaseFile)) {
        throw StateError('the wipe markers stay while the database exists');
      }
      if (_listed(dirs.database, dirs.onboardingMarker)) {
        _deleteEntity(dirs.onboardingMarker);
      }
      _retireMarker(dirs);
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe markers could not be removed: $error');
    }
  }

  /// Retires and removes the `wipe-pending` marker alone: the key could not
  /// be deleted, so nothing was wiped.
  Future<void> abandonWipe() async {
    final dirs = await _directories();
    try {
      _retireMarker(dirs);
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe marker could not be retired: $error');
    }
  }

  /// Removes a marker that is not pending, after retiring it again: the
  /// retired content may have been read from memory only, and the removal
  /// must never be what a power loss undoes on top of a pending one.
  Future<void> discardRetiredMarker() async {
    final dirs = await _directories();
    if (await isWipePending()) {
      throw StateError('a pending wipe is finished, never forgotten');
    }
    try {
      if (!_listed(dirs.database, dirs.wipeMarker)) return;
      _writeRetired(dirs.wipeMarker);
      _deleteEntity(dirs.wipeMarker);
    } on FileSystemException catch (error) {
      throw StorageFailed('the retired marker could not be removed: $error');
    }
  }

  /// Retires the marker durably, if there is one, then removes it. Only the
  /// write has to succeed: a marker that is not pending and stays, or that a
  /// power loss brings back, deletes nothing.
  void _retireMarker(AppDirectories dirs) {
    if (!_listed(dirs.database, dirs.wipeMarker)) return;
    _writeRetired(dirs.wipeMarker);
    try {
      _deleteEntity(dirs.wipeMarker);
    } on FileSystemException {
      // The next start removes it (discardRetiredMarker).
    }
  }

  /// Writes the retired content durably over [marker], also when it already
  /// reads as retired: an earlier write may never have been synced, so the
  /// disk may still hold the pending one. A marker shorter than the pending
  /// content was never pending, since contents are written in place: it was
  /// created but not written in full, because the disk is full for example,
  /// and needs no write, which would fail again.
  static void _writeRetired(File marker) {
    if (marker.lengthSync() < pendingWipeMarker.length) return;
    _overwriteMarker(marker, retiredWipeMarker);
  }

  /// Writes [content] over [marker] in place and syncs it. The file is not
  /// truncated first (`FileMode.append` opens it without), so a write cut
  /// short leaves the old content, the new one or a mix, never a mix that
  /// reads as pending.
  static void _overwriteMarker(File marker, String content) {
    final file = marker.openSync(mode: FileMode.append);
    try {
      file
        ..setPositionSync(0)
        ..writeStringSync(content)
        ..truncateSync(content.length)
        ..flushSync();
    } finally {
      file.closeSync();
    }
  }

  /// Whether the listing of [directory] holds [entity]. Unlike `existsSync`,
  /// which answers false on any error, only a directory that does not exist
  /// counts as empty: any other error is thrown.
  static bool _listed(Directory directory, FileSystemEntity entity) =>
      _list(directory).any((entry) => entry.path == entity.path);

  static List<FileSystemEntity> _list(Directory directory) {
    try {
      return directory.listSync(followLinks: false);
    } on PathNotFoundException {
      return const [];
    }
  }

  /// Whether the key store holds any value. A store that cannot be read
  /// counts as holding one, so nothing is deleted.
  Future<bool> _keyStored() async {
    try {
      await _keys.readKey();
      return true;
    } on DatabaseKeyMissingException {
      return false;
    } on StoredKeyMalformedException {
      return true;
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    }
  }

  /// Deletes everything in `database/` but the paths in [kept]: the side files and
  /// any other entry first, `zadrya.db` last (ADR 0015). Returns what could
  /// not be deleted.
  List<FileSystemException> _deleteDatabaseFiles(
    AppDirectories dirs,
    Set<String> kept,
  ) {
    final List<FileSystemEntity> entries;
    try {
      entries = _list(dirs.database);
    } on FileSystemException catch (error) {
      return [error];
    }
    bool isDatabase(FileSystemEntity entity) =>
        entity.path == dirs.databaseFile.path;
    return [
      for (final entity in [
        ...entries.where((entity) => !isDatabase(entity)),
        ...entries.where(isDatabase),
      ])
        if (!kept.contains(entity.path)) ?_delete(entity),
    ];
  }

  /// Deletes every entry of [directory] except [keep] and the directories
  /// that hold it. Links are deleted, never followed. Returns what could not
  /// be deleted among the entries that [isRequired] says must be gone (all of
  /// them by default), and an error when [directory] cannot be listed, since
  /// nothing is known about it then.
  List<FileSystemException> _emptyDirectory(
    Directory directory, {
    required Directory keep,
    bool Function(FileSystemEntity entity)? isRequired,
  }) {
    final List<FileSystemEntity> entries;
    try {
      entries = _list(directory);
    } on FileSystemException catch (error) {
      return [error];
    }
    final failures = <FileSystemException>[];
    for (final entity in entries) {
      final path = entity.path;
      if (path == keep.path || keep.path.startsWith('$path/')) continue;
      final failure = _delete(entity);
      if (failure == null) continue;
      if (isRequired == null || isRequired(entity)) failures.add(failure);
    }
    return failures;
  }

  /// Deletes [entity] and returns null, or the first failure. A directory
  /// that cannot be deleted at once is emptied entry by entry, so that only
  /// what cannot be deleted is left in it. What is already gone is no
  /// failure: the system can empty the cache at any time.
  FileSystemException? _delete(FileSystemEntity entity) {
    try {
      _deleteEntity(entity);
      return null;
    } on FileSystemException catch (error) {
      if (entity is! Directory) {
        return error is PathNotFoundException ? null : error;
      }
    }
    try {
      FileSystemException? first;
      for (final child in _list(entity)) {
        final failure = _delete(child);
        first ??= failure;
      }
      if (first != null) return first;
      _deleteEntity(entity);
    } on PathNotFoundException {
      return null;
    } on FileSystemException catch (error) {
      return error;
    }
    return null;
  }
}
