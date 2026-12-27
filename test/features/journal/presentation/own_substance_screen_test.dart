// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/features/journal/presentation/own_substance_screen.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/features/substances/presentation/substance_screen.dart';
import 'package:zadrya/features/substances/presentation/substances_screen.dart';

import '../../../pump_app.dart';
import '../data/journal_test_support.dart';
import 'log_test_support.dart';
import 'own_substance_form_test.dart' show lithiumDataset;

Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

List<String> listed(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(
      of: find.byType(SubstancesScreen),
      matching: find.byType(ListTile),
    ),
  ))
    (tile.title! as Text).data!,
];

void main() {
  late AppDatabase db;
  late CustomSubstanceRepository repository;

  setUp(() {
    db = openTestDatabase();
    repository = CustomSubstanceRepository(db, clock: FixedClock(logNow));
  });
  tearDown(() => db.close());

  Future<CustomSubstance> add(
    WidgetTester tester,
    String name, {
    String units = 'ml',
    String description = '',
  }) async => (await tester.runAsync(
    () => repository.createSubstance(
      name: name,
      units: units,
      description: description,
    ),
  ))!;

  Future<void> log(WidgetTester tester, CustomSubstance substance) =>
      tester.runAsync(
        () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
          IngestionDraft(
            substanceRef: substance.id,
            route: const DatasetRoute(AdministrationRoute.oral),
            units: substance.units,
            dose: 5,
            startAt: logNow,
            zoneId: 'Europe/Madrid',
          ),
        ),
      );

  Future<List<CustomSubstanceRow>> stored(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.customSubstances).get()))!;

  /// Opens the Substances tab, or the page of [id] over it.
  Future<void> open(
    WidgetTester tester, {
    String? id,
    SubstanceDataset? dataset,
    List<Override> overrides = const [],
  }) async {
    await pumpApp(
      tester,
      dataset: dataset ?? logDataset,
      overrides: [...logOverrides(db), ...overrides],
    );
    GoRouter.of(tester.element(find.byType(NavigationBar)))
        .go(id == null ? '/substances' : '/substances/own/$id');
    await tester.pumpAndSettle();
  }

  void ownTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        tester.view
          ..physicalSize = const Size(800, 2400)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await body(tester);
        await closeApp(tester);
      });

  group('the Substances tab', () {
    ownTest('lists them above the catalog, finds them with a typo, and leaves '
        'them out of a class', (tester) async {
      await add(tester, 'Valériane');
      await open(tester);

      expect(listed(tester).take(2), ['Valériane', 'Caffeine']);
      expect(find.text('Your own, no data'), findsOneWidget);
      expect(find.text('6 substances'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'valreiane');
      await tester.pumpAndSettle();
      expect(listed(tester), ['Valériane']);
      expect(find.text('1 substance'), findsOneWidget);

      await tapText(tester, 'Valériane');
      expect(find.byType(OwnSubstanceScreen), findsOneWidget);
    });

    ownTest('a full name of the catalog is above them, and near ones go', (
      tester,
    ) async {
      await add(tester, 'MDNA');
      await add(tester, 'MDMA blend');
      await open(tester);
      await tester.enterText(find.byType(TextField), 'mdma');
      await tester.pumpAndSettle();

      expect(listed(tester), ['MDMA', 'MDMA blend']);
      expect(find.text('2 substances'), findsOneWidget);
      await tapText(tester, 'MDMA');
      expect(find.byType(SubstanceScreen), findsOneWidget);
    });

    ownTest('a class leaves them out', (tester) async {
      await add(tester, 'Valerian');
      await pumpApp(tester, overrides: logOverrides(db));
      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/substances');
      await tester.pumpAndSettle();
      expect(listed(tester), contains('Valerian'));

      await tester.tap(find.widgetWithText(ChoiceChip, 'Stimulant'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['Caffeine', 'MDMA']);
    });

    ownTest('adds one, and opens its page', (tester) async {
      await open(tester);
      await tapText(tester, 'Add your own substance');
      await tester.enterText(field('Name'), 'Kanna');
      await tester.enterText(field('Unit'), 'mg');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');

      expect(find.byType(OwnSubstanceForm), findsNothing);
      expect(find.byType(OwnSubstanceScreen), findsOneWidget);
      expect(
        find.text('Your own substance. Doses are counted in mg.'),
        findsOneWidget,
      );
      expect(find.text('No description.'), findsOneWidget);
    });

    ownTest('opens the page of the catalog substance taken instead', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'molly');
      await tester.pumpAndSettle();
      await tapText(tester, 'Add "molly" as your own substance');
      await tapText(tester, 'Use MDMA from the catalog');

      expect(find.byType(SubstanceScreen), findsOneWidget);
      expect(await stored(tester), isEmpty);
    });

    ownTest('says when they cannot be read, and when one is left out', (
      tester,
    ) async {
      await add(tester, 'Kanna');
      await tester.runAsync(
        () => db.customStatement(
          "UPDATE custom_substance SET name = '\u00a0' WHERE name = 'Kanna'",
        ),
      );
      await open(tester);
      expect(
        find.textContaining('1 of your own substances could not be read'),
        findsOneWidget,
      );
      await closeApp(tester);

      await pumpApp(
        tester,
        overrides: [
          ...logOverrides(db),
          customSubstancesProvider.overrideWithValue(
            const AsyncError(JournalStorageException('X'), StackTrace.empty),
          ),
        ],
      );
      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/substances');
      await tester.pumpAndSettle();
      expect(
        find.text('Your own substances could not be read.'),
        findsOneWidget,
      );
      expect(listed(tester), isNotEmpty);
    });
  });

  group('the page', () {
    ownTest('says that there is no data, never that it is safe', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna', description: 'From\nthe garden');
      await open(tester, id: kanna.id);

      expect(find.text('From\nthe garden'), findsOneWidget);
      expect(
        find.textContaining('No data does not mean safe.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('No substance of the catalog lists it'),
        findsOneWidget,
      );
    });

    ownTest('names the substances that list it', (tester) async {
      final lithium = await add(tester, 'lithium');
      await open(tester, id: lithium.id, dataset: lithiumDataset);

      expect(find.text('Dangerous'), findsOneWidget);
      expect(find.text('With MDMA'), findsOneWidget);
      expect(find.textContaining('No substance of the catalog'), findsNothing);
    });

    ownTest('says which catalog substance it is checked as', (tester) async {
      final molly = await add(tester, 'molly');
      await open(tester, id: molly.id);

      expect(
        find.textContaining("one of the catalog's names for MDMA"),
        findsOneWidget,
      );
      await tapText(tester, 'Open MDMA');
      expect(find.byType(SubstanceScreen), findsOneWidget);
    });

    ownTest('one that nothing uses changes its unit, and is deleted', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna');
      await open(tester, id: kanna.id);
      await tapText(tester, 'Edit');
      // Only the case changes: its own name is not taken by itself.
      await tester.enterText(field('Name'), 'KANNA');
      await tester.enterText(field('Unit'), 'mg');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');
      final row = (await stored(tester)).single;
      expect((row.name, row.units), ('KANNA', 'mg'));

      await tapText(tester, 'Delete');
      expect(find.text('Delete KANNA?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(await stored(tester), hasLength(1));

      await tapText(tester, 'Delete');
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(await stored(tester), isEmpty);
      expect(find.byType(OwnSubstanceScreen), findsNothing);
    });

    ownTest('one in use keeps its unit and says why, and is renamed', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna');
      await log(tester, kanna);
      await open(tester, id: kanna.id);

      expect(
        find.text('Used by 1 ingestion and no custom units.'),
        findsOneWidget,
      );
      expect(find.textContaining('It cannot be deleted while'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);

      await tapText(tester, 'Edit');
      expect(tester.widget<TextField>(field('Unit')).enabled, isFalse);
      expect(
        find.textContaining('The unit cannot change while doses'),
        findsOneWidget,
      );
      await tester.enterText(field('Name'), 'Channa');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');

      final row = (await stored(tester)).single;
      expect((row.name, row.units), ('Channa', 'ml'));
      expect(find.text('Channa'), findsOneWidget);
    });

    ownTest('one with only an archived custom unit keeps its unit too', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna', units: 'mg');
      await tester.runAsync(() async {
        final pill = await repository.createUnit(
          substanceRef: kanna.id,
          baseUnit: 'mg',
          name: 'blue pill',
          unit: 'pill',
          dosePerUnit: 100,
        );
        await repository.updateUnit(
          CustomUnit(
            id: pill.id,
            substanceRef: pill.substanceRef,
            name: pill.name,
            unit: pill.unit,
            dosePerUnit: pill.dosePerUnit,
            isEstimate: pill.isEstimate,
            archived: true,
            createdAt: pill.createdAt,
          ),
        );
      });
      await open(tester, id: kanna.id);

      expect(
        find.text('Used by no ingestions and 1 custom unit.'),
        findsOneWidget,
      );
      expect(find.text('Delete'), findsNothing);
      await tapText(tester, 'Edit');
      expect(tester.widget<TextField>(field('Unit')).enabled, isFalse);
      expect(
        find.textContaining('doses or custom units use this substance'),
        findsOneWidget,
      );
    });

    ownTest('a dose logged while the form is open keeps the unit', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna');
      await open(tester, id: kanna.id);
      await tapText(tester, 'Edit');
      await tester.enterText(field('Unit'), 'mg');
      await tester.pumpAndSettle();
      await log(tester, kanna);
      await tapText(tester, 'Save');

      expect(find.byType(OwnSubstanceForm), findsOneWidget);
      expect(
        find.textContaining('The unit cannot change while doses'),
        findsWidgets,
      );
      expect((await stored(tester)).single.units, 'ml');
    });

    ownTest('a number is no unit', (tester) async {
      await open(tester);
      await tapText(tester, 'Add your own substance');
      await tester.enterText(field('Name'), 'Kanna');
      await tester.enterText(field('Unit'), '100 mg');
      await tester.pumpAndSettle();
      expect(find.textContaining('Enter only the unit'), findsOneWidget);
      await tapText(tester, 'Save');
      expect(await stored(tester), isEmpty);

      for (final label in ['Name', 'Unit']) {
        expect(tester.widget<TextField>(field(label)).autocorrect, isFalse);
      }
      await tester.enterText(field('Unit'), 'mg');
      await tester.pumpAndSettle();
      expect(find.textContaining('Enter only the unit'), findsNothing);
      await tapText(tester, 'Save');
      expect((await stored(tester)).single.units, 'mg');
    });

    ownTest('editing cannot take the name of another one', (tester) async {
      await add(tester, 'Kava');
      final kanna = await add(tester, 'Kanna');
      await open(tester, id: kanna.id);
      await tapText(tester, 'Edit');
      await tester.enterText(field('Name'), 'KAVA');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');

      expect(
        find.textContaining('You already have a substance called Kava.'),
        findsOneWidget,
      );
      expect(find.text('Use Kava'), findsNothing);
      expect(
        (await stored(tester)).map((s) => s.name),
        unorderedEquals(['Kava', 'Kanna']),
      );
    });

    ownTest('its color can be chosen, and goes with it', (tester) async {
      final kanna = await add(tester, 'Kanna');
      await open(tester, id: kanna.id);
      await tester.tap(find.byType(SubstanceColorTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.pumpAndSettle();

      Future<List<SubstanceColorRow>> colors() async =>
          (await tester.runAsync(() => db.select(db.substanceColors).get()))!;
      final color = (await colors()).single;
      expect(color.substanceRef, kanna.id);
      expect(color.colorArgb, SubstanceFamily.values.first.colors.first.argb);

      await tapText(tester, 'Delete');
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(await colors(), isEmpty);
    });

    ownTest('a dose logged while Delete asks keeps it, and says why', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna');
      await open(tester, id: kanna.id);
      await tapText(tester, 'Delete');
      await log(tester, kanna);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('It cannot be deleted while'),
        ),
        findsOneWidget,
      );
      expect(await stored(tester), hasLength(1));
      expect(find.byType(OwnSubstanceScreen), findsOneWidget);
    });

    ownTest('when nobody can tell whether it is used, it says so and does not '
        'offer to delete it', (tester) async {
      final kanna = await add(tester, 'Kanna');
      await open(
        tester,
        id: kanna.id,
        overrides: [
          customSubstanceUseProvider(kanna.id).overrideWith(
            (ref) => Stream.error(const JournalStorageException('Test')),
          ),
        ],
      );
      expect(
        find.textContaining('It could not be read whether anything uses'),
        findsOneWidget,
      );
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Edit'), findsOneWidget);
    });

    ownTest('a second tap on the tab keeps the open form and its text', (
      tester,
    ) async {
      Future<void> tapTab() async {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Substances'),
          ),
        );
        await tester.pumpAndSettle();
      }

      await add(tester, 'Kanna');
      await open(tester);
      await tapText(tester, 'Add your own substance');
      await tester.enterText(field('Name'), 'Channa');
      await tapTab();
      expect(find.byType(OwnSubstanceForm), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Channa'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Editing one, over its page.
      await tapText(tester, 'Kanna');
      await tapText(tester, 'Edit');
      await tester.enterText(field('Name'), 'Channa');
      await tapTab();
      expect(find.byType(OwnSubstanceForm), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Channa'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Nothing is typed on the page itself, so the tab leaves it.
      expect(find.byType(OwnSubstanceScreen), findsOneWidget);
      await tapTab();
      expect(find.byType(OwnSubstanceScreen), findsNothing);
      expect(find.byType(SubstancesScreen), findsOneWidget);
    });

    ownTest('Back closes the form without saving, and then the page', (
      tester,
    ) async {
      final kanna = await add(tester, 'Kanna');
      await open(tester);
      await tapText(tester, 'Kanna');
      await tapText(tester, 'Edit');
      await tester.enterText(field('Name'), 'Channa');
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OwnSubstanceForm), findsNothing);
      expect(find.byType(OwnSubstanceScreen), findsOneWidget);
      expect((await stored(tester)).single.name, kanna.name);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OwnSubstanceScreen), findsNothing);
      expect(find.byType(SubstancesScreen), findsOneWidget);
    });

    ownTest('of a deleted one says so', (tester) async {
      await open(tester, id: '019ad2a0-0000-7000-8000-0000000000c1');
      expect(find.text('This substance was deleted.'), findsOneWidget);
    });
  });
}
