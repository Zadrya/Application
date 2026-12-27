// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/redose_sheet.dart';

import '../../../goldens.dart';
import '../../../pump_app.dart';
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

Future<void> open(
  WidgetTester tester,
  AppDatabase db,
  String id, {
  List<Override> overrides = const [],
}) async {
  setGoldenSurface(tester, height: 4000);
  await openExperience(tester, db, id, overrides: overrides);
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

/// A dangerous companion of MDMA, taken ten minutes ago.
final phenelzine = IngestionDraft(
  substanceRef: 'Phenelzine',
  route: const DatasetRoute(AdministrationRoute.oral),
  units: 'mg',
  dose: 15,
  startAt: logNow.subtract(const Duration(minutes: 10)),
  zoneId: 'Europe/Madrid',
);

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

  testWidgets('rows that could not be read, appearing after the time was '
      'suggested, clear that time', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);
    await plan(tester, choice: 'Me');
    expect(find.textContaining('Suggested time'), findsOneWidget);
    expect(find.text('Choose a time'), findsNothing);

    await tester.runAsync(
      () => insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000009',
        experienceId: seeded.experienceId,
        substanceRef: ' ',
        startAt: logNow.millisecondsSinceEpoch,
      ),
    );
    final notice = find.text(
      'No suggested time: 1 journal entry could not be read and may be an '
      'earlier dose. Choose the time.',
    );
    await pumpUntil(tester, () => notice.evaluate().isNotEmpty);
    expect(find.text('Choose a time'), findsOneWidget);
    expect(find.textContaining('Suggested time'), findsNothing);
    final save = find.widgetWithText(FilledButton, 'Save');
    await scrollTo(tester, save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await closeApp(tester);
  });

  testWidgets('rows that could not be read, appearing after the user picked '
      'a time, keep that time', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);
    await plan(tester, choice: 'Me');
    expect(find.textContaining('Suggested time'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.runAsync(
      () => insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-00000000000a',
        experienceId: seeded.experienceId,
        substanceRef: ' ',
        startAt: logNow.millisecondsSinceEpoch,
      ),
    );
    final notice = find.text(
      'No suggested time: 1 journal entry could not be read and may be an '
      'earlier dose. Choose the time.',
    );
    await pumpUntil(tester, () => notice.evaluate().isNotEmpty);
    expect(find.text('Choose a time'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '50');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    await scrollTo(tester, save);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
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

  testWidgets('a redose by another route keeps the unit of the last dose', (
    tester,
  ) async {
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'g',
        dose: 0.1,
        startAt: logNow.subtract(const Duration(hours: 1)),
        zoneId: 'Europe/Madrid',
      ),
    );
    await open(tester, db, experienceId);
    await plan(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '0.1');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<IngestionRoute>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insufflated').last);
    await tester.pumpAndSettle();
    await save(tester);
    final planned = (await rows(tester, db)).last;
    expect(planned.route, 'insufflated');
    expect(planned.dose, 0.1);
    expect(planned.units, 'g');
    await closeApp(tester);
  });

  group('a redose of 1 custom unit that is not offered', () {
    /// Logs 1 "blue pill" of 100 mg and plans its redose.
    Future<void> planCounted(
      WidgetTester tester, {
      bool archived = false,
      List<Override> overrides = const [],
    }) async {
      final units = CustomSubstanceRepository(db, clock: FixedClock(logNow));
      final unit = (await tester.runAsync(
        () => units.createUnit(
          substanceRef: 'MDMA',
          name: 'blue pill',
          unit: 'pill',
          dosePerUnit: 100,
        ),
      ))!;
      final experienceId = await logOne(
        tester,
        db,
        IngestionDraft(
          substanceRef: 'MDMA',
          route: const DatasetRoute(AdministrationRoute.oral),
          units: 'mg',
          dose: 1,
          customUnitId: unit.id,
          startAt: logNow.subtract(const Duration(hours: 1)),
          zoneId: 'Europe/Madrid',
        ),
      );
      if (archived) {
        await tester.runAsync(
          () => units.updateUnit(
            CustomUnit(
              id: unit.id,
              substanceRef: unit.substanceRef,
              name: unit.name,
              unit: unit.unit,
              dosePerUnit: unit.dosePerUnit,
              createdAt: unit.createdAt,
              archived: true,
            ),
          ),
        );
      }
      await open(tester, db, experienceId, overrides: overrides);
      await plan(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Dose'), '1');
      await tester.pumpAndSettle();
    }

    FormFieldState<Object> unitField(WidgetTester tester) =>
        tester.state(find.byType(DropdownButtonFormField<Object>));

    VoidCallback? saveOf(WidgetTester tester) => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
        .onPressed;

    void expectNoUnit(WidgetTester tester, String name) {
      expect(unitField(tester).value, isNull);
      expect(find.textContaining('Dose class'), findsNothing);
      expect(
        find.text(
          'The unit used until now ($name) is not offered. Check the '
          'number and choose a unit before you save.',
        ),
        findsOneWidget,
      );
      expect(saveOf(tester), isNull);
    }

    testWidgets('archived: names it, and waits for the unit the user picks', (
      tester,
    ) async {
      await planCounted(tester, archived: true);
      expectNoUnit(tester, 'blue pill');

      await tester.tap(find.byType(DropdownButtonFormField<Object>));
      await tester.pumpAndSettle();
      expect(find.text('blue pill'), findsNothing);
      await tester.tap(find.text('mg').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('is not offered'), findsNothing);
      expect(find.textContaining('Dose class'), findsOneWidget);
      await save(tester);
      final planned = (await rows(tester, db)).last;
      expect(planned.isPlanned, isTrue);
      expect(planned.dose, 1);
      expect(planned.units, 'mg');
      expect(planned.customUnitId, isNull);
      await closeApp(tester);
    });

    for (final (name, units) in [
      ('not found', Stream.value(JournalRead<CustomUnit>(const []))),
      ('not read', Stream<JournalRead<CustomUnit>>.error(StateError('x'))),
    ]) {
      testWidgets('$name: chooses no unit', (tester) async {
        await planCounted(
          tester,
          overrides: [customUnitsProvider.overrideWith((ref) => units)],
        );
        expectNoUnit(tester, 'a custom unit that could not be found');
        await closeApp(tester);
      });
    }
  });

  testWidgets('a redose waits for the custom units, then starts in its unit', (
    tester,
  ) async {
    final unit = (await tester.runAsync(
      () => CustomSubstanceRepository(db, clock: FixedClock(logNow)).createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 100,
      ),
    ))!;
    await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 1,
        customUnitId: unit.id,
        startAt: logNow.subtract(const Duration(hours: 1)),
        zoneId: 'Europe/Madrid',
      ),
    );
    final template = (await tester.runAsync(
      () => IngestionRepository(
        database: db,
        clock: FixedClock(logNow),
      ).watchAll().first,
    ))!.items.single;
    final units = StreamController<JournalRead<CustomUnit>>();
    // Not awaited: without a listener it never ends.
    addTearDown(() => unawaited(units.close()));
    setGoldenSurface(tester, height: 4000);
    await pumpApp(
      tester,
      dataset: logDataset,
      overrides: [
        ...logOverrides(db),
        customUnitsProvider.overrideWith((ref) => units.stream),
      ],
    );
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => LogIngestionScreen(redoseOf: template),
          ),
        );
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '1');
    await tester.pumpAndSettle();
    final unitField = find.byType(DropdownButtonFormField<Object>);
    final saveButton = find.widgetWithText(FilledButton, 'Save');
    expect(tester.state<FormFieldState<Object>>(unitField).value, isNull);
    expect(find.textContaining('Dose class'), findsNothing);
    // Not known yet, so nothing says that it is not offered.
    expect(find.textContaining('is not offered'), findsNothing);
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    units.add(JournalRead<CustomUnit>([unit]));
    await tester.pumpAndSettle();
    expect(find.text('blue pill'), findsOneWidget);
    expect(find.text('Equals 100 mg'), findsOneWidget);
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await closeApp(tester);
  });

  testWidgets('"Mark as taken" takes the planned dose now, adds it to the '
      'totals, and the undo plans it again', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);

    expect(find.text('Planned, not taken yet'), findsOneWidget);
    expect(find.text('MDMA: 120 mg'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Mark the planned dose of MDMA as taken now'),
      findsOneWidget,
    );
    final original = (await rows(
      tester,
      db,
    )).singleWhere((r) => r.id == seeded.plannedId);
    await tester.tap(find.text('Mark as taken'));
    await pumpUntil(
      tester,
      () => find.textContaining('Marked as taken at').evaluate().isNotEmpty,
    );
    var row = (await rows(
      tester,
      db,
    )).singleWhere((r) => r.id == seeded.plannedId);
    expect(row.isPlanned, isFalse);
    expect(row.startAt, logNow.millisecondsSinceEpoch);
    expect(find.text('Planned, not taken yet'), findsNothing);
    expect(find.text('MDMA: 160 mg'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await pumpUntil(tester, () => find.text('Undone').evaluate().isNotEmpty);
    row = (await rows(tester, db)).singleWhere((r) => r.id == seeded.plannedId);
    // The undo writes back the row exactly as it was stored.
    expect(row, original);
    expect(find.text('MDMA: 120 mg'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('"Mark as taken" keeps the notes and the stomach fullness of '
      'the plan', (tester) async {
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 40,
        startAt: logNow.add(const Duration(hours: 1)),
        zoneId: 'Europe/Madrid',
        isPlanned: true,
        stomach: 'full',
        notes: 'After dinner',
      ),
    );
    await open(tester, db, experienceId);
    await tester.tap(find.text('Mark as taken'));
    await pumpUntil(
      tester,
      () => find.textContaining('Marked as taken at').evaluate().isNotEmpty,
    );
    final row = (await rows(tester, db)).single;
    expect(row.isPlanned, isFalse);
    expect(row.stomach, 'full');
    expect(row.notes, 'After dinner');
    await closeApp(tester);
  });

  testWidgets('a redose starts without the stomach fullness and the notes of '
      'the dose', (tester) async {
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 100,
        startAt: logNow.subtract(const Duration(hours: 2)),
        zoneId: 'Europe/Madrid',
        stomach: 'full',
        notes: 'After dinner',
      ),
    );
    await open(tester, db, experienceId);
    await plan(tester);
    expect(find.text('Not given'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Dose'), '40');
    await tester.pumpAndSettle();
    await save(tester);
    final row = (await rows(tester, db)).singleWhere((r) => r.isPlanned);
    expect(row.stomach, isNull);
    expect(row.notes, isEmpty);
    await closeApp(tester);
  });

  testWidgets('"Mark as taken" warns of a dangerous combination first, and '
      'Back changes nothing', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await logOne(tester, db, phenelzine);
    await open(tester, db, seeded.experienceId);

    await scrollTo(tester, find.text('Mark as taken'));
    await tester.tap(find.text('Mark as taken'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Phenelzine'), findsWidgets);
    expect(find.text('Log anyway'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    final row = (await rows(
      tester,
      db,
    )).singleWhere((r) => r.id == seeded.plannedId);
    expect(row.isPlanned, isTrue);
    await closeApp(tester);
  });

  testWidgets('"Mark as taken" of a dangerous combination needs the '
      'confirmation, then takes the dose', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await logOne(tester, db, phenelzine);
    await open(tester, db, seeded.experienceId);

    await scrollTo(tester, find.text('Mark as taken'));
    await tester.tap(find.text('Mark as taken'));
    await tester.pumpAndSettle();
    final logAnyway = find.widgetWithText(FilledButton, 'Log anyway');
    expect(tester.widget<FilledButton>(logAnyway).onPressed, isNull);
    await tester.tap(find.text('I understand this combination is dangerous'));
    await tester.pumpAndSettle();
    await tester.tap(logAnyway);
    await pumpUntil(
      tester,
      () => find.textContaining('Marked as taken at').evaluate().isNotEmpty,
    );
    final row = (await rows(
      tester,
      db,
    )).singleWhere((r) => r.id == seeded.plannedId);
    expect(row.isPlanned, isFalse);
    expect(row.startAt, logNow.millisecondsSinceEpoch);
    await closeApp(tester);
  });

  for (final (what, override) in [
    (
      'the journal',
      allIngestionsProvider.overrideWith((ref) async* {
        yield JournalRead<Ingestion>(const []);
        throw StateError('unreadable');
      }),
    ),
    (
      'the custom substances',
      customSubstancesProvider.overrideWith((ref) async* {
        yield JournalRead<CustomSubstance>(const []);
        throw StateError('unreadable');
      }),
    ),
  ]) {
    testWidgets('"Mark as taken" changes nothing when $what fails after '
        'it was read', (tester) async {
      final seeded = await seedExperience(tester, db, withExtras: false);
      setGoldenSurface(tester, height: 4000);
      await openExperience(
        tester,
        db,
        seeded.experienceId,
        overrides: [override],
      );

      await scrollTo(tester, find.text('Mark as taken'));
      await tester.tap(find.text('Mark as taken'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The interactions cannot be checked right now, so the dose was not '
          'marked as taken. Try again in a moment.',
        ),
        findsOneWidget,
      );
      final row = (await rows(
        tester,
        db,
      )).singleWhere((r) => r.id == seeded.plannedId);
      expect(row.isPlanned, isTrue);
      await closeApp(tester);
    });
  }

  testWidgets('a planned time range is marked as taken in the form, at the '
      'times given, never in the future', (tester) async {
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 100,
        startAt: logNow.subtract(const Duration(hours: 4)),
        zoneId: 'Europe/Madrid',
      ),
    );
    final past = (await tester.runAsync(
      () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: 'MDMA',
          route: const DatasetRoute(AdministrationRoute.oral),
          units: 'mg',
          dose: 40,
          startAt: logNow.subtract(const Duration(hours: 2)),
          endAt: logNow.subtract(const Duration(hours: 1)),
          zoneId: 'Europe/Madrid',
          isPlanned: true,
        ),
        override: ChooseExperience(experienceId),
      ),
    ))!.ingestion;
    final original = (await rows(
      tester,
      db,
    )).singleWhere((r) => r.id == past.id);
    await open(tester, db, experienceId);

    await scrollTo(tester, find.text('Mark as taken'));
    await tester.tap(find.text('Mark as taken'));
    await tester.pumpAndSettle();
    expect(find.byType(LogIngestionScreen), findsOneWidget);
    expect(
      find.text(
        'When did you really start and finish taking it? Set both times; '
        'the end cannot be in the future.',
      ),
      findsOneWidget,
    );
    final planned = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Planned'),
    );
    expect(planned.value, isFalse);
    expect(planned.onChanged, isNull);
    await save(tester);
    expect(find.text('Marked as taken.'), findsOneWidget);
    var row = (await rows(tester, db)).singleWhere((r) => r.id == past.id);
    expect(row.isPlanned, isFalse);
    expect(row.startAt, original.startAt);
    expect(row.endAt, original.endAt);

    await tester.tap(find.text('Undo'));
    await pumpUntil(tester, () => find.text('Undone').evaluate().isNotEmpty);
    row = (await rows(tester, db)).singleWhere((r) => r.id == past.id);
    expect(row, original);
    await closeApp(tester);
  });

  testWidgets('a planned time range that ends in the future cannot be saved '
      'as taken', (tester) async {
    final experienceId = await logOne(
      tester,
      db,
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        dose: 40,
        startAt: logNow.subtract(const Duration(hours: 1)),
        endAt: logNow.add(const Duration(hours: 1)),
        zoneId: 'Europe/Madrid',
        isPlanned: true,
      ),
    );
    await open(tester, db, experienceId);

    await scrollTo(tester, find.text('Mark as taken'));
    await tester.tap(find.text('Mark as taken'));
    await pumpUntil(
      tester,
      () => find
          .text(
            'A dose that was taken cannot move to the future. Pick a time '
            'up to now.',
          )
          .evaluate()
          .isNotEmpty,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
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

  testWidgets("a redose choice stored under a blank name is the user's, and a "
      'stored name is shown cleaned', (tester) async {
    const experienceId = '019ad2a0-0000-7000-8000-0000000000e2';
    final startAt = logNow
        .subtract(const Duration(hours: 1))
        .millisecondsSinceEpoch;
    await tester.runAsync(() async {
      await insertRawExperience(db, experienceId);
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000000a2',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: startAt,
        consumerName: ' ',
      );
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000000a3',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: startAt,
        consumerName: '  Alex ',
      );
    });
    await open(tester, db, experienceId);
    final button = find.text('Plan a redose');
    await scrollTo(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final sheet = find.byType(RedoseChoiceSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('Me · Oral')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Taken by Alex · Oral')),
      findsOneWidget,
    );
    await closeApp(tester);
  });

  testWidgets("a redose choice shows a companion with the journal's "
      'spelling, counted over every row', (tester) async {
    const experienceId = '019ad2a0-0000-7000-8000-0000000004e0';
    const other = '019ad2a0-0000-7000-8000-0000000004e1';
    final startAt = logNow
        .subtract(const Duration(hours: 1))
        .millisecondsSinceEpoch;
    await tester.runAsync(() async {
      await insertRawExperience(db, experienceId);
      await insertRawExperience(db, other);
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000004a0',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: startAt,
      );
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000004a1',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: startAt,
        consumerName: 'ALEX',
      );
      for (var i = 0; i < 10; i++) {
        await insertRawIngestion(
          db,
          id: '019ad2a0-0000-7000-8000-0000000004b$i',
          experienceId: other,
          substanceRef: 'MDMA',
          startAt: startAt - Duration.millisecondsPerDay * 30,
          consumerName: 'Alex',
        );
      }
    });
    await open(tester, db, experienceId);
    final button = find.text('Plan a redose');
    await scrollTo(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final sheet = find.byType(RedoseChoiceSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('Taken by Alex · Oral')),
      findsOneWidget,
    );
    await closeApp(tester);
  });
}
