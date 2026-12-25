// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/encrypted_sqlite.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';

import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/data/import_writer.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../../dataset/domain/release_builder.dart';
import '../../journal/data/journal_test_support.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../fake_import_file_picker.dart';
import '../merge_cases.dart';

/// A [FakeBackupExclusion] that also creates the directory, as both real
/// implementations do (ADR 0012).
final class _CreatingBackupExclusion extends FakeBackupExclusion {
  @override
  Future<void> ensureExcluded(Directory directory) async {
    await super.ensureExcluded(directory);
    directory.createSync(recursive: true);
  }
}

final class _Madrid implements DeviceTimeZone {
  const new();

  @override
  Future<DeviceZone> current() async => const DeviceZone('Europe/Madrid');
}

/// Root ignores file permissions, so the test that relies on them says why it
/// is skipped.
final Object asRoot =
    (Process.runSync('id', ['-u']).stdout as String).trim() == '0'
    ? 'root ignores file permissions'
    : false;

/// The import that ends the first launch (docs/adr/0051-onboarding-import.md),
/// over the real launch, ports, encrypted database file, reader and writer;
/// only the system's file picker and the key store are replaced.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // One database per run of the app, each over its own connection.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  // It asks for the update check, and for hidden names.
  final file = exportDocumentBytes(
    mergeDocument(const {
      'experiences': [
        {
          'id': 'e1',
          'ingestions': [
            {'id': 'i1'},
            {'id': 'i2', 'at': 60, 'planned': true},
          ],
          'ratings': [
            {'id': 'r1', 'option': 'plus'},
          ],
        },
      ],
      'colors': [
        ['LSD', 1],
      ],
      'settings': {
        'dataset.updates.enabled': true,
        'privacy.hideSubstanceNames': true,
      },
    }),
  );
  final wording = ImportWording(
    addition: (addition) => '[${addition.runtimeType}]',
    titleLabel: 'Title',
  );
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  final clock = FixedClock(DateTime.utc(2026, 12, 22, 9));
  late Directory temp;
  late Directory scratch;
  late AppDirectories dirs;
  late FakeKeyStore keys;
  late FakeImportFilePicker picker;
  late FakeLostPickData lostPick;

  // One run of the app.
  late _Statements statements;
  late WorkInFlight work;
  late PlatformInitializationPorts ports;
  late ProviderContainer container;
  final runs = <(ProviderContainer, PlatformInitializationPorts)>[];

  LaunchState launch() => container.read(launchControllerProvider);
  LaunchController controller() =>
      container.read(launchControllerProvider.notifier);
  ImportFlow flow() => container.read(importFlowProvider.notifier);
  ImportFlowState state() => container.read(importFlowProvider);
  ImportSummary? summary() => container.read(lastOnboardingImportProvider);
  AppDatabase db() => ports.database!;

  Future<void> until(bool Function() done) async {
    for (var tries = 0; tries < 10000; tries++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('the expected step never came');
  }

  AppDirectories directoriesIn(String name) => AppDirectories(
    database: Directory('${temp.path}/$name/database'),
    dataset: Directory('${temp.path}/$name/dataset'),
  );

  /// Starts the app and waits for its first screen. With [stepByStep] the
  /// import is written row by row, planned in this isolate.
  Future<void> start({bool stepByStep = false}) async {
    final watched = statements = _Statements();
    final own = dirs;
    work = WorkInFlight(timeout: const Duration(minutes: 1));
    ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(keys),
      backup: _CreatingBackupExclusion(),
      lostPick: lostPick,
      notifications: FakeLocalNotifications(),
      surfaces: FakeSurfaceStore(),
      appIcon: FakeAppIconSwitcher(),
      liveDisplay: const NoLiveDisplay(),
      directories: () async => own,
      scratchDirectories: () async => [scratch],
      datasetRepository: (db, directory) async => DatasetRepository(
        database: db,
        store: DatasetFileStore(directory),
        bundledBytes: () async => bundledBytes,
        schemas: schemas,
        pinnedKeys: const [],
        appVersion: const SemanticVersion(0, 1, 0),
        clock: clock.now,
      ),
      inBackground: false,
      openDatabaseFile:
          ({required file, required keys, inBackground = true}) async {
            final raw = openEncryptedSqlite(
              file.absolute.path,
              await keys.readKey(),
            );
            return AppDatabase(
              NativeDatabase.opened(raw).interceptWith(watched),
            );
          },
    );
    container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        workInFlightProvider.overrideWithValue(work),
        clockProvider.overrideWithValue(clock),
        deviceTimeZoneProvider.overrideWithValue(const _Madrid()),
        importFilePickerProvider.overrideWithValue(picker),
        lostPickDataProvider.overrideWithValue(lostPick),
        exportStagingProvider.overrideWithValue(
          ExportStaging(roots: () async => [scratch]),
        ),
        if (stepByStep)
          onboardingImportWriterFactoryProvider.overrideWith(
            (ref) =>
                () => ImportWriter(
                  ref.read(onboardingDatabaseProvider),
                  run: _here,
                  batchSize: 1,
                ),
          ),
      ],
    )..listen(launchControllerProvider, (_, _) {});
    runs.add((container, ports));
    await until(
      () => launch() is! LaunchChecking && launch() is! LaunchInitializing,
    );
  }

  Future<void> toChoice({bool stepByStep = false}) async {
    await start(stepByStep: stepByStep);
    expect(launch(), isA<LaunchWelcome>());
    await controller().confirmWelcome();
    expect(launch(), isA<LaunchChoice>());
  }

  Future<void> toPreview({bool stepByStep = false}) async {
    await toChoice(stepByStep: stepByStep);
    await flow().pick();
    expect(state(), isA<ImportFlowPreview>());
  }

  Future<void> confirm() =>
      flow().confirm(state() as ImportFlowPreview, wording);

  Future<List<String>> settings() async => [
    for (final row in await db().select(db().settings).get())
      '${row.key}=${row.value}',
  ];

  /// Nothing was imported, and the onboarding is not done.
  Future<void> expectNothingWritten() async {
    for (final table in ['experience', 'ingestion', 'substance_color']) {
      expect(await countRows(db(), table), 0, reason: table);
    }
    expect(await settings(), isEmpty);
    expect(dirs.onboardingMarker.existsSync(), isTrue);
    expect(picker.copies, isEmpty);
  }

  /// All of [file] is in the journal once, and the onboarding is done.
  Future<void> expectImported() async {
    expect(await countRows(db(), 'experience'), 1);
    expect(await countRows(db(), 'ingestion'), 2);
    expect(await countRows(db(), 'shulgin_rating'), 1);
    expect(await countRows(db(), 'substance_color'), 1);
    // Of the settings of the file only the hidden names, never the update
    // check.
    expect(
      await settings(),
      unorderedEquals([
        '$onboardingCompletedSetting=true',
        '$hideNamesSetting=true',
      ]),
    );
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zadrya_onboarding_import_');
    scratch = Directory('${temp.path}/cache')..createSync();
    dirs = directoriesIn('support');
    keys = FakeKeyStore();
    lostPick = FakeLostPickData();
    picker = FakeImportFilePicker(scratch)..file = file;
  });

  tearDown(() async {
    for (final (container, ports) in runs) {
      container.dispose();
      await ports.close();
    }
    runs.clear();
    temp.deleteSync(recursive: true);
  });

  test('writes the file and the end of the onboarding, opens the tabs, and '
      'keeps the summary', () async {
    await toPreview();
    final plan = (state() as ImportFlowPreview).plan;
    expect(plan.mode, ImportMode.merge);
    await expectNothingWritten();
    final marked = <bool>[];
    container.listen(launchControllerProvider, (_, next) {
      // The marker is gone and the summary is there before the tabs open.
      if (next is LaunchReady) {
        marked.add(dirs.onboardingMarker.existsSync());
        expect(summary(), isNotNull);
      }
    });

    await confirm();
    expect(marked, [false]);
    expect(launch(), isA<LaunchReady>());
    expect(state(), isA<ImportFlowIdle>());
    expect(summary()!.counts, plan.counts);
    expect(summary()!.fileHidesNames, isTrue);
    await expectImported();
    expect(container.read(appDatabaseProvider), same(ports.database));
    expect(() => container.read(onboardingDatabaseProvider), throwsA(anything));

    container.read(lastOnboardingImportProvider.notifier).dismiss();
    expect(summary(), isNull);
    await start();
    expect(launch(), isA<LaunchReady>());
  });

  test(
    'takes a PsychonautWiki Journal file, with the bundled dataset',
    () async {
      picker.file = File('test/fixtures/backup/pwj/custom-units.json')
          .readAsBytesSync();
      await toPreview();
      final issues = (state() as ImportFlowPreview).plan.fileIssues;
      expect(issues[PwjIssueKind.substanceNotInCatalog], 2);
      await confirm();
      expect(launch(), isA<LaunchReady>());
      expect(summary()!.fileIssues, issues);
    },
  );

  test('is not possible before the welcome screen is confirmed', () async {
    await start();
    expect(launch(), isA<LaunchWelcome>());
    await flow().pick();
    expect(state(), isA<ImportFlowFailed>());
    expect(launch(), isA<LaunchWelcome>());
    expect(dirs.databaseFile.existsSync(), isFalse);

    // An onboarding left halfway has a database, and asks again too.
    await controller().confirmWelcome();
    await start();
    expect(launch(), isA<LaunchWelcome>());
    expect(ports.database, isNotNull);
    await flow().pick();
    expect(state(), isA<ImportFlowFailed>());
    await expectNothingWritten();
    var called = false;
    expect(
      await controller().finishWithImport((_) async => called = true),
      isFalse,
    );
    expect(called, isFalse);
  });

  test(
    'finds the sweeps of the start done before the launch is ready',
    () async {
      lostPick.stored = true;
      final left = File('${scratch.path}/file_picker/lost/a')
        ..createSync(recursive: true);
      await toChoice();
      await container.read(lostPickSweepProvider.future);
      await container.read(exportStartupSweepProvider.future);
      expect(launch(), isA<LaunchChoice>());
      expect(lostPick.stored, isFalse);
      expect(left.existsSync(), isFalse);
      await flow().pick();
      expect(state(), isA<ImportFlowPreview>());
    },
  );

  test('waits at the choice until the file of a lost pick is copied', () async {
    final copying = lostPick.copying = Completer<void>();
    await toChoice();
    flow().lostPickWait = const Duration(milliseconds: 20);
    await flow().pick();
    expect(
      state(),
      isA<ImportFlowFailed>().having(
        (s) => s.problem,
        'problem',
        ImportFlowProblem.pickerBusy,
      ),
    );
    expect(picker.picks, 0);
    expect(launch(), isA<LaunchChoice>());

    copying.complete();
    await flow().pick();
    await confirm();
    expect(launch(), isA<LaunchReady>());
    await expectImported();
  });

  test('is never a replace', () async {
    await toPreview();
    final seen = state();
    await flow().choose(ImportMode.replace);
    expect(state(), same(seen));
  });

  test(
    'of a journal that cannot be read fails, and offers no replace',
    () async {
      await toChoice();
      await insertRawExperience(db(), '019b0000-0000-7000-8000-000000000001');
      await db().customStatement('PRAGMA ignore_check_constraints = ON');
      await db().customStatement("UPDATE experience SET id = 'x'");
      await flow().pick();
      expect(
        state(),
        isA<ImportFlowFailed>().having(
          (s) => s.problem,
          'problem',
          ImportFlowProblem.planning,
        ),
      );
      await flow().choose(ImportMode.replace);
      expect(state(), isA<ImportFlowFailed>());
      expect(launch(), isA<LaunchChoice>());
    },
  );

  for (final (what, fileSettings) in [
    ('does not hide them', {hideNamesSetting: false}),
    ('says nothing about them', <String, Object?>{}),
  ]) {
    test('of a file that $what leaves substance names visible', () async {
      picker.file = exportDocumentBytes(
        mergeDocument({
          'experiences': const [
            {'id': 'e1'},
          ],
          'settings': fileSettings,
        }),
      );
      await toPreview();
      await confirm();
      expect(launch(), isA<LaunchReady>());
      expect(await settings(), ['$onboardingCompletedSetting=true']);
      expect(summary()!.fileHidesNames, isFalse);
    });
  }

  test(
    'that finds a changed journal shows it again and ends nothing',
    () async {
      await toPreview();
      await insertRawExperience(db(), '019b0000-0000-7000-8000-000000000001');
      await confirm();
      expect((state() as ImportFlowPreview).journalChanged, isTrue);
      expect(launch(), isA<LaunchChoice>());
      expect(await settings(), isEmpty);
      expect(await countRows(db(), 'ingestion'), 0);

      await confirm();
      expect(launch(), isA<LaunchReady>());
      expect(await countRows(db(), 'experience'), 2);
      expect(
        await settings(),
        unorderedEquals([
          '$onboardingCompletedSetting=true',
          '$hideNamesSetting=true',
        ]),
      );
    },
  );

  for (final (what, table, key) in [
    ('a row', 'ingestion', null),
    ('the hidden names', 'setting', hideNamesSetting),
    // The last write: everything else is taken back.
    ('the onboarding setting', 'setting', onboardingCompletedSetting),
  ]) {
    test('that cannot write $what writes nothing, and can be tried again or '
        'left', () async {
      await toPreview();
      await db().customStatement(
        'CREATE TRIGGER refuse BEFORE INSERT ON $table '
        "${key == null ? '' : "WHEN NEW.key = '$key' "}"
        "BEGIN SELECT RAISE(ABORT, 'secret'); END",
      );
      await confirm();
      expect(
        state(),
        isA<ImportFlowFailed>().having(
          (s) => s.problem,
          'problem',
          ImportFlowProblem.writing,
        ),
      );
      expect(launch(), isA<LaunchChoice>());
      expect(summary(), isNull);
      await expectNothingWritten();

      await db().customStatement('DROP TRIGGER refuse');
      await flow().choose(ImportMode.merge);
      await confirm();
      expect(launch(), isA<LaunchReady>());
      await expectImported();
    });
  }

  test('whose marker cannot be removed stops the launch, and a retry or the '
      'next start opens the tabs without importing again', () async {
    void directory(String mode) =>
        Process.runSync('chmod', [mode, dirs.database.path]);
    addTearDown(() => directory('755'));
    await toPreview();
    statements.committed = () => directory('555');
    await confirm();
    expect(
      launch(),
      isA<LaunchFailed>()
          .having((s) => s.step, 'step', InitializationStep.onboarding)
          .having((s) => s.failure, 'failure', isA<StorageFailed>()),
    );
    expect(state(), isA<ImportFlowIdle>());
    expect(summary(), isNotNull, reason: 'the data is in');
    expect(dirs.onboardingMarker.existsSync(), isTrue);

    directory('755');
    final marker = dirs.onboardingMarker.readAsBytesSync();
    await controller().retry();
    expect(launch(), isA<LaunchReady>());
    expect(dirs.onboardingMarker.existsSync(), isFalse);
    expect(summary(), isNotNull);
    await expectImported();

    dirs.onboardingMarker.writeAsBytesSync(marker);
    await start();
    expect(launch(), isA<LaunchReady>());
    expect(dirs.onboardingMarker.existsSync(), isFalse);
    await expectImported();
  }, skip: asRoot);

  group('cancelled', () {
    test('at the preview, leaves the choice, and "Start fresh" imports '
        'nothing', () async {
      await toPreview();
      await flow().cancel();
      expect(state(), isA<ImportFlowIdle>());
      expect(launch(), isA<LaunchChoice>());
      await expectNothingWritten();

      await controller().startFresh();
      expect(launch(), isA<LaunchReady>());
      expect(await countRows(db(), 'experience'), 0);
      expect(summary(), isNull);
    });

    test('while it is written, takes everything back', () async {
      await toPreview();
      final hold = statements.hold(_Op.batch);
      final writing = confirm();
      await statements.reached;
      await controller().startFresh();
      expect(launch(), isA<LaunchChoice>(), reason: 'the import runs');
      final cancelling = flow().cancel();
      hold.complete();
      await cancelling;
      await writing;
      expect(state(), isA<ImportFlowIdle>());
      expect(launch(), isA<LaunchChoice>());
      expect(summary(), isNull);
      await expectNothingWritten();

      await flow().pick();
      await confirm();
      expect(launch(), isA<LaunchReady>());
      await expectImported();
    });

    test('too late, ends the onboarding', () async {
      await toPreview();
      final hold = statements.hold(_Op.commit);
      final writing = confirm();
      await statements.reached;
      final cancelling = flow().cancel();
      hold.complete();
      await cancelling;
      await writing;
      expect(launch(), isA<LaunchReady>());
      expect(state(), isA<ImportFlowIdle>());
      expect(summary(), isNotNull);
      await expectImported();
    });
  });

  group('is never taken for one from Settings', () {
    test('when the launch went on without it', () async {
      await toPreview();
      final seen = state() as ImportFlowPreview;
      // A screen that did not cancel.
      await controller().startFresh();
      expect(launch(), isA<LaunchReady>());
      await flow().confirm(seen, wording);
      expect(state(), isA<ImportFlowIdle>());
      expect(await countRows(db(), 'experience'), 0);
      expect(summary(), isNull);
    });

    test('when the launch went on while the picker was open', () async {
      await toChoice();
      final open = Completer<void>();
      picker.whileOpen = () => open.future;
      final picking = flow().pick();
      await until(() => picker.picks == 1);
      await controller().startFresh();
      expect(launch(), isA<LaunchReady>());
      open.complete();
      await picking;
      // Its database is no longer given to it.
      expect(state(), isA<ImportFlowFailed>());

      await flow().choose(ImportMode.merge);
      expect(state(), isA<ImportFlowIdle>());
      expect(await countRows(db(), 'experience'), 0);
      expect(summary(), isNull);
      expect(picker.copies, isEmpty);
    });

    test('and the next one from Settings is a normal one', () async {
      await toPreview();
      await flow().cancel();
      await controller().startFresh();

      await flow().pick();
      await flow().choose(ImportMode.replace);
      expect((state() as ImportFlowPreview).plan.mode, ImportMode.replace);
      await confirm();
      expect(state(), isA<ImportFlowDone>());
      expect(summary(), isNull);
      expect(await countRows(db(), 'experience'), 1);
      // The replace is the import that restores settings (ADR 0041).
      expect(await settings(), contains('privacy.hideSubstanceNames=true'));
    });

    test('and one from Settings that adds to the journal leaves the names '
        'as the device has them', () async {
      await toChoice();
      await controller().startFresh();
      await flow().pick();
      expect((state() as ImportFlowPreview).plan.fileHidesNames, isTrue);
      await confirm();
      expect(state(), isA<ImportFlowDone>());
      expect(await countRows(db(), 'experience'), 1);
      expect(await settings(), ['$onboardingCompletedSetting=true']);
    });

    test('nor one from Settings for it, after a wipe', () async {
      await toChoice();
      await controller().startFresh();
      await flow().pick();
      final old = state() as ImportFlowPreview;
      expect(await controller().wipeAllData(), const WipeCompleted());
      await controller().confirmWelcome();
      expect(launch(), isA<LaunchChoice>());
      await flow().confirm(old, wording);
      expect(state(), isA<ImportFlowIdle>());
      await expectNothingWritten();

      await flow().pick();
      await confirm();
      expect(launch(), isA<LaunchReady>());
      await expectImported();
    });
  });

  group('and a wipe', () {
    test('cannot be asked for at the choice, but the stop of the work rolls '
        'the write back', () async {
      await toPreview();
      final hold = statements.hold(_Op.batch);
      final writing = confirm();
      await statements.reached;
      await expectLater(controller().wipeAllData, throwsStateError);
      final stopping = work.stopAll();
      expect(state(), isA<ImportFlowIdle>());
      hold.complete();
      expect(await stopping, isTrue);
      await expectNothingWritten();
      await writing;
      expect(launch(), isA<LaunchChoice>());
      await flow().pick();
      expect(state(), isA<ImportFlowIdle>(), reason: 'the work is held');
    });

    test('drops the summary, and ends in an onboarding that can import '
        'again', () async {
      await toPreview();
      await confirm();
      expect(summary(), isNotNull);
      expect(await controller().wipeAllData(), const WipeCompleted());
      expect(summary(), isNull);
      expect(launch(), isA<LaunchWelcome>());
      expect(dirs.databaseFile.existsSync(), isFalse);
    });
  });

  test('killed after any statement, is all there or not at all, and the next '
      'start goes on from it', () async {
    final after = <String, int>{};
    for (var ops = 1; ; ops++) {
      for (final (container, ports) in runs) {
        container.dispose();
        await ports.close();
      }
      runs.clear();
      keys = FakeKeyStore();
      dirs = directoriesIn('support$ops');
      await toPreview(stepByStep: true);
      // What is on disk at that moment is all the next start finds, a journal
      // SQLite has to roll back too.
      final (running, onDisk) = (dirs, directoriesIn('killed$ops'));
      statements
        ..left = ops
        ..killed = () => _copy(running.support, onDisk.support);
      await confirm();
      if (!statements.isDead) {
        expect(launch(), isA<LaunchReady>());
        break;
      }
      dirs = onDisk;
      expect(dirs.onboardingMarker.existsSync(), isTrue, reason: 'after $ops');

      await start(stepByStep: true);
      final screen = launch();
      after.update('${screen.runtimeType}', (n) => n + 1, ifAbsent: () => 1);
      if (screen is LaunchWelcome) {
        await expectNothingWritten();
        await controller().confirmWelcome();
        await flow().pick();
        await confirm();
      }
      expect(launch(), isA<LaunchReady>(), reason: 'after $ops');
      expect(dirs.onboardingMarker.existsSync(), isFalse);
      await expectImported();
    }
    // Both sides of the commit were seen.
    expect(after.keys, unorderedEquals(['LaunchWelcome', 'LaunchReady']));
    expect(after['LaunchWelcome'], greaterThan(10));
    // It launches the app twice for each statement, which takes longer than the
    // default 30 seconds on a busy machine.
  }, timeout: const Timeout(Duration(minutes: 3)));
}

