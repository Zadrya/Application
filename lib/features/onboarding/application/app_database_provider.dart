// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';

part 'app_database_provider.g.dart';

/// The encrypted database the first launch opened (ADR 0013). It exists
/// only once the launch is ready: before that, and on ports that hold no
/// database, reading it throws a [StateError], so nothing can read or write
/// the journal before the key, the database and the onboarding are done.
/// The ports own and close it. Tests override this provider with an
/// in-memory database (docs/adr/0026-journal-data-layer.md, "Providers").
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  if (ref.watch(launchControllerProvider) is! LaunchReady) {
    throw StateError('the database is not open before the launch is ready');
  }
  return _openDatabase(ref);
}

/// The same database while the user chooses between an import and starting
/// fresh, and only then: for the import that ends the onboarding, and nothing
/// else (docs/adr/0051-onboarding-import.md).
@Riverpod(keepAlive: true)
AppDatabase onboardingDatabase(Ref ref) {
  if (ref.watch(launchControllerProvider) is! LaunchChoice) {
    throw StateError('the launch is not waiting for an import');
  }
  return _openDatabase(ref);
}

AppDatabase _openDatabase(Ref ref) {
  final ports = ref.watch(initializationPortsProvider);
  final database = ports is PlatformInitializationPorts ? ports.database : null;
  if (database == null) throw StateError('the database is not open');
  return database;
}
