// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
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
import '../detection_cases.dart';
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

/// The wipe of UC-14 at every step of an import, over the real ports,
/// database, reader, writer, isolates and files; only the system's file picker
/// is replaced (docs/adr/0043-wiping-all-data.md, "Work in flight ends before
/// step 1"; docs/adr/0050-import-flow.md, "A wipe").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final encrypted = containerNamed('the export parameters, an ASCII password');
  final plain = exportDocumentBytes(
    mergeDocument(const {
      'experiences': [
        {
          'id': 'e1',
          'ingestions': [
            {'id': 'i1'},
          ],
        },
      ],
    }),
  );
  final wording = ImportWording(
    addition: (addition) => '',
    titleLabel: 'Title',
  );
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  final clock = FixedClock(DateTime.utc(2026, 12, 22, 9));
  late Directory temp;
  late Directory scratch;
  late AppDirectories dirs;
  late FakeKeyStore keys;
  late PlatformInitializationPorts ports;
  late FakeImportFilePicker picker;
  late FakeLostPickData lostPick;
  late WorkInFlight work;
  late ProviderContainer container;

  LaunchState launch() => container.read(launchControllerProvider);
  LaunchController controller() =>
      container.read(launchControllerProvider.notifier);

  Future<void> until(bool Function() done) async {
    for (var tries = 0; tries < 10000; tries++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('the expected step never came');
  }

  /// Every file in every directory of the app.
  List<String> files() => [
    for (final entity in temp.listSync(recursive: true))
      if (entity is File) entity.path.substring(temp.path.length + 1),
  ];

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('zadrya_import_wipe_');
    scratch = Directory('${temp.path}/cache')..createSync();
    dirs = AppDirectories(
      database: Directory('${temp.path}/support/database'),
      dataset: Directory('${temp.path}/support/dataset'),
    );
    keys = FakeKeyStore();
    picker = FakeImportFilePicker(scratch);
    lostPick = FakeLostPickData();
    work = WorkInFlight(timeout: const Duration(minutes: 1));
    ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(keys),
      backup: _CreatingBackupExclusion(),
      lostPick: lostPick,
      notifications: FakeLocalNotifications(),
      surfaces: FakeSurfaceStore(),
      appIcon: FakeAppIconSwitcher(),
      liveDisplay: const NoLiveDisplay(),
      directories: () async => dirs,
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
    );
  });

  tearDown(() async {
    container.dispose();
    await ports.close();
    temp.deleteSync(recursive: true);
  });

  ImportFlow flow() => container.read(importFlowProvider.notifier);
  ImportFlowState state() => container.read(importFlowProvider);

  /// Goes through the onboarding to the tabs, with one experience stored.
  Future<void> openTabs() async {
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
      ],
    )..listen(launchControllerProvider, (_, _) {});
    await until(() => launch() is LaunchWelcome);
    await controller().confirmWelcome();
    await controller().startFresh();
    expect(launch(), isA<LaunchReady>());
    await insertRawExperience(
      container.read(appDatabaseProvider),
      '019b0000-0000-7000-8000-000000000001',
    );
    container.listen(importFlowProvider, (_, _) {});
  }

  /// Nothing of step 1 or later has happened.
  void expectWipeWaits() {
    expect(ports.database, isNotNull, reason: 'the database is still open');
    expect(dirs.wipeMarker.existsSync(), isFalse);
    expect(keys.storedKey, isNotNull);
  }

  /// The wipe is complete, the import is gone, and no file follows.
  Future<void> expectNothingLeft() async {
    expect(launch(), isA<LaunchWelcome>());
    expect(state(), isA<ImportFlowIdle>());
    expect(files(), isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(files(), isEmpty);
    expect(state(), isA<ImportFlowIdle>());
  }

  test('a picker that is open is not waited for, and a copy it makes later '
      'goes', () async {
    await openTabs();
    final open = Completer<void>();
    picker
      ..file = plain
      ..whileOpen = () => open.future;
    final picking = flow().pick();
    await until(() => picker.picks == 1);
    expect(await controller().wipeAllData(), const WipeCompleted());
    await expectNothingLeft();

    open.complete();
    await picking;
    await expectNothingLeft();
  });

  test('an import that waits for the copy of a lost pick is dropped, and the '
      'wipe waits for that copy itself', () async {
    await openTabs();
    lostPick.stored = true;
    final copying = lostPick.copying = Completer<void>();
    picker.file = plain;
    final picking = flow().pick();
    await pumpEventQueue();
    expect(state(), isA<ImportFlowPicking>());

    final wipe = controller().wipeAllData();
    expect(state(), isA<ImportFlowIdle>());
    await until(() => keys.storedKey == null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(dirs.wipeMarker.existsSync(), isTrue, reason: 'not over yet');
    expect(lostPick.stored, isTrue);

    copying.complete();
    expect(await wipe, const WipeCompleted());
    await picking;
    expect(picker.picks, 0);
    expect(lostPick.stored, isFalse);
    await expectNothingLeft();
  });

  test('a copy the system is writing ends first, then goes, and no import may '
      'start until the wipe is over', () async {
    await openTabs();
    final hold = Completer<void>();
    picker
      ..file = plain
      ..whileCopying = () => hold.future;
    final picking = flow().pick();
    await until(() => picker.copies.isNotEmpty);

    final wipe = controller().wipeAllData();
    expect(state(), isA<ImportFlowIdle>());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expectWipeWaits();
    await flow().pick();
    expect(picker.picks, 1);

    hold.complete();
    await picking;
    expect(await wipe, const WipeCompleted());
    await expectNothingLeft();
  });

  test('a copy that takes longer than the limit does not keep the data, and '
      'the wipe ends with the retry', () async {
    work = WorkInFlight(timeout: const Duration(milliseconds: 50));
    await openTabs();
    final hold = Completer<void>();
    picker
      ..file = plain
      ..whileCopying = () => hold.future;
    final picking = flow().pick();
    await until(() => picker.copies.isNotEmpty);

    expect(await controller().wipeAllData(), isA<WipeUnfinished>());
    expect(keys.storedKey, isNull);
    expect(launch(), isA<LaunchFailed>());

    hold.complete();
    await picking;
    await controller().retry();
    await expectNothingLeft();
  });

  test('a file being read is dropped, and its copy goes', () async {
    await openTabs();
    final hold = Completer<void>();
    picker
      ..file = plain
      ..whileReading = () => hold.future;
    final picking = flow().pick();
    await until(() => state() is ImportFlowReading);
    expect(picker.copies, isNotEmpty);
    expect(await controller().wipeAllData(), const WipeCompleted());
    await expectNothingLeft();
    hold.complete();
    await picking;
    await expectNothingLeft();
  });

  test('a file waiting for its password is dropped', () async {
    await openTabs();
    picker.file = encrypted;
    await flow().pick();
    expect(state(), isA<ImportFlowPassword>());
    expect(await controller().wipeAllData(), const WipeCompleted());
    await expectNothingLeft();
    await flow().submitPassword('correct horse battery');
    await expectNothingLeft();
  });

  test('a password being tried opens nothing', () async {
    await openTabs();
    picker.file = encrypted;
    await flow().pick();
    final trying = flow().submitPassword('correct horse battery');
    expect(state(), isA<ImportFlowDecrypting>());
    expect(await controller().wipeAllData(), const WipeCompleted());
    await trying;
    await expectNothingLeft();
  });

  test('a preview being made is dropped', () async {
    await openTabs();
    picker.file = plain;
    final picking = flow().pick();
    await until(() => state() is ImportFlowPlanning);
    expect(await controller().wipeAllData(), const WipeCompleted());
    await picking;
    await expectNothingLeft();
  });

  test('a preview is dropped', () async {
    await openTabs();
    picker.file = plain;
    await flow().pick();
    final seen = state() as ImportFlowPreview;
    expect(await controller().wipeAllData(), const WipeCompleted());
    await flow().confirm(seen, wording);
    await expectNothingLeft();
  });

  test('a write ends first, and nothing of it is left', () async {
    await openTabs();
    picker.file = plain;
    await flow().pick();
    // An open transaction keeps the write waiting.
    final hold = Completer<void>();
    final other = container
        .read(appDatabaseProvider)
        .transaction(() => hold.future);
    final writing = flow().confirm(state() as ImportFlowPreview, wording);
    expect(state(), isA<ImportFlowWriting>());
    final wipe = controller().wipeAllData();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expectWipeWaits();

    hold.complete();
    await other;
    await writing;
    expect(await wipe, const WipeCompleted());
    await expectNothingLeft();
  });

  test('a finished import leaves nothing either', () async {
    await openTabs();
    picker.file = plain;
    await flow().pick();
    await flow().confirm(state() as ImportFlowPreview, wording);
    expect(state(), isA<ImportFlowDone>());
    expect(await controller().wipeAllData(), const WipeCompleted());
    await expectNothingLeft();
  });

  test('a wipe that is cancelled lets an import start again', () async {
    await openTabs();
    picker.file = plain;
    await flow().pick();
    keys.fault = FakeKeyStoreFault.failDelete;
    expect(await controller().wipeAllData(), isA<WipeCancelled>());
    expect(launch(), isA<LaunchReady>());
    expect(state(), isA<ImportFlowIdle>());
    await flow().pick();
    expect(state(), isA<ImportFlowPreview>());
  });
}
