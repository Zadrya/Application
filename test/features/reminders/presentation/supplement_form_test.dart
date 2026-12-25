// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/reminders/presentation/supplement_form_screen.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import 'reminders_test_support.dart';

void main() {
  late AppDatabase db;
  late FakeLocalNotifications system;

  setUp(() {
    db = openTestDatabase();
    system = FakeLocalNotifications();
  });
  tearDown(() => db.close());

  final form = find.byType(SupplementFormScreen);
  final save = find.text('Save');
  int count(String call) => system.calls.where((c) => c == call).length;

  Future<void> supplement(
    WidgetTester tester,
    int n, {
    int minute = 540,
    String label = 'Magnesium',
    bool enabled = true,
  }) => insertReminder(
    tester,
    db,
    n,
    'supplement',
    enabled: enabled,
    schedule: '{"minuteOfDay": $minute}',
    params: '{"label": "$label"}',
  );

  Future<void> refuse(WidgetTester tester, String write) => tester.runAsync(
    () => db.customStatement(
      'CREATE TRIGGER refuse BEFORE $write ON reminder '
      "BEGIN SELECT RAISE(ABORT, 'no'); END",
    ),
  );

  /// The new form with its time chosen, 9:00.
  Future<void> openNew(WidgetTester tester) async {
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a supplement'));
    await tapShown(tester, find.text('Time'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  appTest('a new one needs a time, asks for the permission and is on', (
    tester,
  ) async {
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a supplement'));
    await tapShown(tester, find.text('Save and turn on'));
    expect(form, findsOneWidget);
    expect(count('ask'), 0);
    expect(await storedReminders(tester, db), isEmpty);

    await tapShown(tester, find.text('Time'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('9:00 AM'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Magnesium   200 mg ');
    await tapShown(tester, find.text('Save and turn on'));

    expect(form, findsNothing);
    expect(count('ask'), 1);
    final row = (await storedReminders(tester, db)).single;
    expect(row.enabled, isTrue);
    expect(row.schedule, '{"minuteOfDay":540}');
    expect(row.params, '{"label":"Magnesium 200 mg"}');
    expect(system.pending, isNotEmpty);
    await tester.scrollUntilVisible(
      find.text('Magnesium 200 mg'),
      150,
      scrollable: shownList,
    );
  });

  appTest('one without a name is allowed, and called so', (tester) async {
    await openNew(tester);
    await tapShown(tester, find.text('Save and turn on'));
    expect((await storedReminders(tester, db)).single.params, '{"label":""}');
    await tester.scrollUntilVisible(
      find.text('Supplement without a name'),
      150,
      scrollable: shownList,
    );
  });

  appTest('a refused permission is told, and the reminder is kept', (
    tester,
  ) async {
    system.allowed = false;
    await openNew(tester);
    await tapShown(tester, find.text('Save and turn on'));
    expect(form, findsNothing);
    expect(find.textContaining('Notifications are not allowed'), findsWidgets);
    expect((await storedReminders(tester, db)).single.enabled, isTrue);
  });

  appTest('a second tap while the question is open stores nothing twice', (
    tester,
  ) async {
    final answer = Completer<void>();
    system.onCall = (call) => call == 'ask' ? answer.future : null;
    await openNew(tester);
    await tapShown(tester, find.text('Save and turn on'));
    await tapShown(tester, find.text('Save and turn on'));
    answer.complete();
    await settlePlan(tester);
    expect(form, findsNothing);
    expect(count('ask'), 1);
    expect(await storedReminders(tester, db), hasLength(1));
  });

  appTest('a change keeps it off when it is off, and asks nothing', (
    tester,
  ) async {
    await supplement(tester, 1, enabled: false);
    await openReminders(tester, db, system);
    await tapShown(tester, find.byTooltip('Edit Magnesium, 9:00 AM'));
    await tester.enterText(find.byType(TextField), 'Vitamin C');
    await tapShown(tester, save);
    final row = (await storedReminders(tester, db)).single;
    expect(row.enabled, isFalse);
    expect(row.schedule, '{"minuteOfDay":540}');
    expect(row.params, '{"label":"Vitamin C"}');
    expect(count('ask'), 0);
  });

  for (final savesFirst in [true, false]) {
    appTest('a form saved ${savesFirst ? 'before' : 'after'} a slow answer '
        'about the permission undoes nothing, nor is it undone', (
      tester,
    ) async {
      await supplement(tester, 1, enabled: false);
      await openReminders(tester, db, system);
      final answer = Completer<void>();
      system.onCall = (call) => call == 'ask' ? answer.future : null;
      await tapShown(tester, find.widgetWithText(SwitchListTile, 'Magnesium'));
      await tapShown(tester, find.byTooltip('Edit Magnesium, 9:00 AM'));
      await tester.enterText(find.byType(TextField), 'Vitamin C');
      if (savesFirst) await tapShown(tester, save);
      answer.complete();
      await settlePlan(tester);
      if (!savesFirst) await tapShown(tester, save);
      final row = (await storedReminders(tester, db)).single;
      expect(row.enabled, isTrue);
      expect(row.params, '{"label":"Vitamin C"}');
    });
  }

  appTest('the form says what a notification shows, with names and without', (
    tester,
  ) async {
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a supplement'));
    expect(find.textContaining('The notification shows it'), findsOneWidget);
    await tester.runAsync(
      () => storeSetting(db, 'privacy.hideSubstanceNames', 'true'),
    );
    await settlePlan(tester);
    expect(find.textContaining('The notification shows it'), findsNothing);
    expect(find.textContaining('does not show it'), findsOneWidget);
  });

  appTest('they are listed by time, and each switch is its own', (
    tester,
  ) async {
    await supplement(tester, 1, minute: 1200, label: 'Evening');
    await supplement(tester, 2, minute: 480, label: 'Morning');
    await openReminders(tester, db, system);
    await tapShown(tester, find.widgetWithText(SwitchListTile, 'Evening'));
    expect(
      tester.getTopLeft(find.text('Morning', skipOffstage: false)).dy,
      lessThan(tester.getTopLeft(find.text('Evening')).dy),
    );
    expect((await storedReminders(tester, db)).map((row) => row.enabled), [
      false,
      true,
    ]);
    await tapShown(tester, find.widgetWithText(SwitchListTile, 'Evening'));
    expect((await storedReminders(tester, db)).map((row) => row.enabled), [
      true,
      true,
    ]);
    expect(count('ask'), 0, reason: 'another one was on');
  });

  appTest('one can be deleted from its form, after a question', (tester) async {
    await supplement(tester, 1);
    await openReminders(tester, db, system);
    expect(system.pending, isNotEmpty);
    await tapShown(tester, find.byTooltip('Edit Magnesium, 9:00 AM'));
    await tapShown(tester, find.text('Delete'));
    expect(
      find.text('Delete the reminder for Magnesium, 9:00 AM?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await settlePlan(tester);
    expect(form, findsOneWidget);
    await tapShown(tester, find.text('Delete'));
    await tester.tap(find.text('Delete').last);
    await settlePlan(tester);
    expect(form, findsNothing);
    expect(await storedReminders(tester, db), isEmpty);
    expect(system.pending, isEmpty);
  });

  appTest('one that is gone meanwhile is told, and deleting it is no error', (
    tester,
  ) async {
    await supplement(tester, 1);
    await openReminders(tester, db, system);
    await tapShown(tester, find.byTooltip('Edit Magnesium, 9:00 AM'));
    await tester.runAsync(() => db.customStatement('DELETE FROM reminder'));
    await tapShown(tester, save);
    expect(find.textContaining('no longer exists'), findsOneWidget);
    expect(form, findsOneWidget);
    await tapShown(tester, find.text('Delete'));
    await tester.tap(find.text('Delete').last);
    await settlePlan(tester);
    expect(form, findsNothing);
  });

  appTest('a write that fails keeps the form and what was typed', (
    tester,
  ) async {
    await refuse(tester, 'INSERT');
    await openNew(tester);
    await tester.enterText(find.byType(TextField), 'Zinc');
    await tapShown(tester, find.text('Save and turn on'));
    expect(find.textContaining('could not be saved'), findsOneWidget);
    expect(find.text('Zinc'), findsOneWidget);
    expect(await storedReminders(tester, db), isEmpty);
  });

  appTest('a deletion that fails keeps the form', (tester) async {
    await supplement(tester, 1);
    await refuse(tester, 'DELETE');
    await openReminders(tester, db, system);
    await tapShown(tester, find.byTooltip('Edit Magnesium, 9:00 AM'));
    await tapShown(tester, find.text('Delete'));
    await tester.tap(find.text('Delete').last);
    await settlePlan(tester);
    expect(find.textContaining('could not be deleted'), findsOneWidget);
    expect(form, findsOneWidget);
    expect(await storedReminders(tester, db), hasLength(1));
  });

  for (final language in ['en', 'es']) {
    appTest('fits a small phone with text at 200 % ($language)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await supplement(tester, 1);
      await openReminders(
        tester,
        db,
        system,
        locale: Locale(language),
        textScale: 2,
      );
      await tapShown(tester, find.byIcon(Icons.edit_outlined));
      final list = shownList;
      for (var n = 0; n < 4; n++) {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.drag(list, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      semantics.dispose();
    });
  }
}