Future<R> _here<R>(FutureOr<R> Function() computation) async =>
    await computation();

void _copy(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final entity in from.listSync()) {
    final path =
        '${to.path}/${entity.uri.pathSegments.lastWhere((s) => s != '')}';
    switch (entity) {
      case File():
        entity.copySync(path);
      case Directory():
        _copy(entity, Directory(path));
    }
  }
}

enum _Op { batch, commit }

/// Holds one batch or commit of a database, or kills the app after a number of
/// statements: nothing reaches the file any more, not even a rollback.
final class _Statements extends QueryInterceptor {
  /// Called at the moment of the kill.
  void Function()? killed;

  /// Called once, after the commit of a whole transaction.
  void Function()? committed;
  _Op? _held;
  Completer<void> _hold = Completer();
  Completer<void> _reached = Completer();

  /// How many statements are left until the app is killed, if it is.
  int? left;
  bool isDead = false;

  /// The transactions within another one.
  final _savepoints = <TransactionExecutor>{};

  Future<void> get reached => _reached.future;

  Completer<void> hold(_Op op) {
    _held = op;
    _reached = Completer();
    return _hold = Completer();
  }

  Future<T> _run<T>(Future<T> Function() statement, [_Op? op]) async {
    if (isDead) throw StateError('the process is gone');
    if (op != null && op == _held) {
      _held = null;
      _reached.complete();
      await _hold.future;
    }
    final result = await statement();
    if (op == _Op.commit) {
      committed?.call();
      committed = null;
    }
    if (left case final before?) {
      left = before - 1;
      if (before == 1) {
        isDead = true;
        killed!();
        throw StateError('killed');
      }
    }
    return result;
  }

