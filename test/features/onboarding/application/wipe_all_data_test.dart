// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/application/surface_writer.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../../journal/data/journal_test_support.dart';
import '../../journal/domain/fixture_ingestions.dart';
import '../../surfaces/data/fake_live_display.dart';
import '../../surfaces/data/fake_surface_store.dart';

/// Serves the files of the working tree under their asset keys.
final class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList(File(key).readAsBytesSync()));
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

/// The wipe of UC-14 from the tabs, over the real ports, database and files
/// (docs/adr/0043-wiping-all-data.md, Afterwards).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late AppDirectories dirs;
  late Directory cache;
  late FakeKeyStore store;
  late PlatformInitializationPorts ports;
  late ProviderContainer container;
  late FakeSurfaceStore surfaces;
  late FakeAppIconSwitcher appIcon;
  late FakeLiveDisplay liveDisplay;

  /// The ports of a new process on the same device, and its container.
  void newProcess() {
    ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(store),
      backup: _CreatingBackupExclusion(),
      lostPick: FakeLostPickData(),
      notifications: FakeLocalNotifications(),
      surfaces: surfaces,
      appIcon: appIcon,
      closesAfterIconChange: true,
      liveDisplay: liveDisplay,
      directories: () async => dirs,
      scratchDirectories: () async => [cache],
      datasetRepository: (db, dir) => createDatasetRepository(
        db,
        bundle: _DiskBundle(),
        directory: () async => dir,
      ),
      inBackground: false,
      closeTimeout: const Duration(seconds: 3),
    );
    container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        surfaceStoreProvider.overrideWithValue(surfaces),
        liveDisplayPortProvider.overrideWithValue(liveDisplay),
      ],
    );
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zadrya_wipe_app_');
    dirs = AppDirectories(
      database: Directory('${temp.path}/support/database'),
      dataset: Directory('${temp.path}/support/dataset'),
    );
    cache = Directory('${temp.path}/cache')..createSync();
    store = FakeKeyStore();
    surfaces = FakeSurfaceStore();
    appIcon = FakeAppIconSwitcher();
    liveDisplay = FakeLiveDisplay();
    newProcess();
  });

  tearDown(() async {
    container.dispose();
    await ports.close();
    temp.deleteSync(recursive: true);
  });

  LaunchController controller() =>
      container.read(launchControllerProvider.notifier);

  LaunchState state() => container.read(launchControllerProvider);

  Future<LaunchState> settled() async {
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return state();
  }

  /// Where a start ends. It works with real files, so it takes as long as the
  /// disk does: a number of turns would not be enough on a slow machine.
  Future<LaunchState> launched() async {
    final waited = Stopwatch()..start();
    while (switch (state()) {
      LaunchChecking() ||
      LaunchInitializing() => waited.elapsed < const Duration(seconds: 20),
      _ => false,
    }) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return await settled();
  }

  /// A first launch through the welcome and choice screens, then a setting
  /// stored and files left where the wipe must find them.
  Future<DatabaseKey> onboard() async {
    container.listen(launchControllerProvider, (_, _) {});
    expect(await launched(), isA<LaunchWelcome>());
    await controller().confirmWelcome();
    await controller().startFresh();
    expect(container.read(launchControllerProvider), isA<LaunchReady>());
    final db = container.read(appDatabaseProvider);
    await db.write(
      () => db
          .into(db.settings)
          .insert(SettingsCompanion.insert(key: 'test.secret', value: '1')),
    );
    File('${dirs.dataset.path}/abc/substances.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');
    File('${cache.path}/export.zadrya').writeAsStringSync('export');
    return store.storedKey!;
  }

  test('closes the database, wipes everything and returns to the welcome '
      'screen; the next onboarding gets a new key and an empty '
      'database', () async {
    final oldKey = await onboard();
    final oldDatabase = container.read(appDatabaseProvider);
    final setting = container.listen(groupingWindowSettingProvider, (_, _) {});
    await settled();
    final states = <LaunchState>[];
    container.listen(launchControllerProvider, (_, next) => states.add(next));

    expect(await controller().wipeAllData(), const WipeCompleted());

    expect(states.first, isA<LaunchInitializing>());
    expect(container.read(launchControllerProvider), isA<LaunchWelcome>());
    expect(
      () => container.read(appDatabaseProvider),
      throwsA(predicate((error) => '$error'.contains('is not open'))),
    );
    expect(setting.read().hasError, isTrue);
    expect(ports.database, isNull);
    await expectLater(
      oldDatabase.customSelect('SELECT 1').get(),
      throwsA(anything),
      reason: 'the old connection is closed',
    );
    expect(store.storedKey, isNull);
    expect(dirs.databaseFile.existsSync(), isFalse);
    expect(dirs.dataset.existsSync(), isFalse);
    expect(cache.listSync(), isEmpty);
    expect(dirs.wipeMarker.existsSync(), isFalse);

    await controller().confirmWelcome();
    await controller().startFresh();
    expect(container.read(launchControllerProvider), isA<LaunchReady>());
    expect(store.storedKey, isNot(oldKey));
    final db = container.read(appDatabaseProvider);
    expect(
      await (db.select(
        db.settings,
      )..where((s) => s.key.equals('test.secret'))).get(),
      isEmpty,
    );
  });

  test('tells a new process that everything was deleted, when Android closed '
      'the app after the wipe changed its icon, until the user goes '
      'on', () async {
    await onboard();
    appIcon.icon = AppIcon.gold;
    expect(await controller().wipeAllData(), const WipeCompleted());
    expect(appIcon.icon, AppIcon.main);
    expect(dirs.wipeMarker.existsSync(), isFalse);

    Future<WipeOutcome?> restart() async {
      container.dispose();
      await ports.close();
      newProcess();
      container.listen(launchControllerProvider, (_, _) {});
      await launched();
      final told = container.read(lastWipeProvider);
      return told;
    }

    for (var i = 0; i < 2; i++) {
      expect(await restart(), const WipeCompleted());
      expect(state(), isA<LaunchWelcome>());
    }
    await controller().confirmWelcome();
    expect(container.read(lastWipeProvider), isNull);
    // Closed before the choice: the user already went on.
    expect(await restart(), isNull);
    expect(state(), isA<LaunchWelcome>());

    await controller().confirmWelcome();
    await controller().startFresh();
    expect(await restart(), isNull);
    expect(state(), isA<LaunchReady>());
  });

  test('never tells of an old wipe next to a new journal, even with its note '
      'still there', () async {
    await onboard();
    dirs.wipeNote.writeAsStringSync('completed');
    container.dispose();
    await ports.close();
    newProcess();
    container.listen(launchControllerProvider, (_, _) {});
    expect(await launched(), isA<LaunchReady>());
    expect(container.read(lastWipeProvider), isNull);
  });

  test(
    'wipes while a provider that is kept alive, with nothing listening to it, '
    'holds a paused read of the journal',
    timeout: const Timeout(Duration(seconds: 30)),
    () async {
      await onboard();
      final kept = Provider<Object?>((ref) => ref.watch(allIngestionsProvider));
      container.read(kept);
      await settled();

      expect(await controller().wipeAllData(), const WipeCompleted());
      expect(dirs.databaseFile.existsSync(), isFalse);
    },
  );

  test(
    'waits for a write of the file of the widgets, then deletes it, and '
    'nothing writes it again',
    timeout: const Timeout(Duration(seconds: 30)),
    () async {
      await onboard();
      final gate = Completer<void>();
      surfaces.onCall = (call) => call == 'write' ? gate.future : null;
      container.listen(surfaceWriterProvider, (_, _) {});
      while (!surfaces.calls.contains('write')) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      final wipe = controller().wipeAllData();
      await settled();
      expect(surfaces.calls.last, 'write');
      expect(dirs.databaseFile.existsSync(), isTrue);
      gate.complete();
      expect(await wipe, const WipeCompleted());
      expect(surfaces.stored, isNull);
      expect(surfaces.calls.where((call) => call == 'write'), hasLength(1));

      // Longer than a burst and the first retry of a pass would take.
      await Future<void>.delayed(SurfaceWriter.burst * 2);
      expect(surfaces.stored, isNull);
      expect(surfaces.calls.where((call) => call == 'write'), hasLength(1));
      expect(dirs.databaseFile.existsSync(), isFalse);
    },
  );

  test(
    'waits for a call of the live display, then ends it, and nothing starts '
    'it again',
    timeout: const Timeout(Duration(seconds: 30)),
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await onboard();
      final db = container.read(appDatabaseProvider);
      final settings = container.read(settingsRepositoryProvider);
      await settings.write(SettingKey.liveDisplayWanted, true);
      await insertRawExperience(db, uuid('e1'));
      final now = DateTime.now().millisecondsSinceEpoch;
      await insertRawIngestion(
        db,
        id: uuid('i1'),
        experienceId: uuid('e1'),
        substanceRef: 'MDMA',
        startAt: now - 60000,
      );
      final gate = Completer<void>();
      liveDisplay.onCall = (call) => call == 'start' ? gate.future : null;
      container.listen(liveDisplayControllerProvider, (_, _) {});
      while (!liveDisplay.calls.contains('start')) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      final wipe = controller().wipeAllData();
      await settled();
      expect(liveDisplay.calls.last, 'start');
      expect(dirs.databaseFile.existsSync(), isTrue);
      gate.complete();
      expect(await wipe, const WipeCompleted());
      expect(liveDisplay.shown, isNull);

      await Future<void>.delayed(LiveDisplayController.burst * 2);
      expect(liveDisplay.shown, isNull);
      expect(liveDisplay.calls.where((call) => call == 'start'), hasLength(1));
      expect(dirs.databaseFile.existsSync(), isFalse);
    },
  );

  test('a key that cannot be deleted leaves everything intact and goes back '
      'to the tabs', () async {
    final oldKey = await onboard();
    store.fault = FakeKeyStoreFault.failDelete;

    expect(await controller().wipeAllData(), isA<WipeCancelled>());

    expect(container.read(launchControllerProvider), isA<LaunchReady>());
    expect(store.storedKey, oldKey);
    expect(dirs.wipeMarker.existsSync(), isFalse);
    expect(File('${cache.path}/export.zadrya').existsSync(), isTrue);
    final db = container.read(appDatabaseProvider);
    expect(
      await (db.select(
        db.settings,
      )..where((s) => s.key.equals('test.secret'))).get(),
      hasLength(1),
    );
  });
}
