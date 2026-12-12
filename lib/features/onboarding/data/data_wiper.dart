// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/key_store.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/initialization_failure.dart';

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

/// The key and file operations of the UC-14 wipe on the device
/// (docs/adr/0043-wiping-all-data.md), behind `PlatformInitializationPorts`.
///
/// Each operation is idempotent and turns every platform error into an
/// [InitializationFailure]. Each irreversible operation checks its
/// preconditions again and throws a [StateError] when the caller broke one,
/// as the last guard: no file is deleted while a key is stored or without
/// the `wipe-pending` marker, and the markers go only once the key and the
/// database file are gone. The caller makes sure the database is closed.
final class DataWiper {
  /// Creates the wiper. The defaults are the app's; tests replace them.
  new({
    required this._keys,
    required this._directories,
    Future<List<Directory>> Function()? scratchDirectories,
  }) : _scratchDirectories = scratchDirectories ?? appScratchDirectories;

  final DatabaseKeyManager _keys;
  final Future<AppDirectories> Function() _directories;
  final Future<List<Directory>> Function() _scratchDirectories;

  /// Whether the `wipe-pending` marker exists.
  Future<bool> isWipePending() async {
    final marker = (await _directories()).wipeMarker;
    try {
      return marker.existsSync();
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe marker cannot be checked: $error');
    }
  }

  /// Writes the `wipe-pending` marker next to the database, creating its
  /// directory if needed. The marker is empty: it holds nothing private.
  Future<void> markWipePending() async {
    final dirs = await _directories();
    try {
      dirs.database.createSync(recursive: true);
      // As for the onboarding marker (ADR 0015), `flush` does not sync the
      // directory entry; ADR 0043 (Consequences) covers a power loss.
      dirs.wipeMarker.writeAsBytesSync(const [], flush: true);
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

  /// Deletes every private file but the two markers: everything in
  /// `database/` (SQLite's side files before `zadrya.db`), everything else in
  /// Application Support, then the contents of the scratch directories.
  Future<void> deletePrivateFiles() async {
    final dirs = await _directories();
    if (!await isWipePending()) {
      throw StateError('files are only deleted with the wipe marker');
    }
    if (await _keyStored()) {
      throw StateError('files are never deleted while a key is stored');
    }
    final List<Directory> scratch;
    try {
      scratch = await _scratchDirectories();
    } on Exception catch (error) {
      throw StorageFailed('the temporary directories are unavailable: $error');
    }
    final markers = {dirs.wipeMarker.path, dirs.onboardingMarker.path};
    try {
      _deleteDatabaseFiles(dirs, markers);
      for (final directory in [dirs.support, ...scratch]) {
        _emptyDirectory(directory, keep: dirs.database);
      }
    } on FileSystemException catch (error) {
      throw StorageFailed('the private files could not be deleted: $error');
    }
  }

  /// Removes the `onboarding-pending` marker, then the `wipe-pending`
  /// marker, last.
  Future<void> clearWipeMarkers() async {
    final dirs = await _directories();
    if (await _keyStored()) {
      throw StateError('the wipe markers stay while a key is stored');
    }
    try {
      if (dirs.databaseFile.existsSync()) {
        throw StateError('the wipe markers stay while the database exists');
      }
      for (final marker in [dirs.onboardingMarker, dirs.wipeMarker]) {
        if (marker.existsSync()) marker.deleteSync();
      }
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe markers could not be removed: $error');
    }
  }

  /// Removes the `wipe-pending` marker alone: the key could not be deleted,
  /// so nothing was wiped.
  Future<void> abandonWipe() async {
    final marker = (await _directories()).wipeMarker;
    try {
      if (marker.existsSync()) marker.deleteSync();
    } on FileSystemException catch (error) {
      throw StorageFailed('the wipe marker could not be removed: $error');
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

  /// Everything in `database/` but the markers: the side files and any
  /// other entry first, `zadrya.db` last, so a stale journal is never left
  /// next to a new database (ADR 0015).
  void _deleteDatabaseFiles(AppDirectories dirs, Set<String> markers) {
    if (!dirs.database.existsSync()) return;
    final database = dirs.databaseFile;
    [
      for (final entity in dirs.database.listSync(followLinks: false))
        if (!markers.contains(entity.path) && entity.path != database.path)
          entity,
    ].forEach(_delete);
    if (database.existsSync()) database.deleteSync();
  }

  /// Deletes every entry of [directory] except [keep] and the directories
  /// that hold it. Links are deleted, never followed.
  void _emptyDirectory(Directory directory, {required Directory keep}) {
    if (!directory.existsSync()) return;
    for (final entity in directory.listSync(followLinks: false)) {
      final path = entity.path;
      if (path == keep.path || keep.path.startsWith('$path/')) continue;
      _delete(entity);
    }
  }

  void _delete(FileSystemEntity entity) {
    if (entity is Directory) {
      entity.deleteSync(recursive: true);
    } else {
      entity.deleteSync();
    }
  }
}
