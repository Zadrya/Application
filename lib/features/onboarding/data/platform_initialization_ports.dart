// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/database/database_opener.dart';
import 'package:zadrya/core/database/encrypted_sqlite.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/key_store.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/onboarding/data/data_wiper.dart';
import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_record.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

/// The `setting` key that records a completed onboarding; its value is the
/// JSON `true`.
const onboardingCompletedSetting = 'onboarding.completed';

/// The private directories of the app, both excluded from cloud backups
/// (ADR 0012).
final class AppDirectories {
  /// Creates the set.
  const new({required this.database, required this.dataset});

  /// Holds the encrypted database (and SQLite's temporary files next to it).
  final Directory database;

  /// Holds the downloaded datasets.
  final Directory dataset;

  /// The database file.
  File get databaseFile => File('${database.path}/$databaseFileName');

  /// The files SQLite may keep next to [databaseFile], which belong to it.
  List<File> get databaseSideFiles => [
    for (final suffix in const ['-wal', '-shm', '-journal'])
      File('${databaseFile.path}$suffix'),
  ];

  /// The marker of an unfinished onboarding (ADR 0015): empty, next to the
  /// database in the directory excluded from backups.
  File get onboardingMarker => File('${database.path}/$onboardingMarkerName');

  /// The marker of a wipe in progress (docs/adr/0043-wiping-all-data.md),
  /// next to the database; it counts only while it holds `pendingWipeMarker`.
  File get wipeMarker => File('${database.path}/$wipeMarkerName');

  /// The record that the file of the iOS widgets may exist (ADR 0057), next to
  /// the database; only the [SurfaceStore] writes and removes it.
  File get surfaceRecord => File('${database.path}/${SurfaceRecord.fileName}');

  /// The note that a wipe was completed and that the user may not have been
  /// told, since Android closes the app after a change of its icon (ADR 0059);
  /// next to the database.
  File get wipeNote => File('${database.path}/$wipeNoteName');

  /// Application Support, which holds [database] and [dataset]; the wipe
  /// deletes everything in it but the markers, [surfaceRecord] and [wipeNote].
  Directory get support => database.parent;

  /// The name of the database file.
  static const databaseFileName = 'zadrya.db';

  /// The name of the marker file.
  static const onboardingMarkerName = 'onboarding-pending';

  /// The name of the wipe marker.
  static const wipeMarkerName = 'wipe-pending';

  /// The name of the note of a completed wipe.
  static const wipeNoteName = 'wipe-completed';
}

/// Opens the encrypted database, as [openAppDatabase] does.
typedef OpenDatabase = Future<AppDatabase> Function({
  required File file,
  required DatabaseKeyManager keys,
  bool inBackground,
});

/// Checks the database file, as [isDatabaseUnreadable] does.
typedef CheckDatabase = Future<bool> Function({
  required File file,
  required DatabaseKeyManager keys,
  required List<String> reads,
  bool inBackground,
});

/// The app's check; in the class below its name is that of the port.
const CheckDatabase _checkDatabase = isDatabaseUnreadable;

/// What the start reads once the database is open: `dataset_state`
/// ([PlatformInitializationPorts.recordDatasetState]) and the onboarding
/// setting ([PlatformInitializationPorts.isOnboardingDone]). Change them
/// together: a test damages each page and compares the two.
const _startReads = [
  'SELECT * FROM dataset_state',
  "SELECT * FROM setting WHERE key = '$onboardingCompletedSetting'",
];

/// The app's directories: `database/` and `dataset/` in Application Support.
Future<AppDirectories> appDirectories() async {
  final support = await getApplicationSupportDirectory();
  return AppDirectories(
    database: Directory('${support.path}/database'),
    dataset: await downloadedDatasetDirectory(),
  );
}

