// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/database/database_opener.dart';
import 'package:zadrya/core/database/encrypted_sqlite.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_record.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

import '../../../core/database/refused_reads.dart';
import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../fake_initialization_ports.dart' show PortOp, SimulatedCrash;

/// Serves the files of the working tree under their asset keys, and
/// [replacements] instead of some of them.
final class _DiskBundle extends CachingAssetBundle {
  new([this.replacements = const {}]);

  final Map<String, List<int>> replacements;

  @override
  Future<ByteData> load(String key) async {
    final replacement = replacements[key];
    return ByteData.sublistView(
      Uint8List.fromList(replacement ?? File(key).readAsBytesSync()),
    );
  }
}

/// A [FakeBackupExclusion] that also creates the directory, as both real
/// implementations do (ADR 0012).
final class _CreatingBackupExclusion extends FakeBackupExclusion {
  @override
  Future<void> ensureExcluded(Directory directory) async {
    await super.ensureExcluded(directory);
    directory.createSync(recursive: true);
  }
}

/// The real ports of one run of the app, killed after [crashAfter].
final class _CrashingPorts implements InitializationPorts {
  new(this.inner, this.crashAfter);

  final PlatformInitializationPorts inner;
  final PortOp crashAfter;

  Future<T> _run<T>(PortOp op, Future<T> Function() action) async {
    final result = await action();
    if (op == crashAfter) throw SimulatedCrash(op);
    return result;
  }

  @override
  Future<StoredKeyState> storedKeyState() =>
      _run(PortOp.storedKeyState, inner.storedKeyState);
  @override
  Future<bool> isOnboardingPending() =>
      _run(PortOp.isOnboardingPending, inner.isOnboardingPending);
  @override
  Future<void> markOnboardingPending() =>
      _run(PortOp.markOnboardingPending, inner.markOnboardingPending);
  @override
  Future<void> clearOnboardingPending() =>
      _run(PortOp.clearOnboardingPending, inner.clearOnboardingPending);
  @override
  Future<void> discardUnfinishedDatabase() =>
      _run(PortOp.discardUnfinishedDatabase, inner.discardUnfinishedDatabase);
  @override
  Future<void> discardMalformedKey() =>
      _run(PortOp.discardMalformedKey, inner.discardMalformedKey);
  @override
  Future<bool> databaseExists() =>
      _run(PortOp.databaseExists, inner.databaseExists);
  @override
  Future<void> createKey() => _run(PortOp.createKey, inner.createKey);
  @override
  Future<void> verifyStoredKey() =>
      _run(PortOp.verifyStoredKey, inner.verifyStoredKey);
  @override
  Future<void> excludeFromBackup() =>
      _run(PortOp.excludeFromBackup, inner.excludeFromBackup);
  @override
  Future<void> openDatabase() => _run(PortOp.openDatabase, inner.openDatabase);
  @override
  Future<void> loadBundledDataset() =>
      _run(PortOp.loadBundledDataset, inner.loadBundledDataset);
  @override
  Future<void> recordDatasetState() =>
      _run(PortOp.recordDatasetState, inner.recordDatasetState);
  @override
  Future<bool> isOnboardingDone() =>
      _run(PortOp.isOnboardingDone, inner.isOnboardingDone);
  @override
  Future<void> markOnboardingDone() =>
      _run(PortOp.markOnboardingDone, inner.markOnboardingDone);
  @override
  Future<void> closeDatabase() =>
      _run(PortOp.closeDatabase, inner.closeDatabase);
  @override
  Future<bool> isDatabaseUnreadable() =>
      _run(PortOp.isDatabaseUnreadable, inner.isDatabaseUnreadable);
  @override
  Future<bool> isWipePending() =>
      _run(PortOp.isWipePending, inner.isWipePending);
  @override
  Future<void> markWipePending() =>
      _run(PortOp.markWipePending, inner.markWipePending);
  @override
  Future<void> deleteKey() => _run(PortOp.deleteKey, inner.deleteKey);
  @override
  Future<WidgetRemains> deletePrivateFiles() =>
      _run(PortOp.deletePrivateFiles, inner.deletePrivateFiles);
  @override
  Future<bool> resetAppIcon() => _run(PortOp.resetAppIcon, inner.resetAppIcon);
  @override
  Future<void> clearWipeMarkers() =>
      _run(PortOp.clearWipeMarkers, inner.clearWipeMarkers);
  @override
  Future<void> abandonWipe() => _run(PortOp.abandonWipe, inner.abandonWipe);
  @override
  Future<void> discardRetiredMarker() =>
      _run(PortOp.discardRetiredMarker, inner.discardRetiredMarker);
  @override
  Future<WidgetRemains> oldWidgetRemains() =>
      _run(PortOp.oldWidgetRemains, inner.oldWidgetRemains);
  @override
  Future<bool> wasWipeCompleted() =>
      _run(PortOp.wasWipeCompleted, inner.wasWipeCompleted);
  @override
  Future<void> forgetCompletedWipe() =>
      _run(PortOp.forgetCompletedWipe, inner.forgetCompletedWipe);
}

/// What is told of the file of the iOS widgets when it [mayBeLeft].
WidgetRemains remains(bool mayBeLeft) =>
    mayBeLeft ? WidgetRemains.file : WidgetRemains.none;

/// The operations a start without a pending wipe calls: the others only
/// run in a wipe (ADR 0043) or an import (ADR 0051, whose crashes over real
/// files are in onboarding_import_test.dart), so a crash after them cannot
/// happen there.
final List<PortOp> startOps = [
  for (final op in PortOp.values)
    if (!const {
      PortOp.importRows,
      PortOp.commitImport,
      PortOp.closeDatabase,
      PortOp.isDatabaseUnreadable,
      PortOp.markWipePending,
      PortOp.deleteKey,
      PortOp.deletePrivateFiles,
      PortOp.clearWipeMarkers,
      PortOp.abandonWipe,
      PortOp.resetAppIcon,
      PortOp.wasWipeCompleted,
      PortOp.forgetCompletedWipe,
    }.contains(op))
      op,
];

/// Opens the real database, whose closing then waits for [gate].
OpenDatabase stuckOnClose(Future<void> gate) =>
    ({required file, required keys, inBackground = true}) async {
      final key = await keys.readKey();
      return AppDatabase(
        NativeDatabase.opened(openEncryptedSqlite(file.absolute.path, key))
            .interceptWith(_StuckOnClose(gate)),
      );
    };

final class _StuckOnClose extends QueryInterceptor {
  new(this.gate);

  final Future<void> gate;

  @override
  Future<void> close(QueryExecutor inner) async {
    await gate;
    await super.close(inner);
  }
}

/// [_file] on a full disk: a write empties it and then fails.
final class _FileOnFullDisk extends Fake implements File {
  new(this._file);

  final File _file;

  @override
  Uint8List readAsBytesSync() => _file.readAsBytesSync();

  @override
  void writeAsStringSync(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) {
    _file.writeAsStringSync('');
    throw FileSystemException('No space left on device', _file.path);
  }

  @override
  void deleteSync({bool recursive = false}) => _file.deleteSync();
}

