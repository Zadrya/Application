// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/settings/presentation/custom_units_screen.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';

import '../../journal/data/journal_test_support.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../settings_test_support.dart';

final now = DateTime.utc(2026, 12, 1, 12);

CustomSubstanceRepository repository(AppDatabase db) =>
    CustomSubstanceRepository(db, clock: FixedClock(now));

Future<void> openUnits(
  WidgetTester tester,
  AppDatabase db, {
  Locale locale = const Locale('en', 'US'),
  double textScale = 1,
  List<Override> overrides = const [],
}) async {
  await pumpAppWithDatabase(
    tester,
    db: db,
    locale: locale,
    textScale: textScale,
    overrides: overrides,
  );
  GoRouter.of(tester.element(find.byType(NavigationBar)))
      .go('/settings/custom-units');
  await tester.pumpAndSettle();
}

Future<List<CustomUnitRow>> storedUnits(WidgetTester tester, AppDatabase db) =>
    tester
        .runAsync(() => db.select(db.customUnits).get())
        .then((rows) => rows!);

Future<void> openForm(WidgetTester tester) async {
  await tester.tap(find.byType(FloatingActionButton));
  await tester.pumpAndSettle();
  expect(find.byType(NewCustomUnitScreen), findsOneWidget);
}

Future<void> pickSubstance(WidgetTester tester, String query) async {
  // Saving scrolled to the end of the form.
  await tester.drag(find.byType(ListView).last, const Offset(0, 1000));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'Substance'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(SubstancePickerScreen),
      matching: find.widgetWithText(ListTile, query),
    ),
  );
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> save(WidgetTester tester) async {
  final button = find.widgetWithText(FilledButton, 'Save unit');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  appTest('says when there is no unit, and that units are not edited', (
    tester,
  ) async {
    await openUnits(tester, db);
    expect(find.textContaining('No custom units yet'), findsOneWidget);
    expect(find.textContaining('Units cannot be edited'), findsOneWidget);
  });

  appTest('adds a unit of a dataset substance, in its units', (tester) async {
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'MDMA');
    expect(
      find.text('Per unit, in mg. Leave it empty if unknown.'),
      findsOneWidget,
    );
    expect(find.textContaining('Base unit: mg.'), findsOneWidget);
    await tester.enterText(field('Name'), '  blue   pill ');
    await tester.enterText(field('Unit'), 'pill');
    await tester.enterText(field('Dose of one unit'), '80.5');
    await tester.tap(find.text('The dose is an estimate'));
    await tester.pumpAndSettle();
    await save(tester);

    final rows = await storedUnits(tester, db);
    expect(rows, hasLength(1));
    expect(rows.single.substanceRef, 'MDMA');
    expect(rows.single.name, 'blue pill');
    expect(rows.single.dosePerUnit, 80.5);
    expect(rows.single.isEstimate, isTrue);
    expect(find.byType(CustomUnitsScreen), findsOneWidget);
    expect(find.text('1 pill = 80.5 mg'), findsOneWidget);
    expect(find.text('The dose is an estimate.'), findsOneWidget);
  });

  appTest('refuses 1.500 in English rather than reading 1.5', (tester) async {
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Name'), 'scoop');
    await tester.enterText(field('Unit'), 'scoop');
    await tester.enterText(field('Dose of one unit'), '1.500');
    await tester.pumpAndSettle();
    expect(find.textContaining('such as 1.5 or 1500'), findsOneWidget);
    await save(tester);
    expect(await storedUnits(tester, db), isEmpty);

    await tester.enterText(field('Dose of one unit'), '0.125');
    await tester.pumpAndSettle();
    await save(tester);
    expect((await storedUnits(tester, db)).single.dosePerUnit, 0.125);
  });

  appTest('an empty dose is unknown, never zero', (tester) async {
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Name'), 'tab');
    await tester.enterText(field('Unit'), 'tab');
    await save(tester);

    expect((await storedUnits(tester, db)).single.dosePerUnit, isNull);
    expect(find.text('1 tab: dose unknown'), findsOneWidget);
  });

  appTest('refuses a blank name, a zero dose and no substance', (tester) async {
    await openUnits(tester, db);
    await openForm(tester);
    await tester.enterText(field('Dose of one unit'), '0');
    await tester.pumpAndSettle();
    expect(find.textContaining('A dose of zero'), findsOneWidget);
    await save(tester);

    expect(find.text('Choose a substance.'), findsOneWidget);
    expect(find.text('Required.'), findsNWidgets(2));
    expect(await storedUnits(tester, db), isEmpty);
  });

  appTest('reads a decimal comma in Spanish and refuses a point', (
    tester,
  ) async {
    await openUnits(tester, db, locale: const Locale('es', 'ES'));
    await openForm(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Sustancia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'MDMA');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'MDMA').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Nombre'), 'gota');
    await tester.enterText(field('Unidad'), 'gota');
    await tester.enterText(field('Dosis de una unidad'), '1.500');
    await tester.pumpAndSettle();
    expect(find.textContaining('separador de miles'), findsOneWidget);
    expect(find.textContaining('como 1,5 o 1500'), findsOneWidget);

    await tester.enterText(field('Dosis de una unidad'), '0,5');
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Guardar unidad');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect((await storedUnits(tester, db)).single.dosePerUnit, 0.5);
    expect(find.text('1 gota = 0,5 mg'), findsOneWidget);
  });

  appTest('picks a custom substance and shows its units', (tester) async {
    await tester.runAsync(
      () => repository(db).createSubstance(name: 'Mystery', units: 'drops'),
    );
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'Mystery');
    expect(
      find.text('Per unit, in drops. Leave it empty if unknown.'),
      findsOneWidget,
    );
    await tester.enterText(field('Name'), 'dropper');
    await tester.enterText(field('Unit'), 'dropper');
    await tester.enterText(field('Dose of one unit'), '20');
    await save(tester);

    expect(find.text('Mystery'), findsOneWidget);
    expect(find.text('1 dropper = 20 drops'), findsOneWidget);
  });

  Future<void> openWithDose(WidgetTester tester, String dose) async {
    final kanna = await tester.runAsync(
      () => repository(db).createSubstance(name: 'Kanna', units: 'g'),
    );
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'Kanna');
    await tester.enterText(field('Name'), 'capsule');
    await tester.enterText(field('Unit'), 'capsule');
    await tester.enterText(field('Dose of one unit'), dose);
    await tester.pumpAndSettle();
    expect(kanna!.units, 'g');
  }

  appTest('a dose typed before the unit of its substance changed on its page '
      'is asked for again', (tester) async {
    await openWithDose(tester, '2');

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Substances'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Kanna'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Unit'), 'mg');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Base unit: mg.'), findsOneWidget);
    expect(
      find.textContaining('You entered this in g, and this substance is now'),
      findsOneWidget,
    );
    await save(tester);
    expect(await storedUnits(tester, db), isEmpty);

    await tester.enterText(field('Dose of one unit'), '2000');
    await tester.pumpAndSettle();
    expect(find.textContaining('You entered this in'), findsNothing);
    await save(tester);
    expect((await storedUnits(tester, db)).single.dosePerUnit, 2000);
    expect(find.text('1 capsule = 2000 mg'), findsOneWidget);
  });

  appTest('a typed dose never moves to the unit of another substance', (
    tester,
  ) async {
    await openWithDose(tester, '2');
    await pickSubstance(tester, 'MDMA');
    expect(find.textContaining('You entered this in g'), findsOneWidget);
    await save(tester);
    expect(await storedUnits(tester, db), isEmpty);

    await pickSubstance(tester, 'Kanna');
    expect(find.textContaining('You entered this in'), findsNothing);
    await save(tester);
    expect((await storedUnits(tester, db)).single.dosePerUnit, 2);
  });

  appTest('a dose typed before any substance counts the first one chosen', (
    tester,
  ) async {
    await openUnits(tester, db);
    await openForm(tester);
    await tester.enterText(field('Dose of one unit'), '80');
    await tester.enterText(field('Name'), 'pill');
    await tester.enterText(field('Unit'), 'pill');
    await pickSubstance(tester, 'MDMA');
    expect(find.textContaining('You entered this in'), findsNothing);
    await save(tester);
    expect((await storedUnits(tester, db)).single.dosePerUnit, 80);
  });

  appTest('a unit changed while saving stores nothing and says so', (
    tester,
  ) async {
    await openWithDose(tester, '2');
    // In the database alone: no stream tells the form.
    await tester.runAsync(
      () => db.customStatement("UPDATE custom_substance SET units = 'mg'"),
    );
    await save(tester);
    expect(await storedUnits(tester, db), isEmpty);
    expect(
      find.textContaining('The unit of that substance has just changed.'),
      findsOneWidget,
    );
    expect(find.byType(NewCustomUnitScreen), findsOneWidget);
  });

  appTest('its picker lists a full name first, and leaves near own ones out', (
    tester,
  ) async {
    await tester.runAsync(
      () => repository(db).createSubstance(name: 'MDNA', units: 'mg'),
    );
    await openUnits(tester, db);
    await openForm(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Substance'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'MDMA');
    await tester.pumpAndSettle();

    final names = [
      for (final tile in tester.widgetList<ListTile>(
        find.descendant(
          of: find.byType(SubstancePickerScreen),
          matching: find.byType(ListTile),
        ),
      ))
        (tile.title! as Text).data,
    ];
    expect(names.first, 'MDMA');
    expect(names, isNot(contains('MDNA')));
  });

  group('deleting a unit', () {
    Future<CustomUnit> add(
      WidgetTester tester, {
      String ref = 'MDMA',
      String name = 'blue pill',
    }) async => (await tester.runAsync(
      () => repository(db).createUnit(
        substanceRef: ref,
        name: name,
        unit: 'pill',
        dosePerUnit: 100,
      ),
    ))!;

    /// An ingestion counted in [unit]; one with an uppercase id cannot be read
    /// (ADR 0026).
    Future<void> use(
      WidgetTester tester,
      CustomUnit unit, {
      String id = '019ad2a0-0000-7000-8000-000000000001',
      bool isPlanned = false,
    }) => tester.runAsync(() async {
      const experience = '019ad2a0-0000-7000-8000-0000000000e1';
      await db.delete(db.experiences).go();
      await insertRawExperience(db, experience);
      await insertRawIngestion(
        db,
        id: id,
        experienceId: experience,
        substanceRef: unit.substanceRef,
        isPlanned: isPlanned,
      );
      await (db.update(db.ingestions)..where((row) => row.id.equals(id))).write(
        IngestionsCompanion(customUnitId: Value(unit.id)),
      );
    });

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
    }

    const inUse =
        'It cannot be deleted: some doses use it and would lose their amount.';

    appTest('asks first, then deletes one no dose uses', (tester) async {
      await add(tester);
      await openUnits(tester, db);
      await tester.tap(find.byTooltip('Delete blue pill'));
      await tester.pumpAndSettle();
      expect(find.text('Delete blue pill?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(await storedUnits(tester, db), hasLength(1));

      await tester.tap(find.byTooltip('Delete blue pill'));
      await tester.pumpAndSettle();
      await confirm(tester);
      expect(await storedUnits(tester, db), isEmpty);
      expect(find.text('blue pill deleted.'), findsOneWidget);
      expect(find.byTooltip('Delete blue pill'), findsNothing);
    });

    appTest('an archived one can be deleted too', (tester) async {
      await add(tester);
      await tester.runAsync(
        () => db.customStatement('UPDATE custom_unit SET archived = 1'),
      );
      await openUnits(tester, db);
      expect(find.byTooltip('Restore blue pill'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete blue pill'));
      await tester.pumpAndSettle();
      await confirm(tester);
      expect(await storedUnits(tester, db), isEmpty);
    });

    for (final (what, id, isPlanned) in [
      ('taken', '019ad2a0-0000-7000-8000-000000000001', false),
      ('planned', '019ad2a0-0000-7000-8000-000000000001', true),
      ('unreadable', '019AD2A0-0000-7000-8000-000000000001', false),
    ]) {
      appTest(
        'a unit of a dose that is $what can only be archived, and says why',
        (tester) async {
          final unit = await add(tester);
          await add(tester, name: 'free');
          await use(tester, unit, id: id, isPlanned: isPlanned);
          await openUnits(tester, db);
          expect(find.byTooltip('Archive blue pill'), findsOneWidget);
          expect(find.byTooltip('Delete blue pill'), findsNothing);
          expect(find.byTooltip('Delete free'), findsOneWidget);
          expect(find.text(inUse), findsOneWidget);
        },
      );
    }

    appTest('a dose logged while it asks keeps the unit, and says why', (
      tester,
    ) async {
      final unit = await add(tester);
      await openUnits(tester, db);
      await tester.tap(find.byTooltip('Delete blue pill'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => IngestionRepository(database: db, clock: FixedClock(now)).log(
          IngestionDraft(
            substanceRef: 'MDMA',
            route: const DatasetRoute(AdministrationRoute.oral),
            units: 'mg',
            dose: 2,
            startAt: now,
            zoneId: 'Europe/Madrid',
            customUnitId: unit.id,
          ),
        ),
      );
      await confirm(tester);
      expect(await storedUnits(tester, db), hasLength(1));
      expect(
        find.descendant(of: find.byType(SnackBar), matching: find.text(inUse)),
        findsOneWidget,
      );
    });

    appTest('a failure is told and deletes nothing', (tester) async {
      await add(tester);
      await openUnits(tester, db);
      await tester.runAsync(
        () => db.customStatement(
          'CREATE TRIGGER refuse BEFORE DELETE ON custom_unit '
          "BEGIN SELECT RAISE(ABORT, 'refused'); END",
        ),
      );
      await tester.tap(find.byTooltip('Delete blue pill'));
      await tester.pumpAndSettle();
      await confirm(tester);
      expect(
        find.text('The unit could not be deleted. Nothing was changed.'),
        findsOneWidget,
      );
      expect(await storedUnits(tester, db), hasLength(1));
    });

    appTest('when the use cannot be read, none can be deleted', (tester) async {
      await add(tester);
      await openUnits(
        tester,
        db,
        overrides: [
          usedCustomUnitsProvider.overrideWith(
            (ref) => Stream.error(const JournalStorageException('Test')),
          ),
        ],
      );
      expect(find.byTooltip('Archive blue pill'), findsOneWidget);
      expect(find.byTooltip('Delete blue pill'), findsNothing);
      expect(
        find.textContaining('It could not be read which units your doses use'),
        findsOneWidget,
      );
    });

    appTest('both buttons fit a narrow phone with text at 200 %', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await add(tester);
      await openUnits(
        tester,
        db,
        locale: const Locale('es', 'ES'),
        textScale: 2,
      );
      expect(find.byTooltip('Archivar blue pill'), findsOneWidget);
      await tester.tap(find.byTooltip('Eliminar blue pill'));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar blue pill?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    appTest('an own substance can be deleted once its only unit is', (
      tester,
    ) async {
      final kanna = (await tester.runAsync(
        () => repository(db).createSubstance(name: 'Kanna', units: 'g'),
      ))!;
      await tester.runAsync(
        () => repository(db).createUnit(
          substanceRef: kanna.id,
          baseUnit: 'g',
          name: 'capsule',
          unit: 'capsule',
        ),
      );
      Future<void> tab(String name) async {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(name),
          ),
        );
        await tester.pumpAndSettle();
      }

      await openUnits(tester, db);
      await tab('Substances');
      await tester.tap(find.widgetWithText(ListTile, 'Kanna'));
      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsNothing);

      await tab('Settings');
      await tester.tap(find.byTooltip('Delete capsule'));
      await tester.pumpAndSettle();
      await confirm(tester);
      expect(await storedUnits(tester, db), isEmpty);

      // The message of the delete covers the button until it goes.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tab('Substances');
      await tester.ensureVisible(find.text('Delete'));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await confirm(tester);
      final left = await tester.runAsync(
        () => db.select(db.customSubstances).get(),
      );
      expect(left, isEmpty);
    });
  });

  appTest('archives a unit in use and restores it', (tester) async {
    final unit = (await tester.runAsync(
      () => repository(db).createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 100,
      ),
    ))!;
    await tester.runAsync(() async {
      await insertRawExperience(db, '019ad2a0-0000-7000-8000-0000000000e1');
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000001',
        experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
        substanceRef: 'MDMA',
      );
      await db.customStatement(
        "UPDATE ingestion SET custom_unit_id = '${unit.id}'",
      );
    });
    await openUnits(tester, db);
    expect(find.text('1 pill = 100 mg'), findsOneWidget);

    await tester.tap(find.byTooltip('Archive blue pill'));
    await tester.pumpAndSettle();
    expect(find.text('blue pill archived.'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);
    expect(
      find.text('Archived: not offered for new ingestions.'),
      findsOneWidget,
    );
    final stored = (await storedUnits(tester, db)).single;
    expect(stored.archived, isTrue);
    expect(stored.dosePerUnit, 100);

    await tester.tap(find.byTooltip('Restore blue pill'));
    await tester.pumpAndSettle();
    expect((await storedUnits(tester, db)).single.archived, isFalse);
    expect(find.text('Archived'), findsNothing);
  });

  appTest('reports units it could not read, and unknown substances', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await db
          .into(db.customUnits)
          .insert(
            CustomUnitsCompanion.insert(
              // Uppercase: not canonical, so the read skips it (ADR 0026).
              id: '019AD2A0-0000-7000-8000-0000000000EE',
              substanceRef: 'MDMA',
              name: 'x',
              unit: 'x',
              createdAt: 0,
            ),
          );
      // A unit whose custom substance is gone, as an import could leave it.
      await db
          .into(db.customUnits)
          .insert(
            CustomUnitsCompanion.insert(
              id: '019ad2a0-0000-7000-8000-0000000000a1',
              substanceRef: '019ad2a0-0000-7000-8000-0000000000bb',
              name: 'orphan',
              unit: 'cap',
              createdAt: 0,
            ),
          );
    });
    await openUnits(tester, db);
    expect(
      find.text('1 unit could not be read and is not shown.'),
      findsOneWidget,
    );
    expect(find.text('Unknown custom substance'), findsOneWidget);
    expect(find.text('orphan'), findsOneWidget);
    // Archiving it would fail: its substance is not stored.
    expect(find.byTooltip('Archive orphan'), findsNothing);
    expect(
      find.textContaining('Its custom substance is missing'),
      findsOneWidget,
    );

    // No dose uses it: it can go, although its substance is missing.
    await tester.tap(find.byTooltip('Delete orphan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('orphan'), findsNothing);
    expect(find.text('orphan deleted.'), findsOneWidget);
  });

  appTest('an imported dose per unit outside the range is shown in plain '
      'digits, like every dose', (tester) async {
    await tester.runAsync(
      () => db
          .into(db.customUnits)
          .insert(
            CustomUnitsCompanion.insert(
              id: '019ad2a0-0000-7000-8000-0000000000a2',
              substanceRef: 'MDMA',
              name: 'speck',
              unit: 'speck',
              dosePerUnit: const Value(1e-20),
              createdAt: 0,
            ),
          ),
    );
    await openUnits(tester, db);
    expect(find.textContaining('0.00000000000000000001'), findsOneWidget);
    expect(find.textContaining('e-20'), findsNothing);
  });

  appTest('a failed archive is reported and changes nothing', (tester) async {
    await tester.runAsync(
      () => repository(db)
          .createUnit(substanceRef: 'MDMA', name: 'blue pill', unit: 'pill'),
    );
    await openUnits(tester, db);
    await tester.runAsync(
      () => db.customStatement(
        'CREATE TRIGGER refuse BEFORE UPDATE ON custom_unit '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      ),
    );
    await tester.tap(find.byTooltip('Archive blue pill'));
    await tester.pumpAndSettle();
    expect(
      find.text('The unit could not be changed. Nothing was saved.'),
      findsOneWidget,
    );
    expect((await storedUnits(tester, db)).single.archived, isFalse);
  });

  appTest('shows a stored dose as typed, never with binary noise', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await repository(db).createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 150.2,
      );
      await repository(db).createUnit(
        substanceRef: 'MDMA',
        name: 'tab',
        unit: 'tab',
        dosePerUnit: 8.03,
      );
    });
    await openUnits(tester, db);
    expect(find.text('1 pill = 150.2 mg'), findsOneWidget);
    expect(find.text('1 tab = 8.03 mg'), findsOneWidget);
  });

  appTest('types 150.2 and stores exactly 150.2', (tester) async {
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Name'), 'pill');
    await tester.enterText(field('Unit'), 'pill');
    await tester.enterText(field('Dose of one unit'), '150.2');
    await save(tester);
    expect((await storedUnits(tester, db)).single.dosePerUnit, 150.2);
    expect(find.text('1 pill = 150.2 mg'), findsOneWidget);
  });

  appTest('refuses more digits than can be stored, and odd sizes', (
    tester,
  ) async {
    await openUnits(tester, db);
    await openForm(tester);
    await tester.enterText(field('Dose of one unit'), '1.234567890123456');
    await tester.pumpAndSettle();
    expect(find.textContaining('15 significant digits'), findsOneWidget);
    await tester.enterText(field('Dose of one unit'), '2000000');
    await tester.pumpAndSettle();
    expect(find.text('Enter a dose from 0.000001 to 1000000.'), findsOneWidget);
  });

  appTest('refuses a substance whose routes use different units', (
    tester,
  ) async {
    await openUnitsWith(tester, db, mixedDataset());
    await openForm(tester);
    await pickSubstance(tester, 'Mixed');
    expect(find.textContaining('different dose units'), findsOneWidget);
    await tester.enterText(field('Name'), 'pill');
    await tester.enterText(field('Unit'), 'pill');
    await tester.enterText(field('Dose of one unit'), '1');
    await save(tester);
    expect(await storedUnits(tester, db), isEmpty);
  });

  appTest('refuses a substance without dose data', (tester) async {
    await openUnits(tester, db);
    await openForm(tester);
    await pickSubstance(tester, 'Ketamine');
    expect(find.textContaining('has no dose data'), findsOneWidget);
    await tester.enterText(field('Name'), 'bump');
    await tester.enterText(field('Unit'), 'bump');
    await save(tester);
    expect(await storedUnits(tester, db), isEmpty);
  });

  appTest('says in Spanish which unit was archived', (tester) async {
    await tester.runAsync(
      () => repository(db)
          .createUnit(substanceRef: 'MDMA', name: 'pastilla', unit: 'pastilla'),
    );
    await openUnits(tester, db, locale: const Locale('es', 'ES'));
    await tester.tap(find.byTooltip('Archivar pastilla'));
    await tester.pumpAndSettle();
    expect(find.text('Unidad pastilla archivada.'), findsOneWidget);
  });
}