/// The [InitializationPorts] of the app: the key in the platform key store,
/// the backup exclusion channel, the encrypted database in Application
/// Support and the bundled dataset (ADR 0013).
///
/// Every platform error becomes an [InitializationFailure]. After a
/// successful initialization [database] is open; [close] closes it. The
/// operations of the wipe (ADR 0043) are a [DataWiper]'s.
final class PlatformInitializationPorts implements InitializationPorts {
  /// Creates the ports. The defaults are the app's; tests replace them.
  new({
    required this._keys,
    required this._backup,
    required this._lostPick,
    required this._notifications,
    required this._surfaces,
    required this._appIcon,
    required this._liveDisplay,
    Future<AppDirectories> Function()? directories,
    Future<DatasetRepository> Function(AppDatabase database, Directory dir)?
    datasetRepository,
    this._scratchDirectories,
    this._deleteEntity,
    this._inBackground = true,
    this._openDatabaseFile = openAppDatabase,
    this._checkDatabaseFile = _checkDatabase,
    this._closeTimeout = const Duration(seconds: 10),
    this._lostPickTimeout = const Duration(seconds: 10),
    this._closesAfterIconChange,
  }) : _directories = directories ?? appDirectories,
       _datasetRepository = datasetRepository ?? _productionRepository;

  final DatabaseKeyManager _keys;
  final BackupExclusion _backup;
  final LostPickData _lostPick;
  final LocalNotifications _notifications;
  final SurfaceStore _surfaces;
  final AppIconSwitcher _appIcon;
  final LiveDisplayPort _liveDisplay;
  final Future<AppDirectories> Function() _directories;
  final Future<DatasetRepository> Function(AppDatabase, Directory)
  _datasetRepository;
  final bool _inBackground;
  final OpenDatabase _openDatabaseFile;
  final CheckDatabase _checkDatabaseFile;

  /// How long [closeDatabase] waits for the database to close.
  final Duration _closeTimeout;

  /// How long the wipe waits for a lost pick (see [DataWiper]), and the start
  /// for the file of the widgets to be protected, or looked for.
  final Duration _lostPickTimeout;
  final Future<List<Directory>> Function()? _scratchDirectories;
  final void Function(FileSystemEntity entity)? _deleteEntity;

  /// See [DataWiper]; null for what the platform does.
  final bool? _closesAfterIconChange;

  late final DataWiper _wiper = DataWiper(
    keys: _keys,
    directories: _dirs,
    lostPick: _lostPick,
    notifications: _notifications,
    surfaces: _surfaces,
    appIcon: _appIcon,
    liveDisplay: _liveDisplay,
    lostPickTimeout: _lostPickTimeout,
    scratchDirectories: _scratchDirectories,
    deleteEntity: _deleteEntity,
    closesAfterIconChange: _closesAfterIconChange,
  );

  AppDirectories? _resolved;
  AppDatabase? _database;
  DatasetRepository? _repository;

  /// The databases that were asked to close and have not yet. While there is
  /// one the wipe deletes nothing: its connection could still write a file.
  final _closing = <Future<void>>{};

  /// The open database, after [openDatabase] succeeded.
  AppDatabase? get database => _database;

  /// Why a downloaded dataset was set aside at this start, if it was; the
  /// dataset screens tell the user (UC-13).
  DatasetRejectedException? fallbackReason;

  /// The dataset this start chose, once it did: the dataset in use until a
  /// confirmed download or a restore replaces it (ADR 0046).
  ActiveDataset? activeDataset;

  /// The dataset repository this start chose the active dataset with, once
  /// it did; the dataset settings use the same one (ADR 0046).
  DatasetRepository? get datasetRepository => _repository;

  static Future<DatasetRepository> _productionRepository(
    AppDatabase database,
    Directory dir,
  ) => createDatasetRepository(database, directory: () async => dir);

  Future<AppDirectories> _dirs() async {
    final cached = _resolved;
    if (cached != null) return cached;
    try {
      return _resolved = await _directories();
    } on Exception catch (error) {
      // path_provider reports a missing directory with a platform or file
      // system exception.
      throw StorageFailed('the app directories are unavailable: $error');
    }
  }

  @override
  Future<StoredKeyState> storedKeyState() async {
    try {
      await _keys.readKey();
      return StoredKeyState.valid;
    } on DatabaseKeyMissingException {
      return StoredKeyState.absent;
    } on StoredKeyMalformedException {
      return StoredKeyState.malformed;
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    }
  }

