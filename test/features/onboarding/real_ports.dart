// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../core/platform/fake_app_icon_switcher.dart';
import '../../core/platform/fake_local_notifications.dart';
import '../../core/platform/fake_lost_pick_data.dart';
import '../../core/security/fake_key_store.dart';
import '../surfaces/data/fake_surface_store.dart';

/// The app's ports over a real encrypted database and real files in a
/// directory of their own; only what needs a device is a fake.
final class RealPorts {
  /// Creates them. [closeTimeout] is shorter than the app's, so that a
  /// database that does not close fails a test early.
  new({
    bool inBackground = false,
    Duration closeTimeout = const Duration(seconds: 3),
    LiveDisplayPort liveDisplay = const NoLiveDisplay(),
  }) {
    ports = PlatformInitializationPorts(
      keys: DatabaseKeyManager(store),
      backup: _CreatingBackupExclusion(),
      lostPick: FakeLostPickData(),
      notifications: FakeLocalNotifications(),
      surfaces: FakeSurfaceStore(),
      appIcon: FakeAppIconSwitcher(),
      liveDisplay: liveDisplay,
      directories: () async => dirs,
      scratchDirectories: () async => [
        Directory('${_temp.path}/cache')..createSync(),
      ],
      datasetRepository: (db, dir) => createDatasetRepository(
        db,
        bundle: _DiskBundle(),
        directory: () async => dir,
      ),
      inBackground: inBackground,
      closeTimeout: closeTimeout,
    );
  }

  final Directory _temp = Directory.systemTemp.createTempSync('zadrya_real_');

  /// Where the key is.
  final store = FakeKeyStore();

  /// The directories the ports use.
  late final dirs = AppDirectories(
    database: Directory('${_temp.path}/support/database'),
    dataset: Directory('${_temp.path}/support/dataset'),
  );

  /// The ports.
  late final PlatformInitializationPorts ports;

  /// A first start up to an open database.
  Future<void> open() async {
    await ports.excludeFromBackup();
    await ports.createKey();
    await ports.openDatabase();
  }

  /// Closes the database, without waiting for ever, and deletes the files.
  Future<void> dispose() async {
    await ports.close().timeout(const Duration(seconds: 5), onTimeout: () {});
    _temp.deleteSync(recursive: true);
  }
}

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
