// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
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
import '../../settings/settings_test_support.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../data/controlled_store.dart';
import '../data/fake_github.dart';
import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';

/// A [FakeBackupExclusion] that also creates the directory, as both real
/// implementations do (ADR 0012).
final class _CreatingBackupExclusion extends FakeBackupExclusion {
  @override
  Future<void> ensureExcluded(Directory directory) async {
    await super.ensureExcluded(directory);
    directory.createSync(recursive: true);
  }
}

/// The wipe of UC-14 while the dataset is being updated, over the real ports,
/// database and files (docs/adr/0043-wiping-all-data.md, "Work in flight ends
/// before step 1"; docs/adr/0046-dataset-update-flow.md).
void main() {
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  final clock = FixedClock(DateTime.utc(2026, 12, 12, 9));
  const latest = '$releases/latest';
  late TestSigner signer;
  late Directory temp;
  late AppDirectories dirs;
  late FakeKeyStore keys;
  late PlatformInitializationPorts ports;
  late ControlledStore store;
  late FakeGitHub github;
  late WorkInFlight work;
  late ProviderContainer container;

  setUpAll(() async => signer = await TestSigner.generate('current'));

  /// Lets real I/O go on until [done] holds.
  Future<void> until(bool Function() done) async {
    for (var tries = 0; tries < 10000; tries++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('the expected step never came');
  }

  /// Real time in which anything still running would show.
  Future<void> aWhile() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  LaunchState launch() => container.read(launchControllerProvider);
  LaunchController controller() =>
      container.read(launchControllerProvider.notifier);
  DatasetUpdate update() => container.read(datasetUpdateProvider.notifier);

  /// Everything in Application Support, by its path below it.
  List<String> files() {
    final support = Directory('${temp.path}/support');
    return [
      for (final entity in support.listSync(recursive: true))
        if (entity is File) entity.path.substring(support.path.length + 1),
    ];
  }

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('zadrya_dataset_wipe_');
    dirs = AppDirectories(
      database: Directory('${temp.path}/support/database'),
      dataset: Directory('${temp.path}/support/dataset'),
    );
    keys = FakeKeyStore();
    store = ControlledStore(dirs.dataset);
    github = FakeGitHub();
    work = WorkInFlight(timeout: const Duration(minutes: 1));
    ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(keys),
      backup: _CreatingBackupExclusion(),
      lostPick: FakeLostPickData(),
      notifications: FakeLocalNotifications(),
      surfaces: FakeSurfaceStore(),
      appIcon: FakeAppIconSwitcher(),
      liveDisplay: const NoLiveDisplay(),
      directories: () async => dirs,
      scratchDirectories: () async => [],
      datasetRepository: (db, _) async => DatasetRepository(
        database: db,
        store: store,
        bundledBytes: () async => bundledBytes,
        schemas: schemas,
        pinnedKeys: [signer.pinned],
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

  /// Goes through the onboarding to the tabs, turns the automatic checks on
  /// and serves a newer release.
  Future<void> openTabs() async {
    container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        workInFlightProvider.overrideWithValue(work),
        clockProvider.overrideWithValue(clock),
        datasetDownloadClientFactoryProvider.overrideWithValue(
          () => DatasetDownloadClient(github.client),
        ),
      ],
    )..listen(launchControllerProvider, (_, _) {});
    await until(() => launch() is LaunchWelcome);
    await controller().confirmWelcome();
    await controller().startFresh();
    expect(launch(), isA<LaunchReady>());
    await storeSetting(
      container.read(appDatabaseProvider),
      'dataset.updates.enabled',
      'true',
    );
    serveLatest(
      github,
      'dataset-v1.0.1',
      await signedRelease(
        signer,
        encode(minimalDataset(datasetVersion: '1.0.1')),
      ),
    );
  }

  /// Holds the answer to the first request of a check.
  Completer<void> holdFirstAnswer() {
    final answer = github.routes[latest]!;
    final hold = Completer<void>();
    github.routes[latest] = () async {
      await hold.future;
      return await answer();
    };
    return hold;
  }

  /// The wipe is complete, and nothing of the dataset work comes after it.
  Future<void> expectNothingLeft({required int requests}) async {
    expect(launch(), isA<LaunchWelcome>());
    expect(files(), isEmpty);
    await aWhile();
    expect(files(), isEmpty);
    expect(github.requests, hasLength(requests));
    expect(container.read(datasetUpdateProvider), const DatasetUpdateState());
  }

  for (final (name, start) in [
    ('a running "Check now"', () => update().checkNow()),
    ('a running start-up check', () => update().startupCheck()),
  ]) {
    test('$name is cancelled, then the wipe completes', () async {
      await openTabs();
      final hold = holdFirstAnswer();
      final check = start();
      await until(() => github.requests.isNotEmpty);

      final wipe = controller().wipeAllData();
      expect(await check, isNull);
      expect(await wipe, const WipeCompleted());

      // The answer comes when the data is gone.
      hold.complete();
      await expectNothingLeft(requests: 1);
    });
  }

  test(
    'a start-up check that still reads its settings sends nothing',
    () async {
      await openTabs();
      final check = update().startupCheck();
      final wipe = controller().wipeAllData();

      expect(await check, isNull);
      expect(await wipe, const WipeCompleted());
      await expectNothingLeft(requests: 0);
    },
  );

  test('an install ends before the database closes, and nothing else may '
      'start until the wipe is over', () async {
    await openTabs();
    store.holdWrite = Completer();
    final check = update().checkNow();
    await until(() => store.writes == 1);
    final requests = github.requests.length;

    WipeOutcome? outcome;
    final wipe = controller().wipeAllData().then((value) => outcome = value);
    await aWhile();
    // The files of the release are written, its row is not: the wipe waits.
    expect(outcome, isNull);
    expect(launch(), isA<LaunchInitializing>());
    expect(ports.database, isNotNull, reason: 'the database is still open');
    expect(dirs.wipeMarker.existsSync(), isFalse);
    expect(keys.storedKey, isNotNull);

    expect(await update().checkNow(), isNull);
    await expectLater(
      update().replaceDataset(() async => fail('a restore ran')),
      throwsStateError,
    );
    expect(update().refuseWhileHeld, throwsStateError);

    store.holdWrite!.complete();
    await wipe;
    expect(outcome, const WipeCompleted());
    expect(await check, isNull, reason: 'nothing to offer');
    await expectNothingLeft(requests: requests);
  });

  test('a "Use now" ends before the database closes', () async {
    await openTabs();
    await update().checkNow();
    final requests = github.requests.length;
    store.holdRead = Completer();
    final use = container.read(datasetSettingsProvider.notifier).useInstalled();
    await until(() => store.reads > 0);

    final wipe = controller().wipeAllData();
    await aWhile();
    expect(ports.database, isNotNull);
    store.holdRead!.complete();

    expect(await use, isTrue);
    expect(await wipe, const WipeCompleted());
    await expectNothingLeft(requests: requests);
  });

  test('an install that does not end in time does not keep the data, and the '
      'file it writes later goes with the retry', () async {
    work = WorkInFlight(timeout: const Duration(milliseconds: 50));
    await openTabs();
    final hold = store.holdBeforeWrite = Completer();
    final check = update().checkNow();
    await until(
      () =>
          container.read(datasetUpdateProvider).phase == UpdatePhase.verifying,
    );
    await until(() => store.writesAsked == 1);

    expect(
      await controller().wipeAllData(),
      const WipeUnfinished(WipeStep.files, WorkStillRunning()),
    );
    expect(launch(), isA<LaunchFailed>());
    expect(keys.storedKey, isNull);
    expect(dirs.databaseFile.existsSync(), isFalse);
    expect(files(), ['database/${AppDirectories.wipeMarkerName}']);

    // Trying again while it still goes on does not call it finished.
    await controller().retry();
    expect(launch(), isA<LaunchFailed>());

    hold.complete();
    await check;
    expect(files(), hasLength(greaterThan(1)), reason: 'written too late');

    await controller().retry();
    await expectNothingLeft(requests: github.requests.length);
  });

  test('a "Use now" that does not end in time keeps the wipe unfinished until '
      'it has', () async {
    work = WorkInFlight(timeout: const Duration(milliseconds: 50));
    await openTabs();
    await update().checkNow();
    store.holdRead = Completer();
    final use = container.read(datasetSettingsProvider.notifier).useInstalled();
    await until(() => store.reads > 0);

    expect(await controller().wipeAllData(), isA<WipeUnfinished>());
    // The repository can no longer be read, but it is still waited for.
    await controller().retry();
    expect(launch(), isA<LaunchFailed>());
    expect(dirs.wipeMarker.existsSync(), isTrue);

    store.holdRead!.complete();
    // Its files and its row are gone.
    await expectLater(use, throwsA(anything));
    await controller().retry();
    await expectNothingLeft(requests: github.requests.length);
  });

  test('a wipe that is cancelled lets the dataset be updated again', () async {
    await openTabs();
    keys.fault = FakeKeyStoreFault.failDelete;
    expect(await controller().wipeAllData(), isA<WipeCancelled>());
    expect(launch(), isA<LaunchReady>());

    expect((await update().checkNow())!.outcome, UpdateCheckOutcome.installed);
    expect(
      await container.read(datasetSettingsProvider.notifier).useInstalled(),
      isTrue,
    );
  });
}