  @override
  Future<bool> isOnboardingPending() async {
    final marker = (await _dirs()).onboardingMarker;
    try {
      return marker.existsSync();
    } on FileSystemException catch (error) {
      throw StorageFailed('the onboarding marker cannot be checked: $error');
    }
  }

  @override
  Future<void> markOnboardingPending() async {
    await _refuseWhileWiping('the onboarding marker is written');
    final dirs = await _dirs();
    // The last guard: a marker next to an existing database would make a
    // completed journal deletable (ADR 0015). The machine only calls this
    // when the file is absent, so a file found here is a bug. The directory
    // is also listed, because `existsSync` answers false on any stat error,
    // while a listing that cannot be read throws: an entry the stat missed
    // (or that is not a file) is a storage failure.
    if (dirs.databaseFile.existsSync()) {
      throw StateError('the marker is only written before the database');
    }
    final bool databaseListed;
    try {
      databaseListed = dirs.database
          .listSync(followLinks: false)
          .any((entity) => entity.path == dirs.databaseFile.path);
    } on FileSystemException catch (error) {
      throw StorageFailed('the database directory cannot be listed: $error');
    }
    if (databaseListed) {
      throw const StorageFailed('the database file cannot be checked');
    }
    try {
      // `flush` syncs the (empty) contents, not the directory entry, so it
      // does not order the marker before the database file on disk. After a
      // power loss the marker may be gone while the database stays: a
      // database without a marker is kept, the safe side (ADR 0015). The
      // directory exists and is excluded from backups (ADR 0012): the
      // exclusion step runs first and creates it.
      dirs.onboardingMarker.writeAsBytesSync(const [], flush: true);
    } on FileSystemException catch (error) {
      throw StorageFailed('the onboarding marker could not be written: $error');
    }
  }

  @override
  Future<void> clearOnboardingPending() async {
    // The last guard: the marker goes only once the onboarding is recorded.
    if (!await isOnboardingDone()) {
      throw StateError('the marker is only removed after the onboarding');
    }
    final marker = (await _dirs()).onboardingMarker;
    try {
      if (marker.existsSync()) marker.deleteSync();
    } on FileSystemException catch (error) {
      throw StorageFailed('the onboarding marker could not be removed: $error');
    }
  }

  @override
  Future<void> discardUnfinishedDatabase() async {
    final dirs = await _dirs();
    // The last guards before an irreversible delete (ADR 0015).
    if (_database != null) {
      throw StateError('an open database is never deleted');
    }
    if (!dirs.onboardingMarker.existsSync()) {
      throw StateError(
        'a database whose onboarding completed is never deleted',
      );
    }
    if (await storedKeyState() != StoredKeyState.absent) {
      throw StateError('a database with a stored key is never deleted');
    }
    try {
      // SQLite's side files first, so that a stale journal is never left
      // next to a new database; the marker last, so that a crash part way
      // leaves it for the next start to finish the job.
      for (final file in [...dirs.databaseSideFiles, dirs.databaseFile]) {
        if (file.existsSync()) file.deleteSync();
      }
      dirs.onboardingMarker.deleteSync();
    } on FileSystemException catch (error) {
      throw StorageFailed(
        'the unfinished database could not be deleted: $error',
      );
    }
  }

  @override
  Future<void> discardMalformedKey() async {
    // Checked again here, as the last guard before an irreversible delete:
    // a malformed value is only ever deleted when no database exists
    // (ADR 0015).
    if (await databaseExists()) {
      throw StateError('a key is never deleted while a database exists');
    }
    try {
      await _keys.discardMalformedKey();
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    }
  }

  @override
  Future<bool> databaseExists() async {
    final file = (await _dirs()).databaseFile;
    try {
      // `existsSync` answers false on any stat error, not only when the file
      // is absent. In the app's own sandbox a stat of this file fails only
      // on an I/O error, and the consequences stay on the safe side: with a
      // stored key, opening the file fails with a typed failure and keeps
      // it; with no key, a new key is created that does not open it, and
      // opening fails with DatabaseUnreadable, the file kept. The one write
      // that a wrong "absent" could make dangerous, a marker next to the
      // database, is guarded by a listing that fails instead (see
      // markOnboardingPending, ADR 0015).
      return file.existsSync();
    } on FileSystemException catch (error) {
      throw StorageFailed('the database file cannot be checked: $error');
    }
  }

