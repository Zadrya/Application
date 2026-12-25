// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderObserver;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';

import '../../core/platform/fake_app_icon_switcher.dart';
import '../../core/platform/fake_local_notifications.dart';
import '../../pump_app.dart';
import '../dataset/application/fake_dataset_settings.dart';
import '../onboarding/fake_initialization_ports.dart';

/// Pumps the app over [db], an in-memory database from `openTestDatabase`
/// that the test's `tearDown` closes, so the settings and the journal read
/// and write real tables. Call [unmountApp] at the end of the test.
///
/// The substance data section reads [datasetSettings], by default a fresh
/// install's bundled dataset; the app starts on [ports], by default over an
/// onboarded device; the system shows [appIcon], by default the main one, and
/// keeps [notifications]; [overrides] are added after these.
Future<void> pumpAppWithDatabase(
  WidgetTester tester, {
  required AppDatabase db,
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  SubstanceDataset? dataset,
  FakeDatasetState? datasetSettings,
  FakeInitializationPorts? ports,
  FakeAppIconSwitcher? appIcon,
  FakeLocalNotifications? notifications,
  bool settle = true,
  List<Override> overrides = const [],
  List<ProviderObserver> observers = const [],
}) async {
  await pumpApp(
    tester,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    dataset: dataset,
    ports: ports,
    appIcon: appIcon,
    notifications: notifications,
    settle: settle,
    observers: observers,
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      (datasetSettings ?? FakeDatasetState()).override,
      ...overrides,
    ],
  );
}

/// Removes the app, so Drift cancels its query streams, and lets the
/// zero-length timers of the cancellation run before the test ends.
Future<void> unmountApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
  // A plan of the reminders that still reads cannot end without the app, and
  // its limit is a timer too. This also hides any other timer of up to 30
  // seconds that a test leaves behind.
  await tester.pump(ReminderScheduler.limit);
}

/// Stores [json] under [key] as an import could, bypassing the repository.
Future<void> storeSetting(AppDatabase db, String key, String json) => db
    .into(db.settings)
    .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: json));

/// A widget test over the app that always unmounts it at the end, also when
/// the body fails, so that a failure never leaves the database's stream
/// queries open (the test's `tearDown` would then wait on them forever).
@isTest
void appTest(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      try {
        await body(tester);
      } finally {
        await unmountApp(tester);
      }
    });
