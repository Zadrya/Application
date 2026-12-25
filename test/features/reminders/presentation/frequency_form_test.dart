// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/reminders/presentation/frequency_form_screen.dart';
import 'package:zadrya/features/reminders/presentation/reminder_widgets.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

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

  const customId = '019ad2a0-0000-7000-8000-0000000000c1';
  final form = find.byType(FrequencyFormScreen);
  final uses = find.widgetWithText(TextField, 'Number of uses');
  final days = find.widgetWithText(TextField, 'Number of days');
  final saveNew = find.text('Save and turn on');

  Future<void> rule(
    WidgetTester tester,
    int n, {
    String substance = 'MDMA',
    bool enabled = true,
  }) => insertReminder(
    tester,
    db,
    n,
    'frequency',
    enabled: enabled,
    params: '{"substanceRef": "$substance", "uses": 2, "windowDays": 30}',
  );

  Future<void> custom(WidgetTester tester) => tester.runAsync(
    () => db.customStatement(
      'INSERT INTO custom_substance (id, name, units) '
      "VALUES ('$customId', 'House blend', 'ml')",
    ),
  );

  Future<void> pick(WidgetTester tester, String name) async {
    await tapShown(tester, find.text('Substance'));
    final picker = find.byType(SubstancePickerScreen);
    await tester.enterText(
      find.descendant(of: picker, matching: find.byType(TextField)),
      name,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: picker,
        matching: find.widgetWithText(ListTile, name),
      ),
    );
    await settlePlan(tester);
  }

  appTest('a new one suggests nothing, and says what is missing', (
    tester,
  ) async {
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    for (final field in [uses, days]) {
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    }
    expect(find.textContaining('Enter a whole number'), findsNothing);
    await tapShown(tester, saveNew);
    expect(find.text('Enter a whole number from 1 to 100.'), findsOneWidget);
    expect(find.text('Enter a whole number from 1 to 365.'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(form, findsOneWidget);
    expect(system.calls, isNot(contains('ask')));
    expect(await storedReminders(tester, db), isEmpty);
  });

  appTest('what is typed is refused at once, never cut to the limit', (
    tester,
  ) async {
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    for (final (text, isRefused) in [
      ('101', true),
      ('2.5', true),
      ('0', true),
      ('100', false),
    ]) {
      await tester.enterText(uses, text);
      await tester.pump();
      expect(
        find.text('Enter a whole number from 1 to 100.'),
        isRefused ? findsOneWidget : findsNothing,
        reason: text,
      );
    }
    await pick(tester, 'MDMA');
    await tester.enterText(days, '30');
    await tester.enterText(uses, '101');
    await tapShown(tester, saveNew);
    expect(form, findsOneWidget);
    expect(system.calls, isNot(contains('ask')));
    expect(await storedReminders(tester, db), isEmpty);
  });

  appTest('that no number is known to be safe stays beside an error', (
    tester,
  ) async {
    final advice = find.textContaining('No number of uses is known to be safe');
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    expect(advice, findsOneWidget);
    await tester.enterText(uses, '101');
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a whole number'), findsOneWidget);
    expect(advice, findsOneWidget);
  });

  appTest('a dose that cannot be read is told while a rule is on', (
    tester,
  ) async {
    await rule(tester, 1);
    await tester.runAsync(() async {
      const experience = '019ad2a0-0000-7000-8000-0000000000e1';
      await insertRawExperience(db, experience);
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000000f1',
        experienceId: experience,
        route: ' ',
      );
    });
    await openReminders(tester, db, system);
    final note = find.textContaining('They are not counted');
    await tester.scrollUntilVisible(note, 150, scrollable: shownList);
    await tapShown(tester, find.widgetWithText(SwitchListTile, 'MDMA'));
    expect(note, findsNothing);
  });

  appTest('a slow answer about the permission does not undo an edit', (
    tester,
  ) async {
    await rule(tester, 1, enabled: false);
    await openReminders(tester, db, system);
    final answer = Completer<void>();
    system.onCall = (call) => call == 'ask' ? answer.future : null;
    await tapShown(tester, find.widgetWithText(SwitchListTile, 'MDMA'));
    await tapShown(tester, find.byTooltip('Edit MDMA'));
    await tester.enterText(uses, '4');
    await tapShown(tester, find.text('Save'));
    answer.complete();
    await settlePlan(tester);
    final row = (await storedReminders(tester, db)).single;
    expect(row.enabled, isTrue);
    expect(row.params, contains('"uses":4'));
  });

  test('only a rule that is refused names its substance', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const taken = ReminderSlotTaken('019ad2a0-0000-7000-8000-0000000000d1');
    expect(
      reminderFailure(l10n, taken, isRule: true),
      contains('already has a rule'),
    );
    expect(
      reminderFailure(l10n, taken, isRule: false),
      l10n.remindersSaveFailed,
    );
  });

  appTest('a new one asks for the permission, is on and is listed', (
    tester,
  ) async {
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    await pick(tester, 'MDMA');
    await tester.enterText(uses, '1');
    await tester.enterText(days, ' 30 ');
    await tapShown(tester, saveNew);
    expect(form, findsNothing);
    expect(system.calls.where((call) => call == 'ask'), hasLength(1));
    final row = (await storedReminders(tester, db)).single;
    expect(row.enabled, isTrue);
    expect(row.params, '{"substanceRef":"MDMA","uses":1,"windowDays":30}');
    await tester.scrollUntilVisible(
      find.text('1 use in 30 days'),
      150,
      scrollable: shownList,
    );
  });

  appTest('a custom substance is stored by its id and shown by its name', (
    tester,
  ) async {
    await custom(tester);
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    await pick(tester, 'House blend');
    await tester.enterText(uses, '3');
    await tester.enterText(days, '7');
    await tapShown(tester, saveNew);
    expect(
      (await storedReminders(tester, db)).single.params,
      contains(customId),
    );
    await tester.scrollUntilVisible(
      find.widgetWithText(SwitchListTile, 'House blend'),
      150,
      scrollable: shownList,
    );
  });

  appTest('a custom substance deleted meanwhile is told', (tester) async {
    await custom(tester);
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    await pick(tester, 'House blend');
    await tester.enterText(uses, '3');
    await tester.enterText(days, '7');
    await tester.runAsync(
      () => db.customStatement('DELETE FROM custom_substance'),
    );
    await tapShown(tester, saveNew);
    expect(
      find.textContaining('This substance no longer exists'),
      findsOneWidget,
    );
    expect(form, findsOneWidget);
    expect(await storedReminders(tester, db), isEmpty);
  });

  appTest('a second rule for one substance is refused', (tester) async {
    await rule(tester, 1, enabled: false);
    await openReminders(tester, db, system);
    await tapShown(tester, find.text('Add a frequency rule'));
    await pick(tester, 'MDMA');
    await tester.enterText(uses, '3');
    await tester.enterText(days, '7');
    await tapShown(tester, saveNew);
    expect(find.textContaining('already has a rule'), findsOneWidget);
    expect(await storedReminders(tester, db), hasLength(1));
  });

  appTest('of two rules an import left, the second cannot be turned on too', (
    tester,
  ) async {
    await rule(tester, 1);
    await rule(tester, 2, enabled: false);
    await openReminders(tester, db, system);
    final switches = find.widgetWithText(SwitchListTile, 'MDMA');
    await tester.scrollUntilVisible(
      find.text('Add a frequency rule'),
      150,
      scrollable: shownList,
    );
    await tapShown(tester, switches.last);
    expect(find.textContaining('already has a rule'), findsOneWidget);
    expect((await storedReminders(tester, db)).map((row) => row.enabled), [
      true,
      false,
    ]);
  });

  appTest('a change keeps the substance, and it can be deleted', (
    tester,
  ) async {
    await rule(tester, 1);
    await openReminders(tester, db, system);
    await tapShown(tester, find.byTooltip('Edit MDMA'));
    await tapShown(tester, find.text('Substance'));
    expect(find.byType(SubstancePickerScreen), findsNothing);
    await tester.enterText(uses, '4');
    await tapShown(tester, find.text('Save'));
    final row = (await storedReminders(tester, db)).single;
    expect(row.enabled, isTrue);
    expect(row.params, '{"substanceRef":"MDMA","uses":4,"windowDays":30}');

    await tapShown(tester, find.byTooltip('Edit MDMA'));
    await tapShown(tester, find.text('Delete'));
    expect(find.text('Delete the frequency rule for MDMA?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await settlePlan(tester);
    expect(form, findsNothing);
    expect(await storedReminders(tester, db), isEmpty);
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
      await rule(tester, 1);
      await openReminders(
        tester,
        db,
        system,
        locale: Locale(language),
        textScale: 2,
      );
      await tapShown(tester, find.byIcon(Icons.edit_outlined));
      await tester.enterText(find.byType(TextField).first, 'x');
      final list = shownList;
      for (var n = 0; n < 6; n++) {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.drag(list, const Offset(0, -300));
      }
      semantics.dispose();
    });
  }
}