  @override
  Future<void> runBatched(QueryExecutor executor, BatchedStatements s) =>
      _run(() => super.runBatched(executor, s), _Op.batch);
  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    final transaction = super.beginTransaction(parent);
    if (parent is TransactionExecutor) _savepoints.add(transaction);
    return transaction;
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) => _run(
    () => super.commitTransaction(inner),
    _savepoints.contains(inner) ? null : _Op.commit,
  );
  @override
  Future<void> rollbackTransaction(TransactionExecutor inner) =>
      _run(() => super.rollbackTransaction(inner));
  @override
  Future<void> runCustom(QueryExecutor e, String sql, List<Object?> args) =>
      _run(() => super.runCustom(e, sql, args));
  @override
  Future<int> runInsert(QueryExecutor e, String sql, List<Object?> args) =>
      _run(() => super.runInsert(e, sql, args));
  @override
  Future<int> runUpdate(QueryExecutor e, String sql, List<Object?> args) =>
      _run(() => super.runUpdate(e, sql, args));
  @override
  Future<int> runDelete(QueryExecutor e, String sql, List<Object?> args) =>
      _run(() => super.runDelete(e, sql, args));
  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor e,
    String sql,
    List<Object?> args,
  ) => _run(() => super.runSelect(e, sql, args));
}
