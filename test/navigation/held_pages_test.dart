// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/reminders/presentation/frequency_form_screen.dart';
import 'package:zadrya/features/reminders/presentation/supplement_form_screen.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';
import 'package:zadrya/features/substances/presentation/interaction_checker_screen.dart';

import '../core/platform/fake_local_notifications.dart';
import '../features/backup/fake_export.dart';
import '../features/backup/fake_import_flow.dart';
import '../features/journal/data/journal_test_support.dart';
import '../features/reminders/presentation/reminders_test_support.dart';
import '../features/settings/settings_test_support.dart';

/// The pages that a tap on their own tab leaves open (`HoldsTab`,
/// docs/adr/0008-navigation-and-generated-code.md): one test each, so that a
/// page that loses the mixin is noticed.
void main() {
  late AppDatabase db;

  setUpAll(initializeTimeZoneDatabase);
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NavigationDestination, label));
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    GoRouter.of(tester.element(find.byType(NavigationBar))).go(location);
    await tester.pumpAndSettle();
  }

  for (final (path, tab, page) in [
    ('/journal/log', 'Journal', LogIngestionScreen),
    ('/settings/custom-units/new', 'Settings', NewCustomUnitScreen),
    ('/settings/export', 'Settings', ExportScreen),
  ]) {
    testWidgets('$page', (tester) async {
      await pumpAppWithDatabase(tester, db: db);
      await go(tester, path);
      expect(find.byType(page), findsOneWidget);
      await tapTab(tester, tab);
      expect(find.byType(page), findsOneWidget);
      await unmountApp(tester);
    });
  }

  testWidgets('$ImportScreen', (tester) async {
    await openImport(
      tester,
      db: db,
      flow: FakeImportFlow(),
      secure: FakeSecureScreen(),
    );
    expect(find.byType(ImportScreen), findsOneWidget);
    await tapTab(tester, 'Settings');
    expect(find.byType(ImportScreen), findsOneWidget);
    await unmountApp(tester);
  });

  for (final (button, page) in [
    ('Add a supplement', SupplementFormScreen),
    ('Add a frequency rule', FrequencyFormScreen),
  ]) {
    testWidgets('$page', (tester) async {
      await openReminders(tester, db, FakeLocalNotifications());
      await tapShown(tester, find.text(button));
      expect(find.byType(page), findsOneWidget);
      await tapTab(tester, 'Settings');
      expect(find.byType(page), findsOneWidget);
      await unmountApp(tester);
    });
  }

  testWidgets('$InteractionCheckerScreen, once something was entered', (
    tester,
  ) async {
    Future<void> open() async {
      await tapTab(tester, 'Journal');
      await tapTab(tester, 'Substances');
      final checker = find.byType(InteractionCheckerScreen);
      expect(checker, findsNothing);
      unawaited(
        GoRouter.of(tester.element(find.byType(NavigationBar)))
            .push<void>('/substances/checker?substance=MDMA'),
      );
      await tester.pumpAndSettle();
      expect(checker, findsOneWidget);
    }

    await pumpAppWithDatabase(tester, db: db);
    // The substance it opened with is one tap away.
    await open();
    await tapTab(tester, 'Substances');
    expect(find.byType(InteractionCheckerScreen), findsNothing);

    await open();
    await tester.enterText(find.byType(TextField), 'Ketamine');
    await tester.pumpAndSettle();
    await tapTab(tester, 'Substances');
    expect(find.byType(InteractionCheckerScreen), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await tapTab(tester, 'Substances');
    expect(find.byType(InteractionCheckerScreen), findsOneWidget);

    // Without it, only what the screen opened with is left.
    final own = find.widgetWithText(InputChip, 'Ketamine');
    await tester.tap(
      find.descendant(of: own, matching: find.byTooltip('Remove Ketamine')),
    );
    await tester.pumpAndSettle();
    expect(own, findsNothing);
    expect(find.widgetWithText(InputChip, 'MDMA'), findsOneWidget);
    await tapTab(tester, 'Substances');
    expect(find.byType(InteractionCheckerScreen), findsNothing);
    await unmountApp(tester);
  });
}
