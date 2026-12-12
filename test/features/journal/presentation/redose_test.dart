// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/redose_sheet.dart';

import '../../../goldens.dart';
import '../data/journal_test_support.dart';
import 'experience_test_support.dart';
import 'log_test_support.dart';

Future<void> scrollTo(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

/// Pumps until [done] holds; a write started from the screen completes
/// outside fake time.
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var tries = 0; tries < 200; tries++) {
    await tester.pumpAndSettle();
    if (done()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  fail('the screen never reached the expected state');
}

Future<void> open(WidgetTester tester, AppDatabase db, String id) async {
  setGoldenSurface(tester, height: 4000);
  await openExperience(tester, db, id);
}

/// Taps "Plan a redose" and, when the sheet asks, the choice that
/// contains [choice].
Future<void> plan(WidgetTester tester, {String? choice}) async {
  final button = find.text('Plan a redose');
  await scrollTo(tester, button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  if (choice != null) {
    await tester.tap(
      find.descendant(
        of: find.byType(RedoseChoiceSheet),
        matching: find.textContaining(choice),
      ),
    );
    await tester.pumpAndSettle();
  }
  expect(find.byType(LogIngestionScreen), findsOneWidget);
  // The suggestion needs the journal, read outside fake time.
  await pumpUntil(
    tester,
    () => find.textContaining('time').evaluate().length > 1,
  );
}

Future<void> save(WidgetTester tester) async {
  final save = find.widgetWithText(FilledButton, 'Save');
  await tester.scrollUntilVisible(
    save,
    200,
    scrollable: find
        .descendant(
          of: find.byType(LogIngestionScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  // The form reads the journal outside fake time before it can save.
  await pumpUntil(
    tester,
    () => tester.widget<FilledButton>(save).onPressed != null,
  );
  await tester.tap(save);
  await tester.pumpAndSettle();
  final proceed = find.textContaining(RegExp(r'^(Continue|Log anyway)$'));
  if (proceed.evaluate().isNotEmpty) {
    await tester.tap(proceed.first);
    await tester.pumpAndSettle();
  }
  await pumpUntil(
    tester,
    () => find.byType(LogIngestionScreen).evaluate().isEmpty,
  );
}

Future<List<IngestionRow>> rows(WidgetTester tester, AppDatabase db) async =>
    (await tester.runAsync(
      () => (db.select(
        db.ingestions,
      )..orderBy([(t) => OrderingTerm.asc(t.startAt)])).get(),
    ))!;

Future<String> logOne(
  WidgetTester tester,
  AppDatabase db,
  IngestionDraft draft,
) async => (await tester.runAsync(
  () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(draft),
))!.ingestion.experienceId;

void main() {
  late AppDatabase db;
  setUpAll(initializeTimeZoneDatabase);
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  testWidgets('the suggestion is rounded up to a whole minute, so picking it '
      'again on the clock is not earlier than suggested', (tester) async {
    // Taken 30 s past a minute: the redose time falls between minutes.
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 100,
        startAt: logNow.subtract(const Duration(minutes: 59, seconds: 30)),
        zoneId: 'Europe/Madrid',
      ),
    );
    await open(tester, db, experienceId);
    await plan(tester);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('This is earlier than the suggested time.'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '50');
    await save(tester);
    // 11:00:30 plus 240 min is 15:00:30, rounded up to 15:01.
    expect(
      (await rows(tester, db)).last.startAt,
      logNow.add(const Duration(hours: 3, minutes: 1)).millisecondsSinceEpoch,
    );
    await closeApp(tester);
  });

  testWidgets('a plan keeps the consumer of the redose', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);
    await plan(tester, choice: 'Alex');
    final consumer = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Taken by'),
    );
    expect(consumer.enabled, isFalse);
    expect(consumer.controller!.text, 'Alex');
    await closeApp(tester);
  });

  testWidgets('journal rows that could not be read leave no suggestion', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await tester.runAsync(
      () => insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000008',
        experienceId: seeded.experienceId,
        substanceRef: ' ',
        startAt: logNow.millisecondsSinceEpoch,
      ),
    );
    await open(tester, db, seeded.experienceId);
    final button = find.text('Plan a redose');
    await scrollTo(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(RedoseChoiceSheet),
        matching: find.textContaining('Me'),
      ),
    );
    final notice = find.text(
      'No suggested time: 1 journal entry could not be read and may be an '
      'earlier dose. Choose the time.',
    );
    await pumpUntil(tester, () => notice.evaluate().isNotEmpty);
    expect(find.text('Choose a time'), findsOneWidget);
    expect(find.textContaining('Suggested time'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a redose is planned into the experience at the suggested time, '
      'a second one follows it, and the undo removes it (UC-04)', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);

    // Me and Alex took MDMA: the sheet asks which.
    await plan(tester, choice: 'Me');
    expect(find.text('Plan a redose'), findsWidgets);
    expect(find.text('MDMA'), findsOneWidget);
    expect(
      find.text(
        'Suggested time: when the effects of the earlier doses start to wear '
        'off, at the latest estimate.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('This time is an estimate, not a recommendation to take more.'),
      findsOneWidget,
    );
    final planned = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Planned'),
    );
    expect(planned.value, isTrue);
    expect(planned.onChanged, isNull);
    // The dose is never suggested.
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Dose'))
          .controller!
          .text,
      isEmpty,
    );
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '40');
    await save(tester);
    expect(find.text('Redose planned'), findsOneWidget);

    // The planned 40 mg in an hour has its offset start at the latest 4 h
    // later (onset 60 + come-up 30 + peak 150 min).
    var stored = await rows(tester, db);
    final first = stored.last;
    expect(first.isPlanned, isTrue);
    expect(first.experienceId, seeded.experienceId);
    expect(first.consumerName, isNull);
    expect(first.dose, 40);
    expect(
      first.startAt,
      logNow.add(const Duration(hours: 5)).millisecondsSinceEpoch,
    );

    // A second plan follows the first.
    await plan(tester, choice: 'Me');
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '30');
    await save(tester);
    stored = await rows(tester, db);
    expect(
      stored.last.startAt,
      logNow.add(const Duration(hours: 9)).millisecondsSinceEpoch,
    );
    expect(stored, hasLength(6));

    await tester.tap(find.text('Undo'));
    await pumpUntil(
      tester,
      () => find.text('Ingestion removed').evaluate().isNotEmpty,
    );
    expect(await rows(tester, db), hasLength(5));
    await closeApp(tester);
  });

  testWidgets('without duration data there is no suggested time, and nothing '
      'is saved until a time is chosen', (tester) async {
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'Ketamine',
        route: const DatasetRoute(AdministrationRoute.insufflated),
        units: 'mg',
        dose: 30,
        startAt: logNow.subtract(const Duration(minutes: 30)),
        zoneId: 'Europe/Madrid',
      ),
    );
    await open(tester, db, experienceId);

    // One substance and consumer: the form opens without the sheet.
    await plan(tester);
    expect(
      find.text(
        'No suggested time: there is no duration data for the route of an '
        'earlier dose. Choose the time.',
      ),
      findsOneWidget,
    );
    expect(find.text('Choose a time'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '20');
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save'),
    );
    expect(button.onPressed, isNull);
    await closeApp(tester);
  });

  testWidgets('a redose in a custom unit starts in that unit', (tester) async {
    final unitId = (await tester.runAsync(
      () => CustomSubstanceRepository(db, clock: FixedClock(logNow)).createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 100,
      ),
    ))!.id;
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 1,
        customUnitId: unitId,
        startAt: logNow.subtract(const Duration(hours: 1)),
        zoneId: 'Europe/Madrid',
      ),
    );
    await open(tester, db, experienceId);

    await plan(tester);
    expect(find.text('blue pill'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '1');
    await tester.pumpAndSettle();
    expect(find.text('Equals 100 mg'), findsOneWidget);
    await save(tester);
    final planned = (await rows(tester, db)).last;
    expect(planned.isPlanned, isTrue);
    expect(planned.customUnitId, unitId);
    expect(planned.dose, 1);
    // The same time as a known dose: 1 h ago plus 4 h.
    expect(
      planned.startAt,
      logNow.add(const Duration(hours: 3)).millisecondsSinceEpoch,
    );
    await closeApp(tester);
  });

  testWidgets('a planned dose is deleted and brought back by the undo', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);

    final menus = find.byTooltip('Actions for MDMA');
    // The planned dose is the latest of the experience: the last tile.
    await scrollTo(tester, menus.last);
    await tester.tap(menus.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await pumpUntil(tester, () => find.text('Undo').evaluate().isNotEmpty);
    expect(
      (await rows(tester, db)).where((r) => r.id == seeded.plannedId),
      isEmpty,
    );
    expect(find.text('Planned, not taken yet'), findsNothing);

    await tester.tap(find.text('Undo'));
    await pumpUntil(tester, () => find.text('Undone').evaluate().isNotEmpty);
    expect(
      (await rows(tester, db)).where((r) => r.id == seeded.plannedId),
      hasLength(1),
    );
    expect(find.text('Planned, not taken yet'), findsOneWidget);
    await closeApp(tester);
  });
}
