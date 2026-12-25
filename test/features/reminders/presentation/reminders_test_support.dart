// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_plan.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/presentation/log_test_support.dart' show MadridZone;
import '../../settings/settings_test_support.dart';

/// Opens the reminders screen over [db] and [system].
Future<void> openReminders(
  WidgetTester tester,
  AppDatabase db,
  FakeLocalNotifications system, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) async {
  await pumpAppWithDatabase(
    tester,
    db: db,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    notifications: system,
    overrides: [
      // The channel answers in real time, after a test stopped waiting for the
      // plan.
      deviceTimeZoneProvider.overrideWithValue(MadridZone()),
      // Another isolate never answers in the fake time of a test.
      planRunnerProvider.overrideWithValue(
        (input) async => planRequests(input),
      ),
    ],
  );
  GoRouter.of(tester.element(find.byType(NavigationBar)))
      .go('/settings/reminders');
  await settlePlan(tester);
}

/// Lets a write reach the screen and the plan that follows it end.
Future<void> settlePlan(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await _letReadsEnd(tester);
  // Twice: the write itself can end only during the first one.
  for (var n = 0; n < 2; n++) {
    await tester.pump(ReminderScheduler.burst);
    await _letReadsEnd(tester);
  }
  await tester.pumpAndSettle();
}

/// The end of a stream's `first` is a microtask of the real zone.
Future<void> _letReadsEnd(WidgetTester tester) async {
  for (var n = 0; n < 12; n++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 1));
  }
}

/// Stores a reminder as an import could, bypassing the repository.
Future<void> insertReminder(
  WidgetTester tester,
  AppDatabase db,
  int n,
  String kind, {
  bool enabled = false,
  String schedule = '{}',
  String params = '{}',
}) => tester.runAsync(
  () => db.customInsert(
    'INSERT INTO reminder (id, kind, enabled, schedule, params) '
    "VALUES ('019ad2a0-0000-7000-8000-0000000000d$n', '$kind', "
    "${enabled ? 1 : 0}, '$schedule', '$params')",
  ),
);

/// Every stored reminder, by id.
Future<List<ReminderRow>> storedReminders(
  WidgetTester tester,
  AppDatabase db,
) async => (await tester.runAsync(
  () async =>
      (await db.select(db.reminders).get())
        ..sort((a, b) => a.id.compareTo(b.id)),
))!;

/// The list of the screen shown.
Finder get shownList => find.byType(Scrollable).hitTestable().first;

/// Scrolls [finder] into view and taps it.
Future<void> tapShown(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.drag(shownList, const Offset(0, 9000));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(finder, 150, scrollable: shownList);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settlePlan(tester);
}
