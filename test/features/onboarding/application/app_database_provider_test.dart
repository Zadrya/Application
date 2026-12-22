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

import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../fake_initialization_ports.dart';

/// A launch that is already ready, so the provider can be read on its own.
final class _ReadyLaunch extends LaunchController {
  @override
  LaunchState build() => const LaunchReady();
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('zadrya_db_'));
  tearDown(() => root.deleteSync(recursive: true));

  ProviderContainer containerFor(InitializationPorts ports) {
    final container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        launchControllerProvider.overrideWith(_ReadyLaunch.new),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('gives the database the first launch opened', () async {
    final ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(FakeKeyStore()),
      backup: FakeBackupExclusion(),
      lostPick: FakeLostPickData(),
      directories: () async => AppDirectories(
        database: Directory('${root.path}/database')..createSync(),
        dataset: Directory('${root.path}/dataset')..createSync(),
      ),
      inBackground: false,
    );
    addTearDown(ports.close);
    await ports.createKey();
    await ports.openDatabase();

    final database = containerFor(ports).read(appDatabaseProvider);

    expect(database, same(ports.database));
    expect(
      (await database.customSelect('PRAGMA foreign_keys').getSingle())
          .read<int>('foreign_keys'),
      1,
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