  @override
  Future<void> createKey() async {
    // The last guard: a new key never meets a database a wipe left behind
    // (ADR 0043).
    await _refuseWhileWiping('a key is created');
    try {
      await _keys.createKey();
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    }
  }

  @override
  Future<void> verifyStoredKey() async {
    try {
      // readKey parses the stored value, so a corrupted key fails here, and
      // opening the database then proves it decrypts the file.
      await _keys.readKey();
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    }
  }

  @override
  Future<void> excludeFromBackup() async {
    final dirs = await _dirs();
    for (final directory in [dirs.database, dirs.dataset]) {
      try {
        await _backup.ensureExcluded(directory);
      } on BackupExclusionException catch (error) {
        throw BackupExclusionFailed(
          '${error.failure.name}: ${error.path}'
          '${error.details == null ? '' : ' (${error.details})'}',
        );
      }
    }
    try {
      await _surfaces.protect().timeout(_lostPickTimeout);
    } on SurfaceStoreException catch (error) {
      // The start stops when the file may end up in a backup, and also when
      // nobody can say: no usable answer, although maybe there is no file.
      throw BackupExclusionFailed('the file of the widgets: $error');
    } on TimeoutException {
      throw const BackupExclusionFailed('the file of the widgets: no answer');
    }
  }

  @override
  Future<WidgetRemains> oldWidgetRemains() async =>
      widgetRemainsOf(await _surfaces.deleteOld());

  @override
  Future<void> openDatabase() async {
    if (_database != null) return;
    await _refuseWhileWiping('the database is opened');
    final file = (await _dirs()).databaseFile;
    try {
      _database = await _openDatabaseFile(
        file: file,
        keys: _keys,
        inBackground: _inBackground,
      );
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    } on DatabaseKeyRejectedException catch (error) {
      throw await _confirmed(error.message);
    } on DatabaseDamagedException catch (error) {
      throw await _confirmed(error.message);
    } on DatabaseTooNewException catch (error) {
      throw DatabaseFromNewerApp(error.message);
    } on DatabaseEngineException catch (error) {
      throw StorageFailed(error.message);
    } on Exception catch (error) {
      // Only the type: a SqliteException prints its statement, and one from
      // the connection set-up (for example across the background isolate)
      // could be the `PRAGMA key` statement, which holds the key (ADR 0009).
      // A failed migration ends here whatever its error, damage included: it
      // was rolled back, and another version may open the file (ADR 0061).
      throw StorageFailed(
        'the database could not be opened (${error.runtimeType})',
      );
    }
  }

  @override
  Future<void> loadBundledDataset() async {
    try {
      await (await _repositoryOrCreate()).bundled();
    } on InitializationFailure {
      rethrow;
    } on Exception catch (error) {
      throw BundledDatasetInvalid('$error');
    }
  }

  @override
  Future<void> recordDatasetState() async {
    try {
      final active = await (await _repositoryOrCreate()).loadActive();
      activeDataset = active;
      fallbackReason = active.fallbackReason;
    } on InitializationFailure {
      rethrow;
    } on DatasetRejectedException catch (error) {
      throw BundledDatasetInvalid('$error');
    } on Exception catch (error) {
      if (saysDatabaseUnreadable(error)) throw await _confirmed(_damagedPage);
      throw StorageFailed('dataset_state could not be recorded: $error');
    }
  }

  @override
  Future<bool> isOnboardingDone() async {
    final db = _openDatabase();
    try {
      final row =
          await (db.select(db.settings)
                ..where((s) => s.key.equals(onboardingCompletedSetting)))
              .getSingleOrNull();
      // Anything but the exact value written below shows the onboarding
      // again, which is the safe side.
      return row?.value == 'true';
    } on Exception catch (error) {
      if (saysDatabaseUnreadable(error)) throw await _confirmed(_damagedPage);
      throw StorageFailed('the onboarding setting could not be read: $error');
    }
  }

