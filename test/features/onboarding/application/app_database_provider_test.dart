// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../fake_initialization_ports.dart';

/// A launch that is already ready, so the provider can be read on its own.
final class _ReadyLaunch extends LaunchController {
  @override
  LaunchState build() => const LaunchReady();
}

/// A launch that waits at the choice between an import and starting fresh.
final class _ChoosingLaunch extends LaunchController {
  @override
  LaunchState build() => const LaunchChoice();
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('zadrya_db_'));
  tearDown(() => root.deleteSync(recursive: true));

  ProviderContainer containerFor(
    InitializationPorts ports, {
    LaunchController Function() launch = _ReadyLaunch.new,
  }) {
    final container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        launchControllerProvider.overrideWith(launch),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<PlatformInitializationPorts> openPorts() async {
    final ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(FakeKeyStore()),
      backup: FakeBackupExclusion(),
      lostPick: FakeLostPickData(),
      notifications: FakeLocalNotifications(),
      surfaces: FakeSurfaceStore(),
      appIcon: FakeAppIconSwitcher(),
      liveDisplay: const NoLiveDisplay(),
      directories: () async => AppDirectories(
        database: Directory('${root.path}/database')..createSync(),
        dataset: Directory('${root.path}/dataset')..createSync(),
      ),
      inBackground: false,
    );
    addTearDown(ports.close);
    await ports.createKey();
    await ports.openDatabase();
    return ports;
  }

  test('gives the database the first launch opened', () async {
    final ports = await openPorts();

    final database = containerFor(ports).read(appDatabaseProvider);

    expect(database, same(ports.database));
    expect(
      (await database.customSelect('PRAGMA foreign_keys').getSingle())
          .read<int>('foreign_keys'),
      1,
    );
  });

  test('only the import that ends the onboarding gets it at the choice, and '
      'nothing else uses that provider later', () async {
    final ports = await openPorts();
    final choosing = containerFor(ports, launch: _ChoosingLaunch.new);
    expect(choosing.read(onboardingDatabaseProvider), same(ports.database));
    expect(() => choosing.read(appDatabaseProvider), throwsA(anything));
    expect(
      () => containerFor(ports).read(onboardingDatabaseProvider),
      throwsA(anything),
    );
  });

  test('throws when the ports hold no database', () {
    final container = containerFor(
      FakeInitializationPorts(FakeDevice.onboarded()),
    );
    expect(
      () => container.read(appDatabaseProvider),
      throwsA(predicate((error) => '$error'.contains('is not open'))),
    );
  });
}