/// [screenDataset] plus a substance whose oral doses are in mg and whose
/// sublingual doses are in µg.
SubstanceDataset mixedDataset() => SubstanceDataset(
  schemaVersion: screenDataset.schemaVersion,
  datasetVersion: screenDataset.datasetVersion,
  attribution: screenDataset.attribution,
  categories: screenDataset.categories,
  interactionGroups: screenDataset.interactionGroups,
  crossToleranceGroups: screenDataset.crossToleranceGroups,
  substances: [
    ...screenDataset.substances,
    const Substance(
      name: 'Mixed',
      aliases: [],
      url: 'https://psychonautwiki.org/wiki/Mixed',
      categories: [],
      classes: SubstanceClasses(psychoactive: [], chemical: []),
      roas: [
        Roa(
          route: AdministrationRoute.oral,
          dose: Dose(units: 'mg', commonMin: 1),
        ),
        Roa(
          route: AdministrationRoute.sublingual,
          dose: Dose(units: 'µg', commonMin: 100),
        ),
      ],
      crossTolerances: [],
      interactions: Interactions(dangerous: [], unsafe: [], uncertain: []),
      toxicities: [],
    ),
  ],
);

Future<void> openUnitsWith(
  WidgetTester tester,
  AppDatabase db,
  SubstanceDataset dataset,
) async {
  await pumpAppWithDatabase(tester, db: db, dataset: dataset);
  GoRouter.of(tester.element(find.byType(NavigationBar)))
      .go('/settings/custom-units');
  await tester.pumpAndSettle();
}