/// Root ignores file permissions, so the tests that rely on them say why
/// they are skipped.
final Object asRoot =
    (Process.runSync('id', ['-u']).stdout as String).trim() == '0'
    ? 'root ignores file permissions'
    : false;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late Directory scratch;
  late AppDirectories dirs;
  late FakeKeyStore store;
  late _CreatingBackupExclusion backup;
  late FakeLostPickData lostPick;
  late FakeLocalNotifications notifications;
  late FakeSurfaceStore surfaces;
  late FakeAppIconSwitcher appIcon;
  final opened = <PlatformInitializationPorts>[];

  /// What the app ships instead of the files of the working tree.
  late Map<String, List<int>> shipped;

  /// The smallest valid dataset, for the groups that start the app hundreds of
  /// times. Reading the real one (1 MB) took four fifths of each start, enough
  /// for a busy machine to pass the time limit of a test. This one goes through
  /// the same code; the other tests start with the real one.
  final smallDataset = {
    bundledDatasetAsset: File(
      'test/fixtures/dataset/schema/substances/valid/minimal.json',
    ).readAsBytesSync(),
  };

  setUp(() {
    shipped = const {};
    temp = Directory.systemTemp.createTempSync('zadrya_first_launch_');
    scratch = Directory.systemTemp.createTempSync('zadrya_scratch_');
    dirs = AppDirectories(
      database: Directory('${temp.path}/database'),
      dataset: Directory('${temp.path}/dataset'),
    );
    store = FakeKeyStore();
    backup = _CreatingBackupExclusion();
    lostPick = FakeLostPickData();
    notifications = FakeLocalNotifications();
    surfaces = FakeSurfaceStore();
    appIcon = FakeAppIconSwitcher();
  });

  tearDown(() async {
    for (final ports in opened) {
      await ports.close();
    }
    opened.clear();
    temp.deleteSync(recursive: true);
    scratch.deleteSync(recursive: true);
  });

  /// The ports of one run of the app over the shared device state.
  PlatformInitializationPorts portsFor({
    Map<String, List<int>>? assets,
    Future<AppDirectories> Function()? directories,
    void Function(FileSystemEntity entity)? deleteEntity,
    OpenDatabase openDatabase = openAppDatabase,
    CheckDatabase checkDatabase = isDatabaseUnreadable,
    Duration closeTimeout = const Duration(seconds: 10),
    Duration lostPickTimeout = const Duration(seconds: 10),
    SurfaceStore? surfaceStore,
  }) {
    final ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(store),
      backup: backup,
      lostPick: lostPick,
      notifications: notifications,
      surfaces: surfaceStore ?? surfaces,
      appIcon: appIcon,
      closesAfterIconChange: true,
      liveDisplay: const NoLiveDisplay(),
      directories: directories ?? () async => dirs,
      scratchDirectories: () async => [scratch],
      deleteEntity: deleteEntity,
      datasetRepository: (db, dir) => createDatasetRepository(
        db,
        bundle: _DiskBundle(assets ?? shipped),
        directory: () async => dir,
      ),
      inBackground: false,
      openDatabaseFile: openDatabase,
      checkDatabaseFile: checkDatabase,
      closeTimeout: closeTimeout,
      lostPickTimeout: lostPickTimeout,
    );
    opened.add(ports);
    return ports;
  }

  /// One launch: initialize, and complete the onboarding when it is not.
  Future<InitializationResult> launch(InitializationPorts ports) async {
    final machine = FirstLaunchInitializer(ports);
    final result = await machine.initialize();
    if (result case InitializationReady(onboardingDone: false)) {
      return await machine.completeOnboarding();
    }
    return result;
  }

  test('the app directories are database/ and dataset/ in Application '
      'Support', () {
    expect(
      dirs.databaseFile.path,
      '${temp.path}/database/${AppDirectories.databaseFileName}',
    );
  });

  group('a fresh install', () {
    test('creates the key, the excluded directories, an encrypted database, '
        'dataset_state and the onboarding setting', () async {
      final ports = portsFor();

      expect(
        await launch(ports),
        const InitializationReady(
          keyOrigin: KeyOrigin.created,
          onboardingDone: true,
        ),
      );

      expect(store.storedKey, isNotNull);
      expect(backup.calls, [dirs.database.path, dirs.dataset.path]);
      final header = dirs.databaseFile.readAsBytesSync().take(15).toList();
      expect(header, isNot(ascii.encode('SQLite format 3')));

      final db = ports.database!;
      final state = await db.select(db.datasetStates).getSingle();
      expect(state.source, 'bundled');
      final setting = await db.select(db.settings).getSingle();
      expect(setting.key, onboardingCompletedSetting);
      expect(jsonDecode(setting.value), isTrue);
      expect(ports.fallbackReason, isNull);
      expect(dirs.onboardingMarker.existsSync(), isFalse);
    });

    test(
      'a later launch checks everything again and skips onboarding',
      () async {
        await launch(portsFor());
        final key = store.storedKey;

        final second = portsFor();
        final result = await FirstLaunchInitializer(second).initialize();

        expect(
          result,
          const InitializationReady(
            keyOrigin: KeyOrigin.existing,
            onboardingDone: true,
          ),
        );
        expect(store.storedKey, key);
        expect(store.writes, 1);
        expect(backup.calls, hasLength(4), reason: 'excluded at every start');
        // Only the first, whose onboarding was not done, looks for the file of
        // an earlier journal (ADR 0057).
        expect(surfaces.calls, ['protect', 'deleteOld', 'protect']);
      },
    );
  });

  test('a downloaded dataset that is gone falls back to the bundled one and '
      'keeps the reason for UC-13', () async {
    await launch(portsFor());
    final first = opened.single.database!;
    await first.customStatement(
      "UPDATE dataset_state SET source = 'downloaded', sha256 = ?",
      ['a' * 64],
    );
    await opened.single.close();

    final ports = portsFor();
    final result = await FirstLaunchInitializer(ports).initialize();

    expect(
      result,
      const InitializationReady(
        keyOrigin: KeyOrigin.existing,
        onboardingDone: true,
      ),
    );
    expect(ports.fallbackReason, isA<StoredDatasetMissingException>());
    final db = ports.database!;
    expect((await db.select(db.datasetStates).getSingle()).source, 'bundled');
  });

  test('a schema left half built at version 0 is completed', () async {
    final key = DatabaseKey.generate();
    store = FakeKeyStore(key: key);
    dirs.database.createSync(recursive: true);
    // The real statements, from a database created in full elsewhere.
    final fresh = File('${temp.path}/fresh.db');
    await (await openAppDatabase(
      file: fresh,
      keys: DatabaseKeyManager(FakeKeyStore(key: key)),
      inBackground: false,
    )).close();
    final source = openEncryptedSqlite(fresh.path, key);
    String sqlOf(String name) =>
        source.select('SELECT sql FROM sqlite_master WHERE name = ?', [
              name,
            ]).single['sql']
            as String;
    // Two tables and one index, as a crash in the middle of creating the
    // schema could leave them before the creation was made atomic.
    openEncryptedSqlite(dirs.databaseFile.path, key)
      ..execute(sqlOf('setting'))
      ..execute(sqlOf('experience'))
      ..execute(sqlOf('experience_sort_at'))
      ..close();
    source.close();

    final result = await launch(portsFor());

    expect(
      result,
      const InitializationReady(
        keyOrigin: KeyOrigin.existing,
        onboardingDone: true,
      ),
    );
    expect(store.writes, 0);
  });

  test('an iOS reinstall reuses the stored key for a new database', () async {
    final key = DatabaseKey.generate();
    store = FakeKeyStore(key: key);

    expect(
      await launch(portsFor()),
      const InitializationReady(
        keyOrigin: KeyOrigin.existing,
        onboardingDone: true,
      ),
    );
    expect(store.writes, 0);
    expect(store.storedKey, key);
    expect(dirs.databaseFile.existsSync(), isTrue);
  });

  test('a database without its key fails closed: no key is created and the '
      'file is kept byte for byte', () async {
    await launch(portsFor());
    await opened.single.close();
    final bytes = dirs.databaseFile.readAsBytesSync();
    await store.delete();
    final writes = store.writes;

    final result = await FirstLaunchInitializer(portsFor()).initialize();

    expect(
      result,
      const InitializationFailed(
        InitializationStep.key,
        KeyMissingForExistingDatabase(),
      ),
    );
    expect(store.storedKey, isNull);
    expect(store.writes, writes);
    expect(dirs.databaseFile.readAsBytesSync(), bytes);
  });

  group('the marker of an unfinished onboarding (ADR 0015)', () {
    test('is written before the database and kept until the onboarding is '
        'recorded', () async {
      final ports = portsFor();
      final machine = FirstLaunchInitializer(ports);

      expect(await machine.initialize(), isA<InitializationReady>());
      expect(dirs.onboardingMarker.existsSync(), isTrue);
      expect(dirs.onboardingMarker.lengthSync(), 0, reason: 'holds nothing');
      expect(backup.calls, contains(dirs.database.path));

      await machine.completeOnboarding();
      expect(dirs.onboardingMarker.existsSync(), isFalse);
    });

    test('left by a crash after the onboarding was recorded is removed at '
        'the next start', () async {
      await launch(portsFor());
      await opened.single.close();
      dirs.onboardingMarker.createSync();

      expect(
        await FirstLaunchInitializer(portsFor()).initialize(),
        const InitializationReady(
          keyOrigin: KeyOrigin.existing,
          onboardingDone: true,
        ),
      );
      expect(dirs.onboardingMarker.existsSync(), isFalse);
    });

    test('with a lost key, the database and its side files are deleted and '
        'the start continues as a fresh install', () async {
      final first = portsFor();
      expect(
        await FirstLaunchInitializer(first).initialize(),
        isA<InitializationReady>(),
      );
      await first.close();
      final oldKey = store.storedKey;
      final side = dirs.databaseSideFiles;
      for (final file in side) {
        file.writeAsStringSync('stale');
      }
      await store.delete();

      final ports = portsFor();
      final machine = FirstLaunchInitializer(ports);
      expect(
        await machine.initialize(),
        const InitializationReady(
          keyOrigin: KeyOrigin.created,
          onboardingDone: false,
        ),
      );
      expect(store.storedKey, isNot(oldKey));
      for (final file in side) {
        expect(
          file.existsSync() && file.readAsStringSync() == 'stale',
          isFalse,
          reason: file.path,
        );
      }
      expect(dirs.onboardingMarker.existsSync(), isTrue);
      final db = ports.database!;
      expect(await db.select(db.datasetStates).get(), hasLength(1));
      expect(await machine.completeOnboarding(), isA<InitializationReady>());
    });

    test('a completed database is never deleted by the ports', () async {
      await launch(portsFor());
      await opened.single.close();
      await store.delete();
      final bytes = dirs.databaseFile.readAsBytesSync();

      await expectLater(
        portsFor().discardUnfinishedDatabase(),
        throwsStateError,
      );
      expect(dirs.databaseFile.readAsBytesSync(), bytes);
    });

    test(
      'a database with a stored key is never deleted by the ports',
      () async {
        final first = portsFor();
        await FirstLaunchInitializer(first).initialize();
        await first.close();

        await expectLater(
          portsFor().discardUnfinishedDatabase(),
          throwsStateError,
        );
        expect(dirs.databaseFile.existsSync(), isTrue);
      },
    );

    test('an open database is never deleted by the ports', () async {
      final ports = portsFor();
      await FirstLaunchInitializer(ports).initialize();
      await store.delete();

      await expectLater(ports.discardUnfinishedDatabase(), throwsStateError);
      expect(dirs.databaseFile.existsSync(), isTrue);
    });

    test('is never written next to an existing database', () async {
      await launch(portsFor());
      await opened.single.close();

      await expectLater(portsFor().markOnboardingPending(), throwsStateError);
      expect(dirs.onboardingMarker.existsSync(), isFalse);
    });

    test(
      'is never written next to a database entry whose stat fails',
      () async {
        dirs.database.createSync(recursive: true);
        // A dangling link: `existsSync` answers false, the listing shows it.
        Link(dirs.databaseFile.path).createSync('${temp.path}/nowhere');
        expect(dirs.databaseFile.existsSync(), isFalse);

        await expectLater(
          portsFor().markOnboardingPending(),
          throwsA(isA<StorageFailed>()),
        );
        expect(dirs.onboardingMarker.existsSync(), isFalse);
      },
    );

    test('is never removed before the onboarding is recorded', () async {
      final ports = portsFor();
      await FirstLaunchInitializer(ports).initialize();

      await expectLater(ports.clearOnboardingPending(), throwsStateError);
      expect(dirs.onboardingMarker.existsSync(), isTrue);
    });

    test('that cannot be written is a storage failure', () async {
      await expectLater(
        portsFor().markOnboardingPending(),
        throwsA(isA<StorageFailed>()),
        reason: 'no directory yet',
      );
    });
  });

  group('a malformed stored key', () {
    test('is replaced when no database exists', () async {
      store = FakeKeyStore(key: DatabaseKey.generate())..malformed = true;

      expect(
        await launch(portsFor()),
        const InitializationReady(
          keyOrigin: KeyOrigin.created,
          onboardingDone: true,
        ),
      );
      expect(store.deletes, 1);
      expect(store.writes, 1);
      expect(store.malformed, isFalse);
      expect(dirs.databaseFile.existsSync(), isTrue);
    });

    test('is kept, and the database too, when a database exists', () async {
      await launch(portsFor());
      await opened.single.close();
      final bytes = dirs.databaseFile.readAsBytesSync();
      store.malformed = true;
      final writes = store.writes;

      final result = await FirstLaunchInitializer(portsFor()).initialize();

      expect(
        result,
        isA<InitializationFailed>()
            .having((r) => r.step, 'step', InitializationStep.key)
            .having((r) => r.failure, 'failure', isA<StoredKeyMalformed>()),
      );
      expect(store.malformed, isTrue);
      expect(store.deletes, 0);
      expect(store.writes, writes);
      expect(dirs.databaseFile.readAsBytesSync(), bytes);
    });

    test('is never discarded by the ports while a database exists', () async {
      await launch(portsFor());
      await opened.single.close();
      store.malformed = true;

      await expectLater(portsFor().discardMalformedKey(), throwsStateError);
      expect(store.malformed, isTrue);
      expect(store.deletes, 0);
    });

    test('that cannot be deleted is a key store failure', () async {
      store
        ..malformed = true
        ..fault = FakeKeyStoreFault.failDelete;

      await expectLater(
        portsFor().discardMalformedKey(),
        throwsA(isA<KeyStoreUnavailable>()),
      );
    });
  });

  group('key store failures stop before any file is written', () {
    for (final (fault, step) in [
      (FakeKeyStoreFault.failWrite, 'write'),
      (FakeKeyStoreFault.failRead, 'read'),
      (FakeKeyStoreFault.readBackMismatch, 'read back'),
      (FakeKeyStoreFault.dropWrite, 'keep the value'),
    ]) {
      test('a key store that fails to $step', () async {
        store.fault = fault;

        final result = await FirstLaunchInitializer(portsFor()).initialize();

        expect(
          result,
          isA<InitializationFailed>()
              .having((r) => r.step, 'step', InitializationStep.key)
              .having((r) => r.failure, 'failure', isA<KeyStoreUnavailable>()),
        );
        expect(temp.listSync(), isEmpty, reason: 'no directory, no database');
      });
    }

    test('then a retry succeeds', () async {
      store.fault = FakeKeyStoreFault.failWrite;
      final machine = FirstLaunchInitializer(portsFor());
      expect(await machine.initialize(), isA<InitializationFailed>());

      store.fault = FakeKeyStoreFault.none;

      expect(await machine.initialize(), isA<InitializationReady>());
    });

    test('a stored key that cannot be read back again', () async {
      store = FakeKeyStore(key: DatabaseKey.generate());
      final ports = portsFor();
      expect(await ports.storedKeyState(), StoredKeyState.valid);

      store.fault = FakeKeyStoreFault.failRead;
      await expectLater(
        ports.verifyStoredKey(),
        throwsA(isA<KeyStoreUnavailable>()),
      );
      await expectLater(
        ports.openDatabase(),
        throwsA(isA<KeyStoreUnavailable>()),
      );
      expect(dirs.databaseFile.existsSync(), isFalse);
    });
  });

  test('a file of the widgets that could end up in a backup, and cannot be '
      'deleted, stops the start before the database', () async {
    surfaces.failing['protect'] = SurfaceStoreFailure.deleteFailed;

    final result = await FirstLaunchInitializer(portsFor()).initialize();

    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.backupExclusion)
          .having((r) => r.failure, 'failure', isA<BackupExclusionFailed>()),
    );
    expect(dirs.databaseFile.existsSync(), isFalse);
  });

  test('a store of the widgets that gives no usable answer, or none in time, '
      'stops the start too', () async {
    Future<void> stops() async => expect(
      await FirstLaunchInitializer(
        portsFor(lostPickTimeout: const Duration(milliseconds: 20)),
      ).initialize(),
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.backupExclusion)
          .having((r) => r.failure, 'failure', isA<BackupExclusionFailed>()),
    );
    surfaces.failing['protect'] = SurfaceStoreFailure.unavailable;
    await stops();
    surfaces.failing.clear();
    surfaces.onCall = (_) => Completer<void>().future;
    await stops();
    expect(dirs.databaseFile.existsSync(), isFalse);

    surfaces.onCall = null;
    expect(await launch(portsFor()), isA<InitializationReady>());
  });

  test('a backup exclusion failure is surfaced and nothing is written into '
      'the directory', () async {
    backup.failWith = BackupExclusionFailure.setFailed;

    final result = await FirstLaunchInitializer(portsFor()).initialize();

    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.backupExclusion)
          .having(
            (r) => r.failure.detail,
            'detail',
            contains('setFailed: ${dirs.database.path}'),
          ),
    );
    expect(dirs.databaseFile.existsSync(), isFalse);
  });

  test('a database the stored key does not decrypt is kept', () async {
    await launch(portsFor());
    await opened.single.close();
    final bytes = dirs.databaseFile.readAsBytesSync();
    store = FakeKeyStore(key: DatabaseKey.generate());

    final result = await FirstLaunchInitializer(portsFor()).initialize();

    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.database)
          .having((r) => r.failure, 'failure', isA<DatabaseUnreadable>()),
    );
    expect(dirs.databaseFile.readAsBytesSync(), bytes);
  });

  group('a database that cannot be read (ADR 0061)', () {
    late DatabaseKey key;
    late List<int> healthy;

    setUp(() async {
      shipped = smallDataset;
      await launch(portsFor());
      await opened.single.close();
      key = store.storedKey!;
      healthy = dirs.databaseFile.readAsBytesSync();
    });

    /// The first page, from 1, of the b-tree of [table].
    int pageOf(String table) {
      final raw = openEncryptedSqlite(dirs.databaseFile.path, key);
      try {
        return raw
                .select('SELECT rootpage FROM sqlite_master WHERE name = ?', [
                  table,
                ])
                .single
                .values
                .single!
            as int;
      } finally {
        raw.close();
      }
    }

    void damagePage(int page) =>
        dirs.databaseFile.openSync(mode: FileMode.append)
          ..setPositionSync((page - 1) * 4096 + 100)
          ..writeFromSync(List.filled(16, 0x55))
          ..closeSync();

    Matcher stopsAt(InitializationStep step, Matcher failure) =>
        isA<InitializationFailed>()
            .having((r) => r.step, 'step', step)
            .having((r) => r.failure, 'failure', failure);

    final unreadable = isA<DatabaseUnreadable>();

    for (final (name, step, damage) in [
      (
        'whose first page is damaged',
        InitializationStep.database,
        () => damagePage(1),
      ),
      (
        'cut short',
        InitializationStep.database,
        () => dirs.databaseFile.writeAsBytesSync(healthy.sublist(0, 40000)),
      ),
      (
        'whose dataset_state is damaged',
        InitializationStep.datasetState,
        () => damagePage(pageOf('dataset_state')),
      ),
      (
        'whose settings are damaged',
        InitializationStep.onboarding,
        () => damagePage(pageOf('setting')),
      ),
    ]) {
      test('$name stops the start, is kept, and is wiped only when '
          'asked', () async {
        damage();
        final damaged = dirs.databaseFile.readAsBytesSync();
        final ports = portsFor();

        for (var attempt = 0; attempt < 2; attempt++) {
          expect(
            await FirstLaunchInitializer(ports).initialize(),
            stopsAt(step, unreadable),
          );
          expect(dirs.databaseFile.readAsBytesSync(), damaged);
          expect(store.storedKey, key);
          expect(dirs.wipeMarker.existsSync(), isFalse);
        }

        expect(
          await DataWipe(ports).wipe(loss: JournalLoss.database),
          const WipeCompleted(),
        );
        expect(store.storedKey, isNull);
        expect(dirs.databaseFile.existsSync(), isFalse);
        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(store.storedKey, isNot(key));
      });

      test('$name that can be read again is not wiped', () async {
        damage();
        final ports = portsFor();
        expect(
          await FirstLaunchInitializer(ports).initialize(),
          stopsAt(step, unreadable),
        );

        await ports.close();
        dirs.databaseFile.writeAsBytesSync(healthy);
        expect(
          await DataWipe(ports).wipe(loss: JournalLoss.database),
          const WipeNotStarted(JournalLoss.database),
        );

        expect(dirs.wipeMarker.existsSync(), isFalse);
        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(store.storedKey, key);
      });
    }

    test('page by page: the last check agrees with the start, and with no '
        'damage it says no', () async {
      final pages = healthy.length ~/ 4096;
      final datasetState = pageOf('dataset_state');
      final found = <int>[];
      // Page 0 is no damage.
      for (var page = 0; page <= pages; page++) {
        dirs.databaseFile.writeAsBytesSync(healthy);
        if (page > 0) damagePage(page);
        final ports = portsFor();
        final result = await FirstLaunchInitializer(ports).initialize();
        await ports.close();

        final unreadableAtStart =
            result is InitializationFailed &&
            result.failure is DatabaseUnreadable;
        expect(
          result,
          unreadableAtStart ? anything : isA<InitializationReady>(),
          reason: 'page $page',
        );
        expect(
          await portsFor().isDatabaseUnreadable(),
          unreadableAtStart,
          reason: 'page $page',
        );
        if (unreadableAtStart) found.add(page);
      }
      expect(found, containsAll([1, datasetState]));
      expect(found, isNot(contains(0)));
      expect(found.length, lessThan(pages));
    });

    test('damage only a write of the start meets is a storage failure, never '
        'an offer', () async {
      openEncryptedSqlite(dirs.databaseFile.path, key)
        ..execute('DELETE FROM dataset_state')
        ..close();
      final ports = portsFor(
        openDatabase:
            ({required file, required keys, inBackground = true}) async =>
                AppDatabase(
                  NativeDatabase.opened(
                    openEncryptedSqlite(file.path, await keys.readKey()),
                  ).interceptWith(_DamageOnInsert()),
                ),
      );

      for (var attempt = 0; attempt < 2; attempt++) {
        expect(
          await FirstLaunchInitializer(ports).initialize(),
          stopsAt(InitializationStep.datasetState, isA<StorageFailed>()),
        );
        expect(
          await DataWipe(ports).wipe(loss: JournalLoss.database),
          const WipeNotStarted(JournalLoss.database),
        );
        expect(store.storedKey, key);
        expect(dirs.databaseFile.existsSync(), isTrue);
        expect(dirs.wipeMarker.existsSync(), isFalse);
      }
    });

    /// The ports, whose own read of the file is refused when SQLite's are.
    PlatformInitializationPorts refusedPorts(RefusedReads refused) => portsFor(
      checkDatabase:
          ({
            required file,
            required keys,
            required reads,
            inBackground = true,
          }) => isDatabaseUnreadable(
            file: file,
            keys: keys,
            reads: reads,
            inBackground: inBackground,
            readWhole: (path) =>
                !refused.refusesWholeFile(path) && readWholeFile(path),
          ),
    );

    Future<bool> atStart(RefusedReads refused) async {
      final ports = refusedPorts(refused);
      final result = await withRefusedReads(
        refused,
        FirstLaunchInitializer(ports).initialize,
      );
      await ports.close();
      return result is InitializationFailed &&
          result.failure is DatabaseUnreadable;
    }

    Future<bool> atLastCheck(RefusedReads refused) =>
        withRefusedReads(refused, refusedPorts(refused).isDatabaseUnreadable);

    group('is not what a refused read is called', () {
      void cannotParse() => openEncryptedSqlite(dirs.databaseFile.path, key)
        ..execute('PRAGMA writable_schema = ON')
        ..execute(
          "UPDATE sqlite_master SET sql = sql || ' FUTURE OPTION' "
          "WHERE name = 'experience'",
        )
        ..close();

      for (final (file, prepare) in [
        ('a healthy file', () {}),
        ('an intact schema that cannot be parsed', cannotParse),
      ]) {
        for (final (moment, isUnreadable) in [
          ('at start', atStart),
          ('in the last check', atLastCheck),
        ]) {
          for (final error in ReadError.values) {
            test('$file, $moment, ${error.name}', () async {
              prepare();
              final all = RefusedReads.none();
              expect(await isUnreadable(all), isFalse);
              expect(all.count, greaterThan(3));
              final wrong = <String>[
                for (var read = 1; read <= all.count; read++)
                  for (final refused in [
                    RefusedReads.once(read, error),
                    RefusedReads.from(read, error),
                  ])
                    if (await isUnreadable(refused)) '$refused',
                for (var page = 1; page <= healthy.length ~/ 4096; page++)
                  if (await isUnreadable(RefusedReads.ofPage(page, error)))
                    '${error.name}, page $page',
              ];
              expect(wrong, isEmpty, reason: 'of ${all.count} reads');
            });
          }
        }
      }
    });

    group('with a hot journal, which SQLite rolls back first', () {
      late File journal;
      late List<int> hotDatabase;
      late List<int> hotJournal;

      /// What a kill in the middle of a write leaves: a database with some of
      /// the new pages, and the journal with the old ones.
      void leaveHotJournal() {
        dirs.databaseFile.writeAsBytesSync(hotDatabase);
        journal.writeAsBytesSync(hotJournal);
      }

      setUp(() {
        journal = File('${dirs.databaseFile.path}-journal');
        final db = openEncryptedSqlite(dirs.databaseFile.path, key)
          // So small that the transaction has to write pages before it ends.
          ..execute('PRAGMA cache_size = 1')
          ..execute('BEGIN')
          ..execute('DELETE FROM dataset_state')
          ..execute('DELETE FROM setting');
        for (var i = 0; i < 40; i++) {
          db.execute('INSERT INTO setting (key, value) VALUES (?, ?)', [
            'key $i',
            '"${'x' * 1000}"',
          ]);
        }
        hotDatabase = dirs.databaseFile.readAsBytesSync();
        hotJournal = journal.readAsBytesSync();
        db
          ..execute('ROLLBACK')
          ..close();
        expect(hotDatabase, isNot(healthy));
        leaveHotJournal();
      });

      test('a healthy one opens, with what was there before', () async {
        expect(await portsFor().isDatabaseUnreadable(), isFalse);
        leaveHotJournal();
        expect(
          await FirstLaunchInitializer(portsFor()).initialize(),
          const InitializationReady(
            keyOrigin: KeyOrigin.existing,
            onboardingDone: true,
          ),
        );
        expect(journal.existsSync(), isFalse);
      });

      test('a damaged page in it stops SQLite too, which is only believed once '
          'the files no longer change', () async {
        void damageJournal() {
          leaveHotJournal();
          journal.writeAsBytesSync([...hotJournal]..[600] ^= 0xff);
        }

        damageJournal();
        // The first attempt is refused. The second starts to undo the write,
        // which shortens the database, and stops at the damaged page.
        final refused = RefusedReads.once(1, ReadError.eio, suffix: '-journal');
        expect(await atLastCheck(refused), isFalse);
        expect(dirs.databaseFile.lengthSync(), lessThan(hotDatabase.length));
        expect(await portsFor().isDatabaseUnreadable(), isTrue);

        damageJournal();
        expect(await atStart(RefusedReads.none()), isTrue);
      });

      for (final (moment, isUnreadable) in [
        ('at start', atStart),
        ('in the last check', atLastCheck),
      ]) {
        for (final suffix in ['-journal', '.db', '']) {
          for (final error in ReadError.values) {
            test('a refused read is not damage, $moment, '
                '${suffix.isEmpty ? 'any file' : suffix}, '
                '${error.name}', () async {
              final all = RefusedReads.none(suffix: suffix);
              expect(await isUnreadable(all), isFalse);
              expect(all.count, greaterThan(3));
              final wrong = <String>[];
              for (var read = 1; read <= all.count; read++) {
                for (final refused in [
                  RefusedReads.once(read, error, suffix: suffix),
                  RefusedReads.from(read, error, suffix: suffix),
                ]) {
                  leaveHotJournal();
                  if (await isUnreadable(refused)) wrong.add('$refused');
                }
              }
              expect(wrong, isEmpty, reason: 'of ${all.count} reads');

              // Once the errors stop, the journal opens.
              expect(
                await FirstLaunchInitializer(portsFor()).initialize(),
                isA<InitializationReady>(),
              );
            });
          }
        }
      }
    });

    test('in the background is found as on this isolate', () async {
      damagePage(pageOf('setting'));
      final db = await openAppDatabase(
        file: dirs.databaseFile,
        keys: DatabaseKeyManager(store),
      );
      addTearDown(db.close);
      await expectLater(
        db.select(db.settings).get(),
        throwsA(predicate(saysDatabaseUnreadable)),
      );
    });

    test('is not what any other error on opening it is called', () async {
      final corrupt = SqliteException(extendedResultCode: 11, message: 'x');
      for (final error in <Exception>[
        // A migration that fails, whatever its error.
        corrupt,
        for (final code in [5, 7, 10, 13, 14])
          SqliteException(extendedResultCode: code, message: 'x'),
        const DatabaseEngineException('no cipher'),
        const FileSystemException('no storage left'),
      ]) {
        final ports = portsFor(
          openDatabase: ({
            required file,
            required keys,
            inBackground = true,
          }) async => throw error,
        );
        expect(
          await FirstLaunchInitializer(ports).initialize(),
          stopsAt(InitializationStep.database, isA<StorageFailed>()),
        );
      }
    });

    test('is not assumed when the last check fails', () async {
      final ports = portsFor(
        checkDatabase: ({
          required file,
          required keys,
          required reads,
          inBackground = true,
        }) async => throw const FileSystemException('busy'),
      );
      expect(await ports.isDatabaseUnreadable(), isFalse);

      store.fault = FakeKeyStoreFault.failRead;
      await expectLater(
        portsFor().isDatabaseUnreadable(),
        throwsA(isA<KeyStoreUnavailable>()),
      );
    });

    test('is checked only once it is closed', () async {
      final ports = portsFor();
      await ports.openDatabase();
      await expectLater(ports.isDatabaseUnreadable(), throwsStateError);
    });
  });

  test('a database from a newer app is kept', () async {
    await launch(portsFor());
    await opened.single.close();
    openEncryptedSqlite(dirs.databaseFile.path, store.storedKey!)
      ..execute('PRAGMA user_version = 99')
      ..close();

    final result = await FirstLaunchInitializer(portsFor()).initialize();

    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.database)
          .having((r) => r.failure, 'failure', isA<DatabaseFromNewerApp>()),
    );
    expect(dirs.databaseFile.existsSync(), isTrue);
  });

  test('a database path that is not a file is a storage failure', () async {
    Directory(dirs.databaseFile.path).createSync(recursive: true);
    store = FakeKeyStore(key: DatabaseKey.generate());

    final result = await FirstLaunchInitializer(portsFor()).initialize();

    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.database)
          .having((r) => r.failure, 'failure', isA<StorageFailed>()),
    );
  });

  test('unavailable app directories are a storage failure', () async {
    final ports = portsFor(
      directories: () async =>
          throw const FileSystemException('no Application Support'),
    );

    final result = await FirstLaunchInitializer(ports).initialize();

    // The first thing a start reads is the wipe marker (ADR 0043).
    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.wipe)
          .having((r) => r.failure, 'failure', isA<StorageFailed>()),
    );
  });

  test('an invalid bundled dataset is a build defect', () async {
    final ports = portsFor(
      assets: {bundledDatasetAsset: utf8.encode('{"schemaVersion": "1.0.0"}')},
    );

    final result = await FirstLaunchInitializer(ports).initialize();

    expect(
      result,
      isA<InitializationFailed>()
          .having((r) => r.step, 'step', InitializationStep.bundledDataset)
          .having((r) => r.failure, 'failure', isA<BundledDatasetInvalid>()),
    );
    final db = ports.database!;
    expect(await db.select(db.datasetStates).get(), isEmpty);
  });

  test('settings need an open database', () async {
    final ports = portsFor();

    expect(ports.isOnboardingDone, throwsStateError);
    expect(ports.markOnboardingDone, throwsStateError);
  });

  test('storage errors after opening are typed failures', () async {
    final ports = portsFor();
    await FirstLaunchInitializer(ports).initialize();
    await ports.database!.customStatement('DROP TABLE setting');
    await ports.database!.customStatement('DROP TABLE dataset_state');

    await expectLater(ports.isOnboardingDone(), throwsA(isA<StorageFailed>()));
    await expectLater(
      ports.markOnboardingDone(),
      throwsA(isA<StorageFailed>()),
    );
    await expectLater(
      ports.recordDatasetState(),
      throwsA(isA<StorageFailed>()),
    );
  });

  group('a launch killed after any operation resumes correctly', () {
    setUp(() => shipped = smallDataset);

    /// One launch on the real stack, killed after [crash] if it gets there;
    /// returns whether it was killed.
    Future<bool> killedLaunch(PortOp crash) async {
      var killed = false;
      try {
        await launch(_CrashingPorts(portsFor(), crash));
      }
      // The simulated crash is an Error on purpose; only the test catches
      // it, as the process death it stands for.
      // ignore: avoid_catching_errors
      on SimulatedCrash catch (crashed) {
        expect(crashed.op, crash);
        killed = true;
      }
      // The process is gone: its connection closes with it.
      await opened.last.close();
      return killed;
    }

    /// Wipes the device back to a fresh install, or to an iOS reinstall
    /// when [keyed] (the Keychain kept the key, the files are gone), whose
    /// stored value is not a key when [malformed].
    Future<DatabaseKey?> resetDevice({
      required bool keyed,
      bool malformed = false,
    }) async {
      for (final ports in opened) {
        await ports.close();
      }
      opened.clear();
      for (final entity in [...temp.listSync(), ...scratch.listSync()]) {
        entity.deleteSync(recursive: true);
      }
      final key = keyed ? DatabaseKey.generate() : null;
      store = FakeKeyStore(key: key)..malformed = malformed;
      backup = _CreatingBackupExclusion();
      return malformed ? null : key;
    }

    for (final first in startOps) {
      test('a fresh install killed after ${first.name}, losing the key it '
          'wrote, then started again', () async {
        await resetDevice(keyed: false);

        final killed = await killedLaunch(first);
        // An Android key not yet on disk dies with the process (ADR 0009).
        final lost = killed && store.storedKey != null;
        if (lost) await store.delete();
        final result = await launch(portsFor());

        if (lost && first == PortOp.clearOnboardingPending) {
          // The one window left (ADR 0015): the onboarding completed, so
          // the database is kept.
          expect(
            result,
            const InitializationFailed(
              InitializationStep.key,
              KeyMissingForExistingDatabase(),
            ),
          );
          expect(dirs.databaseFile.existsSync(), isTrue);
          return;
        }
        expect(
          result,
          isA<InitializationReady>().having(
            (r) => r.onboardingDone,
            'onboardingDone',
            isTrue,
          ),
        );
        expect(dirs.onboardingMarker.existsSync(), isFalse);
        final db = opened.last.database!;
        expect(await db.select(db.datasetStates).get(), hasLength(1));
      });
    }

    for (final (start, keyed, malformed) in [
      ('a fresh install', false, false),
      ('an iOS reinstall', true, false),
      ('a malformed key and no database', true, true),
    ]) {
      for (final first in startOps) {
        test('$start killed after ${first.name}, then after each operation '
            'of the next launch', () async {
          for (final second in [null, ...startOps]) {
            final key = await resetDevice(keyed: keyed, malformed: malformed);

            await killedLaunch(first);
            if (second != null) await killedLaunch(second);
            final result = await launch(portsFor());

            final reason = 'then killed after ${second?.name}';
            expect(
              result,
              isA<InitializationReady>().having(
                (r) => r.onboardingDone,
                'onboardingDone',
                isTrue,
              ),
              reason: reason,
            );
            // One key for the life of the database, never replaced.
            expect(store.writes, key != null ? 0 : 1, reason: reason);
            expect(store.malformed, isFalse, reason: reason);
            if (key != null) expect(store.storedKey, key, reason: reason);
            final db = opened.last.database!;
            expect(
              await db.select(db.datasetStates).get(),
              hasLength(1),
              reason: reason,
            );
          }
        });
      }
    }

    group('a wipe (ADR 0043)', () {
      /// An onboarded device with a stored setting, a downloaded dataset,
      /// another file in Application Support and an export in the cache;
      /// returns its key.
      Future<DatabaseKey> onboarded() async {
        await resetDevice(keyed: false);
        final ports = portsFor();
        expect(await launch(ports), isA<InitializationReady>());
        final db = ports.database!;
        await db.write(
          () => db
              .into(db.settings)
              .insert(SettingsCompanion.insert(key: 'test.secret', value: '1')),
        );
        File('${dirs.dataset.path}/abc/substances.json')
          ..createSync(recursive: true)
          ..writeAsStringSync('{}');
        File('${temp.path}/plugin.state').writeAsStringSync('x');
        File('${scratch.path}/export.zadrya').writeAsStringSync('export');
        lostPick.stored = true;
        notifications.pending[1] = (
          const LocalNotification(
            id: 1,
            title: 'Reminder',
            body: 'secret',
            channelName: 'Reminders',
          ),
          DateTime.utc(2027),
        );
        notifications.shown[2] = notifications.pending[1]!.$1;
        surfaces.stored = const NothingActive();
        appIcon.icon = AppIcon.gold;
        await ports.close();
        return store.storedKey!;
      }

      Future<List<Object?>> secrets() {
        final db = opened.last.database!;
        return (db.select(
          db.settings,
        )..where((s) => s.key.equals('test.secret'))).get();
      }

      const wipeOps = [
        PortOp.closeDatabase,
        PortOp.markWipePending,
        PortOp.deleteKey,
        PortOp.storedKeyState,
        PortOp.deletePrivateFiles,
        PortOp.resetAppIcon,
        PortOp.clearWipeMarkers,
      ];

      for (final first in [...wipeOps, PortOp.isDatabaseUnreadable]) {
        test('of an unreadable database killed after ${first.name} is '
            'finished by the next start, or never began', () async {
          final oldKey = await onboarded();
          final file = dirs.databaseFile;
          final cut = file.readAsBytesSync().sublist(0, 40000);
          file.writeAsBytesSync(cut);
          await expectLater(
            DataWipe(_CrashingPorts(portsFor(), first))
                .wipe(loss: JournalLoss.database),
            throwsA(isA<SimulatedCrash>()),
          );
          final started =
              dirs.wipeMarker.existsSync() || store.storedKey == null;

          final result = await launch(portsFor());

          if (started) {
            expect(result, isA<InitializationReady>());
            expect(store.storedKey, isNot(oldKey));
            expect(await secrets(), isEmpty);
            expect(scratch.listSync(), isEmpty);
            expect(notifications.texts, isEmpty);
            expect(surfaces.stored, isNull);
          } else {
            expect(
              result,
              isA<InitializationFailed>().having(
                (r) => r.failure,
                'failure',
                isA<DatabaseUnreadable>(),
              ),
            );
            expect(store.storedKey, oldKey);
            expect(file.readAsBytesSync(), cut);
            expect(notifications.texts, hasLength(2));
            expect(surfaces.stored, isNotNull);
          }
          expect(dirs.wipeMarker.existsSync(), isFalse);
        });
      }

      for (final first in wipeOps) {
        test('killed after ${first.name}, then a start killed after each '
            'operation, ends in a clean first launch', () async {
          for (final second in [null, ...PortOp.values]) {
            final oldKey = await onboarded();
            try {
              await DataWipe(_CrashingPorts(portsFor(), first)).wipe();
            }
            // The simulated crash is an Error on purpose; only the test
            // catches it, as the process death it stands for.
            // ignore: avoid_catching_errors
            on SimulatedCrash catch (crashed) {
              expect(crashed.op, first);
            }
            await opened.last.close();
            final started =
                dirs.wipeMarker.existsSync() || store.storedKey == null;
            if (second != null) await killedLaunch(second);
            final result = await launch(portsFor());

            final reason = 'then killed after ${second?.name}';
            expect(
              result,
              isA<InitializationReady>().having(
                (r) => r.onboardingDone,
                'onboardingDone',
                isTrue,
              ),
              reason: reason,
            );
            expect(dirs.wipeMarker.existsSync(), isFalse, reason: reason);
            expect(dirs.onboardingMarker.existsSync(), isFalse);
            if (started) {
              // One new key, and nothing of the old life is readable.
              expect(store.storedKey, isNot(oldKey), reason: reason);
              expect(await secrets(), isEmpty, reason: reason);
              expect(File('${temp.path}/plugin.state').existsSync(), isFalse);
              expect(scratch.listSync(), isEmpty, reason: reason);
              expect(lostPick.stored, isFalse, reason: reason);
              expect(notifications.texts, isEmpty, reason: reason);
              expect(surfaces.stored, isNull, reason: reason);
              expect(appIcon.icon, AppIcon.main, reason: reason);
            } else {
              // Killed before the marker: nothing happened.
              expect(appIcon.icon, AppIcon.gold, reason: reason);
              expect(store.storedKey, oldKey, reason: reason);
              expect(await secrets(), hasLength(1), reason: reason);
            }
          }
        });
      }

      group('that changed the icon back, after which Android closes the app '
          '(ADR 0059)', () {
        /// The next start, up to the welcome screen: whether it tells that
        /// the wipe was completed, and why.
        Future<({bool finished, bool noted})> nextStart() async {
          final ports = portsFor();
          var finished = false;
          final failed = await FirstLaunchInitializer(ports)
              .finishPendingWipe(onFinished: (_) => finished = true);
          expect(failed, isNull);
          return (finished: finished, noted: await ports.wasWipeCompleted());
        }

        Future<void> kill(DataWipe wipe) async {
          await expectLater(wipe.wipe(), throwsA(isA<SimulatedCrash>()));
          await opened.last.close();
        }

        test('is told by the next start when the markers are gone', () async {
          await onboarded();
          expect(await DataWipe(portsFor()).wipe(), const WipeCompleted());
          expect(dirs.wipeNote.readAsStringSync(), 'completed');
          expect(dirs.database.listSync(), hasLength(1));

          // Until the user goes on.
          for (var i = 0; i < 2; i++) {
            expect(await nextStart(), (finished: false, noted: true));
          }
          await portsFor().forgetCompletedWipe();
          expect(await nextStart(), (finished: false, noted: false));
          expect(dirs.database.listSync(), isEmpty);
        });

        for (final last in wipeOps) {
          test('is told when the app closes after ${last.name}, or it never '
              'began', () async {
            await onboarded();
            await kill(DataWipe(_CrashingPorts(portsFor(), last)));

            final (:finished, :noted) = await nextStart();
            if (last == PortOp.closeDatabase) {
              expect(finished || noted, isFalse);
              expect(appIcon.icon, AppIcon.gold);
            } else {
              expect(finished, last != PortOp.clearWipeMarkers);
              expect(noted, isTrue, reason: 'it can still be closed');
              expect(appIcon.icon, AppIcon.main);
            }
          });
        }

        test('is told when the app closes before the note is there', () async {
          await onboarded();
          appIcon.onChanged = () => throw SimulatedCrash(PortOp.resetAppIcon);
          await kill(DataWipe(portsFor()));
          appIcon.onChanged = null;
          expect(dirs.wipeNote.existsSync(), isFalse);
          expect(await nextStart(), (finished: true, noted: false));
        });

        test('ends all the same when the note cannot be written or '
            'removed', () async {
          await onboarded();
          Directory('${dirs.wipeNote.path}/x').createSync(recursive: true);
          expect(await DataWipe(portsFor()).wipe(), const WipeCompleted());
          expect(dirs.wipeMarker.existsSync(), isFalse);
          expect(await nextStart(), (finished: false, noted: false));
        });

        test('is not told by a note that was cut short', () async {
          await onboarded();
          await DataWipe(portsFor()).wipe();
          for (final content in ['', 'comp', 'completed\n', 'pending']) {
            dirs.wipeNote.writeAsStringSync(content);
            expect(await nextStart(), (finished: false, noted: false));
          }
        });

        test('leaves no note without a change, and a new wipe takes the old '
            'one away', () async {
          await onboarded();
          appIcon.icon = AppIcon.main;
          dirs.wipeNote.writeAsStringSync('completed');
          expect(await DataWipe(portsFor()).wipe(), const WipeCompleted());
          expect(dirs.wipeNote.existsSync(), isFalse);

          await onboarded();
          appIcon.refuses = true;
          expect(
            await DataWipe(portsFor()).wipe(),
            const WipeCompleted(iconNotReset: true),
          );
          expect(dirs.wipeNote.existsSync(), isFalse);
        });
      });

      for (final (name, loss) in [
        ('of a readable database', null),
        ('of an unreadable database', JournalLoss.database),
      ]) {
        test('$name killed while it cancels the notifications is finished by '
            'the next start', () async {
          await onboarded();
          if (loss != null) {
            final file = dirs.databaseFile;
            file.writeAsBytesSync(file.readAsBytesSync().sublist(0, 40000));
          }
          notifications.onCall = (_) =>
              throw SimulatedCrash(PortOp.deletePrivateFiles);
          await expectLater(
            DataWipe(portsFor()).wipe(loss: loss),
            throwsA(isA<SimulatedCrash>()),
          );
          expect(notifications.texts, hasLength(2));

          notifications.onCall = null;
          expect(await launch(portsFor()), isA<InitializationReady>());
          expect(notifications.texts, isEmpty);
          expect(surfaces.stored, isNull);
          expect(await secrets(), isEmpty);
        });

        test('$name whose notifications cannot be cancelled is finished by the '
            'next start that can', () async {
          await onboarded();
          if (loss != null) {
            final file = dirs.databaseFile;
            file.writeAsBytesSync(file.readAsBytesSync().sublist(0, 40000));
          }
          notifications.failing.add('cancelAll');
          expect(
            await DataWipe(portsFor()).wipe(loss: loss),
            isA<WipeUnfinished>(),
          );
          expect(await launch(portsFor()), isA<InitializationFailed>());
          expect(dirs.wipeMarker.existsSync(), isTrue);
          expect(store.storedKey, isNull);

          notifications.failing.clear();
          expect(await launch(portsFor()), isA<InitializationReady>());
          expect(notifications.texts, isEmpty);
          expect(surfaces.stored, isNull);
        });
      }

      test('killed while it deletes the file of the widgets is finished by the '
          'next start', () async {
        await onboarded();
        surfaces.onCall = (call) => call == 'delete'
            ? throw SimulatedCrash(PortOp.deletePrivateFiles)
            : null;
        await expectLater(
          DataWipe(portsFor()).wipe(),
          throwsA(isA<SimulatedCrash>()),
        );
        expect(store.storedKey, isNull, reason: 'the key goes first');
        expect(surfaces.stored, isNotNull);

        surfaces.onCall = null;
        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(surfaces.stored, isNull);
        expect(await secrets(), isEmpty);
      });

      test('whose file of the widgets cannot be deleted is finished by the '
          'next start that can', () async {
        await onboarded();
        surfaces.failing['delete'] = SurfaceStoreFailure.deleteFailed;
        expect(await DataWipe(portsFor()).wipe(), isA<WipeUnfinished>());
        expect(await launch(portsFor()), isA<InitializationFailed>());
        expect(dirs.wipeMarker.existsSync(), isTrue);

        surfaces.failing.clear();
        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(surfaces.stored, isNull);
        expect(dirs.wipeMarker.existsSync(), isFalse);
      });

      /// How long a test in which nobody answers waits. Only such a test
      /// shortens a limit: a busy machine can take longer than any short one.
      const noAnswer = Duration(milliseconds: 200);

      group('and the record of the file of the widgets', () {
        const channel = MethodChannel(MethodChannelSurfaceStore.channelName);
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

        /// The file and its container, as the Swift side sees them.
        late bool file;
        late bool container;

        /// Whether the record cannot be written.
        late bool full;

        /// Called after a call took effect, before its answer.
        Future<void>? Function(String method)? after;

        /// The ports of a new process: it has its own store.
        PlatformInitializationPorts process({
          Duration timeout = const Duration(seconds: 10),
        }) => portsFor(
          lostPickTimeout: timeout,
          surfaceStore: MethodChannelSurfaceStore(
            record: SurfaceRecord(
              () async => full
                  ? _FileOnFullDisk(dirs.surfaceRecord)
                  : dirs.surfaceRecord,
            ),
            timeout: timeout,
          ),
        );

        setUp(() {
          file = false;
          full = false;
          container = true;
          after = null;
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (!container) throw PlatformException(code: 'noContainer');
            if (call.method == 'write') file = true;
            if (call.method == 'delete') file = false;
            await after?.call(call.method);
            return true;
          });
        });

        tearDown(() => messenger.setMockMethodCallHandler(channel, null));

        Future<void> withFile() async {
          await onboarded();
          await MethodChannelSurfaceStore(
            record: SurfaceRecord(() async => dirs.surfaceRecord),
          ).write(const NothingActive());
          expect(file && dirs.surfaceRecord.existsSync(), isTrue);
        }

        test('is in the directory excluded from backups, with the name the '
            'store gives it', () {
          expect(
            dirs.surfaceRecord.path,
            '${dirs.database.path}/${SurfaceRecord.fileName}',
          );
        });

        test('goes with the file', () async {
          await withFile();
          expect(await DataWipe(process()).wipe(), const WipeCompleted());
          expect(file || dirs.surfaceRecord.existsSync(), isFalse);
          expect(dirs.database.listSync().single.path, dirs.wipeNote.path);
        });

        test('keep a wipe that found no container once unfinished, and the '
            'next start deletes the file', () async {
          await withFile();
          container = false;
          final ports = process();
          expect(
            await DataWipe(ports).wipe(),
            const WipeUnfinished(WipeStep.files, WidgetFileOutOfReach()),
          );
          // The start that runs in the same process, and a retry.
          for (var i = 0; i < 2; i++) {
            expect(await launch(ports), isA<InitializationFailed>());
          }
          expect(dirs.wipeMarker.existsSync(), isTrue);
          expect(store.storedKey, isNull);
          expect(dirs.databaseFile.existsSync(), isFalse);

          container = true;
          WipeCompleted? finished;
          expect(
            await FirstLaunchInitializer(process())
                .finishPendingWipe(onFinished: (o) => finished = o),
            isNull,
          );
          expect(finished, const WipeCompleted());
          expect(file || dirs.surfaceRecord.existsSync(), isFalse);
          expect(dirs.wipeMarker.existsSync(), isFalse);
        });

        test('lock nobody out: a second process without a container ends the '
            'wipe and says what may be left, and the file goes when there is '
            'one again', () async {
          await withFile();
          container = false;
          await DataWipe(process()).wipe();

          final ports = process();
          WipeCompleted? finished;
          final machine = FirstLaunchInitializer(ports);
          expect(
            await machine.finishPendingWipe(onFinished: (o) => finished = o),
            isNull,
          );
          expect(finished, const WipeCompleted(left: WidgetRemains.file));
          expect(await launch(ports), isA<InitializationReady>());
          expect(file && dirs.surfaceRecord.existsSync(), isTrue);
          await ports.close();

          container = true;
          final later = process();
          expect(await launch(later), isA<InitializationReady>());
          expect(file || dirs.surfaceRecord.existsSync(), isFalse);
        });

        group('never let a new journal take over the old file, after a wipe '
            'that ended early on a full disk', () {
          /// The wipe, and the ports of its process.
          Future<PlatformInitializationPorts> endedEarly() async {
            await withFile();
            container = false;
            full = true;
            final ports = process();
            expect(
              await DataWipe(ports).wipe(),
              const WipeCompleted(left: WidgetRemains.file),
            );
            expect(file && dirs.surfaceRecord.existsSync(), isTrue);
            return ports;
          }

          test('and the container is back before Continue, in the same '
              'process', () async {
            final ports = await endedEarly();
            container = true;
            expect(await launch(ports), isA<InitializationReady>());
            expect(file || dirs.surfaceRecord.existsSync(), isFalse);
          });

          test('and the container is back before Continue, after a '
              'restart', () async {
            await (await endedEarly()).close();
            container = true;
            expect(await launch(process()), isA<InitializationReady>());
            expect(file || dirs.surfaceRecord.existsSync(), isFalse);
          });

          for (final restarted in [false, true]) {
            test(
              'and the container is back only once the onboarding is done, '
              '${restarted ? 'after a restart' : 'in the same process'}',
              () async {
                var ports = await endedEarly();
                // The wipe made room.
                full = false;
                if (restarted) {
                  await ports.close();
                  ports = process();
                }
                expect(await launch(ports), isA<InitializationReady>());
                expect(file, isTrue);
                await ports.close();

                container = true;
                expect(await launch(process()), isA<InitializationReady>());
                expect(file || dirs.surfaceRecord.existsSync(), isFalse);
              },
            );
          }
        });

        test('keep the file of the journal in use', () async {
          await withFile();
          expect(await launch(process()), isA<InitializationReady>());
          expect(file && dirs.surfaceRecord.existsSync(), isTrue);
        });

        for (final reachable in [true, false]) {
          test('end when the record can be neither read nor written, '
              '${reachable ? 'with' : 'without'} a container, and no start '
              'stops', () async {
            await onboarded();
            file = true;
            container = reachable;
            Directory('${dirs.surfaceRecord.path}/a')
                .createSync(recursive: true);
            expect(await launch(process()), isA<InitializationReady>());
            await opened.last.close();

            expect(
              await DataWipe(process()).wipe(),
              WipeCompleted(left: remains(!reachable)),
            );
            expect(dirs.wipeMarker.existsSync(), isFalse);
            expect(await process().oldWidgetRemains(), remains(!reachable));
            expect(await launch(process()), isA<InitializationReady>());
            expect(file, !reachable);
          });
        }

        test('say that a file may be left when nobody answers in '
            'time', () async {
          await withFile();
          after = (_) => Completer<void>().future;
          expect(
            await process(timeout: noAnswer).oldWidgetRemains(),
            WidgetRemains.file,
          );
        });

        test('do not hold a build that never had a container', () async {
          await onboarded();
          container = false;
          expect(await DataWipe(process()).wipe(), const WipeCompleted());
          expect(await launch(process()), isA<InitializationReady>());
        });

        test('survive a kill between the file and the record: the next start '
            'finds nothing and removes it', () async {
          await withFile();
          // The process dies before it hears that the file is gone.
          after = (method) =>
              method == 'delete' ? Completer<void>().future : null;
          expect(
            await DataWipe(process(timeout: noAnswer)).wipe(),
            isA<WipeUnfinished>(),
          );
          expect(file, isFalse);
          expect(dirs.surfaceRecord.existsSync(), isTrue);
          expect(dirs.wipeMarker.existsSync(), isTrue);

          after = null;
          final next = process();
          expect(await launch(next), isA<InitializationReady>());
          expect(dirs.surfaceRecord.existsSync(), isFalse);
        });

        for (final reachable in [true, false]) {
          for (final first in wipeOps) {
            test('survive a kill after ${first.name} '
                '${reachable ? 'with' : 'without'} a container', () async {
              for (final second in [null, ...PortOp.values]) {
                await withFile();
                container = reachable;
                try {
                  await DataWipe(_CrashingPorts(process(), first)).wipe();
                }
                // As above.
                // ignore: avoid_catching_errors
                on SimulatedCrash catch (crashed) {
                  expect(crashed.op, first);
                }
                await opened.last.close();
                final started =
                    dirs.wipeMarker.existsSync() || store.storedKey == null;
                if (second != null) {
                  try {
                    await launch(_CrashingPorts(process(), second));
                  }
                  // As above.
                  // ignore: avoid_catching_errors
                  on SimulatedCrash catch (crashed) {
                    expect(crashed.op, second);
                  }
                  await opened.last.close();
                }

                // Never "all gone" while the file is there, and never locked
                // out: two more processes always reach the end.
                final reason = 'then killed after ${second?.name}';
                InitializationResult? result;
                for (var i = 0; i < 2 && result is! InitializationReady; i++) {
                  final ports = process();
                  WipeCompleted? finished;
                  await FirstLaunchInitializer(ports)
                      .finishPendingWipe(onFinished: (o) => finished = o);
                  if (finished case final outcome?) {
                    expect(outcome.left, remains(file), reason: reason);
                  }
                  result = await launch(ports);
                  await ports.close();
                }
                expect(result, isA<InitializationReady>(), reason: reason);
                expect(dirs.wipeMarker.existsSync(), isFalse, reason: reason);
                expect(dirs.surfaceRecord.existsSync(), file, reason: reason);
                if (started && reachable) expect(file, isFalse, reason: reason);
                // Said again at the next start, if it was not seen.
                if (started) {
                  expect(
                    await process().oldWidgetRemains(),
                    remains(file),
                    reason: reason,
                  );
                }
                container = true;
                if (started) {
                  expect(await launch(process()), isA<InitializationReady>());
                  expect(file, isFalse, reason: '$reason, reachable again');
                  await opened.last.close();
                }
              }
            });
          }
        }
      });

      test('killed while it deletes the data of a lost pick is finished by '
          'the next start', () async {
        await onboarded();
        lostPick.onClear = () =>
            throw SimulatedCrash(PortOp.deletePrivateFiles);
        await expectLater(
          DataWipe(portsFor()).wipe(),
          throwsA(isA<SimulatedCrash>()),
        );
        expect(lostPick.stored && dirs.databaseFile.existsSync(), isTrue);

        lostPick.onClear = null;
        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(lostPick.stored, isFalse);
        expect(await secrets(), isEmpty);
      });

      group('and the file of the Android widgets', () {
        const channel = MethodChannel(MethodChannelSurfaceStore.channelName);
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

        /// Where `SurfaceStore.kt` has it: in Application Support.
        late File file;

        /// What the home screen shows until it is drawn again.
        String? drawn;

        /// The Kotlin side stops for good before this step of its delete.
        String? killedBefore;

        /// Completes when it has stopped there.
        late Completer<void> killed;

        /// Whether the system takes no new drawing.
        late bool refused;

        PlatformInitializationPorts process({
          Duration timeout = const Duration(seconds: 10),
        }) => portsFor(
          lostPickTimeout: timeout,
          surfaceStore: PrivateSurfaceStore(
            record: SurfaceRecord(() async => dirs.surfaceRecord),
          ),
        );

        setUp(() {
          file = File('${temp.path}/surfaces/content.json');
          drawn = killedBefore = null;
          killed = Completer();
          refused = false;
          messenger.setMockMethodCallHandler(channel, (call) async {
            Future<void> step(String name, void Function() act) {
              if (killedBefore == name) {
                if (!killed.isCompleted) killed.complete();
                return Completer<void>().future;
              }
              act();
              return Future.value();
            }

            expect(call.method, anyOf('write', 'delete'));
            if (call.method == 'write') {
              file
                ..createSync(recursive: true)
                ..writeAsBytesSync(call.arguments as Uint8List);
              drawn = file.readAsStringSync();
            } else {
              await step('clear', () {
                if (!refused) drawn = null;
              });
              await step('delete', () {
                if (file.parent.existsSync()) {
                  file.parent.deleteSync(recursive: true);
                }
              });
            }
            await step('answer', () {});
            if (refused) throw PlatformException(code: 'notDrawn');
            return true;
          });
        });

        tearDown(() => messenger.setMockMethodCallHandler(channel, null));

        Future<void> withFile() async {
          await onboarded();
          await PrivateSurfaceStore(
            record: SurfaceRecord(() async => dirs.surfaceRecord),
          ).write(
            ActiveWithNames(
              lastTakenAt: DateTime.utc(2026, 12, 5, 20),
              showUntil: DateTime.utc(2026, 12, 6, 2),
              substance: 'Caffeine',
              isEndKnown: true,
            ),
          );
          expect(drawn, contains('Caffeine'));
        }

        test(
          'leave no record behind, and nothing on the home screen',
          () async {
            await withFile();
            expect(dirs.surfaceRecord.existsSync(), isFalse);
            expect(await DataWipe(process()).wipe(), const WipeCompleted());
            expect(file.parent.existsSync(), isFalse);
            expect(drawn, isNull);
            expect(dirs.database.listSync().single.path, dirs.wipeNote.path);
          },
        );

        for (final step in ['clear', 'delete', 'answer']) {
          test('survive a kill before the $step of the Kotlin side: the next '
              'start draws again', () async {
            await withFile();
            killedBefore = step;
            expect(
              await DataWipe(process(timeout: noAnswer)).wipe(),
              const WipeUnfinished(WipeStep.files, WorkStillRunning('x')),
            );
            expect(dirs.wipeMarker.existsSync(), isTrue);
            expect(store.storedKey, isNull);
            // A slow Kotlin side can get there after the limit.
            await killed.future;
            // Nothing is on the home screen from before the file goes.
            expect(drawn, step == 'clear' ? isNotNull : isNull);

            killedBefore = null;
            expect(await launch(process()), isA<InitializationReady>());
            expect(file.existsSync(), isFalse);
            expect(drawn, isNull);
            expect(dirs.wipeMarker.existsSync(), isFalse);
          });
        }

        for (final op in wipeOps) {
          test('survive a kill after ${op.name}', () async {
            await withFile();
            await expectLater(
              DataWipe(_CrashingPorts(process(), op)).wipe(),
              throwsA(isA<SimulatedCrash>()),
            );
            await opened.last.close();
            final started =
                dirs.wipeMarker.existsSync() || store.storedKey == null;
            expect(await launch(process()), isA<InitializationReady>());
            expect(file.existsSync(), !started);
            expect(drawn, started ? isNull : isNotNull);
          });
        }

        test('say that a widget may still show them, at every start until it '
            'does not or the onboarding is done', () async {
          await withFile();
          refused = true;
          expect(
            await DataWipe(process()).wipe(),
            const WipeCompleted(left: WidgetRemains.drawing),
          );
          expect(file.existsSync(), isFalse);
          expect(dirs.wipeMarker.existsSync(), isFalse);

          // Killed before it was read.
          expect(await launch(process()), isA<InitializationReady>());
          expect(await process().oldWidgetRemains(), WidgetRemains.drawing);
          expect(drawn, contains('Caffeine'));
          refused = false;
          expect(await process().oldWidgetRemains(), WidgetRemains.none);
          expect(drawn, isNull);
          expect(dirs.surfaceRecord.existsSync(), isFalse);
        });

        test('tell nothing to a user who never wiped, whatever '
            'fails', () async {
          refused = true;
          expect(await launch(process()), isA<InitializationReady>());
          expect(await process().oldWidgetRemains(), WidgetRemains.none);
          killedBefore = 'clear';
          expect(
            await process(timeout: noAnswer).oldWidgetRemains(),
            WidgetRemains.none,
          );
        });

        test('do not hold a start, which has nothing to protect', () async {
          await onboarded();
          messenger.setMockMethodCallHandler(
            channel,
            (_) => Completer<Object?>().future,
          );
          expect(
            await launch(process(timeout: noAnswer)),
            isA<InitializationReady>(),
          );
        });
      });

      test('whose key delete was lost after its files were deleted deletes '
          'the key again', () async {
        final oldKey = await onboarded();
        try {
          await DataWipe(_CrashingPorts(portsFor(), PortOp.deletePrivateFiles))
              .wipe();
        }
        // The simulated crash is an Error on purpose; only the test catches
        // it, as the process death it stands for.
        // ignore: avoid_catching_errors
        on SimulatedCrash catch (crashed) {
          expect(crashed.op, PortOp.deletePrivateFiles);
        }
        await store.write(oldKey);

        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(store.storedKey, isNot(oldKey));
        expect(await secrets(), isEmpty);
      });

      test('whose key cannot be deleted leaves everything intact', () async {
        final oldKey = await onboarded();
        store.fault = FakeKeyStoreFault.failDelete;

        expect(
          await DataWipe(portsFor()).wipe(),
          const WipeCancelled(WipeStep.key, KeyStoreUnavailable('x')),
        );
        store.fault = FakeKeyStoreFault.none;
        expect(dirs.wipeMarker.existsSync(), isFalse);
        expect(File('${scratch.path}/export.zadrya').existsSync(), isTrue);
        expect(
          await launch(portsFor()),
          const InitializationReady(
            keyOrigin: KeyOrigin.existing,
            onboardingDone: true,
          ),
        );
        expect(store.storedKey, oldKey);
        expect(await secrets(), hasLength(1));
      });

      /// Runs [act] on ports that remember what the wipe marker held when it
      /// was unlinked, then puts it back, as a power loss that undoes the
      /// unlink would.
      Future<void> losingTheUnlink(
        Future<void> Function(PlatformInitializationPorts ports) act, {
        Future<void> Function()? thenLive,
      }) async {
        List<int>? onDisk;
        final ports = portsFor(
          deleteEntity: (entity) {
            if (entity.path == dirs.wipeMarker.path) {
              onDisk = dirs.wipeMarker.readAsBytesSync();
            }
            entity.deleteSync(recursive: true);
          },
        );
        await act(ports);
        await ports.close();
        await thenLive?.call();
        dirs.wipeMarker.writeAsBytesSync(onDisk!);
      }

      test('whose marker comes back after a new onboarding deletes nothing '
          'of the new journal', () async {
        await onboarded();
        late DatabaseKey newKey;
        await losingTheUnlink(
          (ports) async =>
              expect(await DataWipe(ports).wipe(), const WipeCompleted()),
          thenLive: () async {
            await launch(portsFor());
            final db = opened.last.database!;
            await db.write(
              () => db
                  .into(db.settings)
                  .insert(
                    SettingsCompanion.insert(key: 'test.secret', value: '2'),
                  ),
            );
            await opened.last.close();
            newKey = store.storedKey!;
          },
        );

        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(store.storedKey, newKey);
        expect(await secrets(), hasLength(1));
        expect(dirs.wipeMarker.existsSync(), isFalse);
      });

      test('that was cancelled and whose marker comes back deletes '
          'nothing', () async {
        final key = await onboarded();
        store.fault = FakeKeyStoreFault.failDelete;
        await losingTheUnlink(
          (ports) async =>
              expect(await DataWipe(ports).wipe(), isA<WipeCancelled>()),
        );
        store.fault = FakeKeyStoreFault.none;

        expect(await launch(portsFor()), isA<InitializationReady>());
        expect(store.storedKey, key);
        expect(await secrets(), hasLength(1));
        expect(dirs.wipeMarker.existsSync(), isFalse);
      });

      test('started again after it failed on a file, with a marker that '
          'cannot be written, leaves nothing behind', () async {
        await onboarded();
        final export = File('${scratch.path}/export.zadrya');
        final failing = portsFor(
          deleteEntity: (entity) => entity.path == dirs.databaseFile.path
              ? throw FileSystemException('busy', entity.path)
              : entity.deleteSync(recursive: true),
        );
        expect(
          await DataWipe(failing).wipe(),
          const WipeUnfinished(WipeStep.files, StorageFailed('x')),
        );
        expect(store.storedKey, isNull);
        export.writeAsStringSync('plain');
        // Readable and removable, but not writable.
        Process.runSync('chmod', ['444', dirs.wipeMarker.path]);

        expect(
          await DataWipe(portsFor()).wipe(),
          const WipeUnfinished(WipeStep.markers, StorageFailed('x')),
          reason: 'never cancelled: the key is gone',
        );
        expect(export.existsSync() || dirs.databaseFile.existsSync(), isFalse);

        Process.runSync('chmod', ['644', dirs.wipeMarker.path]);
        expect(await DataWipe(portsFor()).wipe(), const WipeCompleted());
        expect(dirs.wipeMarker.existsSync(), isFalse);
      }, skip: asRoot);

      test('never opens the database or creates a key while its marker '
          'exists', () async {
        await onboarded();
        final ports = portsFor();
        await ports.markWipePending();
        await store.delete();

        await expectLater(ports.createKey(), throwsStateError);
        await expectLater(ports.openDatabase(), throwsStateError);
        await expectLater(ports.markOnboardingPending(), throwsStateError);
        expect(store.storedKey, isNull);
      });

      test('whose database does not close in time deletes nothing, now or '
          'when asked again, until it has closed', () async {
        await launch(portsFor());
        await opened.single.close();
        final key = store.storedKey;
        final gate = Completer<void>();
        // The tear-down closes the ports, and would wait for a gate that a
        // failed expectation left shut.
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
        final ports = portsFor(
          openDatabase: stuckOnClose(gate.future),
          closeTimeout: const Duration(milliseconds: 50),
        );
        await launch(ports);

        for (var attempt = 0; attempt < 2; attempt++) {
          expect(
            await DataWipe(ports).wipe(),
            const WipeCancelled(WipeStep.closeDatabase, WorkStillRunning()),
          );
          await expectLater(ports.markWipePending(), throwsStateError);
          expect(store.storedKey, key);
          expect(dirs.databaseFile.existsSync(), isTrue);
          expect(dirs.wipeMarker.existsSync(), isFalse);
        }

        gate.complete();
        // Without a limit: the short one is only for the gate that is shut.
        await ports.close();
        expect(await DataWipe(ports).wipe(), const WipeCompleted());
        expect(dirs.databaseFile.existsSync(), isFalse);
      });

      test('closes a database whose transaction never ends', () async {
        // What work leaves behind when its stop timed out (ADR 0043).
        dirs.database.createSync(recursive: true);
        final db = await openAppDatabase(
          file: dirs.databaseFile,
          keys: DatabaseKeyManager(FakeKeyStore(key: DatabaseKey.generate())),
        );
        final inside = Completer<void>();
        unawaited(
          db
              .transaction(() async {
                await db.customSelect('SELECT 1').get();
                inside.complete();
                await Completer<void>().future;
              })
              .then((_) {}, onError: (_) {}),
        );
        await inside.future;

        await db.close().timeout(const Duration(seconds: 10));
      });

      test('refuses to delete files or write its marker with the database '
          'open', () async {
        await onboarded();
        final ports = portsFor();
        await ports.openDatabase();

        await expectLater(ports.markWipePending(), throwsStateError);
        await expectLater(ports.deletePrivateFiles(), throwsStateError);
        expect(dirs.databaseFile.existsSync(), isTrue);
      });
    });
  });
}

/// The damage a write can meet where no read does.
final class _DamageOnInsert extends QueryInterceptor {
  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => throw SqliteException(extendedResultCode: 11, message: 'x');
}