  @override
  Future<void> markOnboardingDone() async {
    final db = _openDatabase();
    try {
      await db.write(
        () => db
            .into(db.settings)
            .insertOnConflictUpdate(
              SettingsCompanion.insert(
                key: onboardingCompletedSetting,
                value: 'true',
              ),
            ),
      );
    } on Exception catch (error) {
      throw StorageFailed('the onboarding setting could not be saved: $error');
    }
  }

  static const _damagedPage = 'a page the start needs is damaged';

  /// What a start stops with after SQLite said that the file is damaged or
  /// not a database under its key, as [detail] tells: [DatabaseUnreadable]
  /// only once [_isUnreadable] confirms it, because a passing error of the
  /// storage can look the same (ADR 0061), else [StorageFailed].
  ///
  /// The database may be open: its statement has failed and ended, so it holds
  /// no lock that reading the file could drop.
  Future<InitializationFailure> _confirmed(String detail) async =>
      await _isUnreadable()
      ? DatabaseUnreadable(detail)
      : const StorageFailed('a second reading did not confirm the damage');

  @override
  Future<bool> isDatabaseUnreadable() async {
    _requireClosed();
    return await _isUnreadable();
  }

  Future<bool> _isUnreadable() async {
    final file = (await _dirs()).databaseFile;
    try {
      return await _checkDatabaseFile(
        file: file,
        keys: _keys,
        reads: _startReads,
        inBackground: _inBackground,
      );
    } on KeyStoreException catch (error) {
      throw KeyStoreUnavailable(error.message);
    } on Exception {
      // Not known, so not certain: nothing may be deleted because of it.
      return false;
    }
  }

  /// Closes the database, if it is open, and completes once no connection is
  /// left, also of an earlier call that was not waited for.
  Future<void> close() async {
    final db = _database;
    _database = null;
    _repository = null;
    fallbackReason = null;
    if (db != null) {
      late final Future<void> closing;
      closing = db.close().whenComplete(() => _closing.remove(closing));
      _closing.add(closing);
    }
    await Future.wait([..._closing]);
  }

  /// Closing waits for the isolate of the database, which answers only once
  /// the statement it runs has ended, and never if it is stuck. So the wait
  /// has a limit, after which this fails and nothing was deleted; the next
  /// call waits for the same connection again (ADR 0043).
  @override
  Future<void> closeDatabase() async {
    try {
      await close().timeout(_closeTimeout);
    } on TimeoutException {
      throw const WorkStillRunning('the database did not close in time');
    } on Exception catch (error) {
      // Only the type, as in openDatabase.
      throw StorageFailed(
        'the database could not be closed (${error.runtimeType})',
      );
    }
  }

  @override
  Future<bool> isWipePending() => _wiper.isWipePending();

  @override
  Future<void> markWipePending() async {
    _requireClosed();
    await _wiper.markWipePending();
  }

  @override
  Future<void> deleteKey() => _wiper.deleteKey();

  @override
  Future<WidgetRemains> deletePrivateFiles() async {
    _requireClosed();
    return await _wiper.deletePrivateFiles();
  }

  @override
  Future<bool> resetAppIcon() => _wiper.resetAppIcon();

  @override
  Future<bool> wasWipeCompleted() => _wiper.wasWipeCompleted();

  @override
  Future<void> forgetCompletedWipe() => _wiper.forgetCompletedWipe();

  @override
  Future<void> clearWipeMarkers() => _wiper.clearWipeMarkers();

  @override
  Future<void> abandonWipe() => _wiper.abandonWipe();

  @override
  Future<void> discardRetiredMarker() => _wiper.discardRetiredMarker();

  void _requireClosed() {
    if (_database != null || _closing.isNotEmpty) {
      throw StateError('the wipe needs the database closed first');
    }
  }

  Future<void> _refuseWhileWiping(String what) async {
    if (await _wiper.isWipePending()) {
      throw StateError('$what while a wipe is pending');
    }
  }

  AppDatabase _openDatabase() {
    final db = _database;
    if (db == null) throw StateError('the database is not open');
    return db;
  }

  Future<DatasetRepository> _repositoryOrCreate() async {
    final cached = _repository;
    if (cached != null) return cached;
    final db = _openDatabase();
    final dir = (await _dirs()).dataset;
    return _repository = await _datasetRepository(db, dir);
  }
}
