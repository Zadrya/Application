// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../pump_app.dart';
import '../data/journal_test_support.dart';
import 'log_test_support.dart';

/// [logDataset] with Lithium, which is no catalog substance, in the list of
/// MDMA's dangerous interactions.
final SubstanceDataset lithiumDataset = SubstanceDataset(
  schemaVersion: logDataset.schemaVersion,
  datasetVersion: logDataset.datasetVersion,
  attribution: const [],
  categories: const [],
  interactionGroups: const [],
  crossToleranceGroups: const [],
  substances: const [
    Substance(
      name: 'MDMA',
      aliases: [],
      url: 'https://psychonautwiki.org/wiki/MDMA',
      categories: [],
      classes: SubstanceClasses(psychoactive: [], chemical: []),
      roas: [],
      crossTolerances: [],
      interactions: Interactions(
        dangerous: [OtherTarget('Lithium')],
        unsafe: [],
        uncertain: [],
      ),
      toxicities: [],
    ),
  ],
);

/// Opens the picker of the logging form and searches for [query].
Future<void> searchFor(
  WidgetTester tester,
  AppDatabase db,
  String query, {
  SubstanceDataset? dataset,
  List<Override> overrides = const [],
}) async {
  await pumpApp(
    tester,
    dataset: dataset ?? logDataset,
    overrides: [...logOverrides(db), ...overrides],
  );
  await tester.tap(find.byTooltip('Log ingestion'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Choose a substance'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(field(label), text);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> logDose(WidgetTester tester, String dose) async {
  await type(tester, 'Dose', dose);
  final save = find.widgetWithText(FilledButton, 'Save');
  await tester.scrollUntilVisible(
    save,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<List<CustomSubstanceRow>> own(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.customSubstances).get()))!;

  Future<void> addOwn(WidgetTester tester, String name) => tester.runAsync(
    () => CustomSubstanceRepository(
      db,
      clock: FixedClock(logNow),
    ).createSubstance(name: name, units: 'ml'),
  );

  void ownTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        // Tall enough for the whole form.
        tester.view
          ..physicalSize = const Size(800, 2400)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await body(tester);
        await closeApp(tester);
      });

  group('while the logging form is open', () {
    Future<void> openWithDose(WidgetTester tester) async {
      await addOwn(tester, 'Kanna');
      await searchFor(tester, db, 'Kanna');
      await tester.tap(find.widgetWithText(ListTile, 'Kanna'));
      await tester.pumpAndSettle();
      await chooseRoute(tester, 'Oral');
      await type(tester, 'Dose', '5');
    }

    CustomSubstanceRepository repository() =>
        CustomSubstanceRepository(db, clock: FixedClock(logNow));

    ownTest('a changed unit leaves a typed dose in its own', (tester) async {
      await openWithDose(tester);
      await tester.runAsync(() async {
        final id = (await db.select(db.customSubstances).get()).single.id;
        await repository().updateSubstance(
          CustomSubstance(id: id, name: 'Kanna', units: 'drops'),
        );
      });
      await tester.pumpAndSettle();
      await logDose(tester, '5');

      final row = (await tester.runAsync(() => db.select(db.ingestions).get()))!
          .single;
      expect((row.dose, row.units), (5, 'ml'));
    });

    ownTest('one deleted meanwhile is told, and nothing is logged', (
      tester,
    ) async {
      await openWithDose(tester);
      await tester.runAsync(() async {
        final id = (await db.select(db.customSubstances).get()).single.id;
        await repository().deleteSubstance(id);
      });
      await tester.pumpAndSettle();
      await logDose(tester, '5');

      expect(
        find.text('That substance no longer exists. Choose another one.'),
        findsOneWidget,
      );
      expect(
        await tester.runAsync(() => db.select(db.ingestions).get()),
        isEmpty,
      );
    });
  });

  ownTest('a search adds its text also next to matches, and logging goes on '
      'with it', (tester) async {
    await searchFor(tester, db, ' ca ');
    expect(find.text('Cannabis'), findsOneWidget);

    await tapText(tester, 'Add "ca" as your own substance');
    expect(
      tester.widget<TextField>(field('Name')).controller!.text,
      'ca',
      reason: 'the search is the name at first',
    );
    expect(find.textContaining('No data does not mean safe.'), findsOneWidget);
    await type(tester, 'Name', '  Kanna  extract ');
    await type(tester, 'Unit', 'ml');
    await type(tester, 'Description (optional)', 'From the garden');
    await tapText(tester, 'Save');

    expect(find.byType(SubstancePickerScreen), findsNothing);
    expect(find.byType(LogIngestionScreen), findsOneWidget);
    expect(find.text('Kanna extract'), findsOneWidget);
    await chooseRoute(tester, 'Oral');
    await type(tester, 'Dose', '5');
    expect(find.textContaining('does not mean it is safe'), findsOneWidget);
    await logDose(tester, '5');

    final substance = (await own(tester)).single;
    expect(substance.name, 'Kanna extract');
    expect(substance.units, 'ml');
    expect(substance.description, 'From the garden');
    final logged = (await tester.runAsync(
      () => db.select(db.ingestions).get(),
    ))!.single;
    expect(logged.substanceRef, substance.id);
    expect(logged.units, 'ml');
    expect(logged.dose, 5);
  });

  ownTest('one just added is checked by its name before the list has it', (
    tester,
  ) async {
    await tester.runAsync(
      () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: 'MDMA',
          route: const DatasetRoute(AdministrationRoute.oral),
          units: 'mg',
          startAt: logNow.subtract(const Duration(hours: 1)),
          zoneId: 'Europe/Madrid',
        ),
      ),
    );
    await searchFor(
      tester,
      db,
      'Lithium',
      dataset: lithiumDataset,
      overrides: [
        // A list that never hears of the new one.
        customSubstancesProvider.overrideWithValue(
          AsyncData(JournalRead(const [])),
        ),
      ],
    );
    await tapText(tester, 'Add "Lithium" as your own substance');
    await type(tester, 'Unit', 'mg');
    await tapText(tester, 'Save');
    await chooseRoute(tester, 'Oral');
    await logDose(tester, '300');

    expect(find.byType(InteractionWarningScreen), findsOneWidget);
    expect(find.textContaining('Dangerous'), findsWidgets);
  });

  ownTest('one whose unit changes while the form is open is logged in the new '
      'unit', (tester) async {
    await addOwn(tester, 'Kanna');
    await searchFor(tester, db, 'Kanna');
    // Before Cannabis, a typo away.
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final repository = CustomSubstanceRepository(
        db,
        clock: FixedClock(logNow),
      );
      final kanna = (await repository.watchSubstances().first).items.single;
      await repository.updateSubstance(
        CustomSubstance(id: kanna.id, name: 'Channa', units: 'drops'),
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('Channa'), findsOneWidget);
    await chooseRoute(tester, 'Oral');
    await logDose(tester, '5');

    final logged = (await tester.runAsync(
      () => db.select(db.ingestions).get(),
    ))!.single;
    expect(logged.units, 'drops');
  });

  ownTest('a catalog name is told, and the catalog substance offered', (
    tester,
  ) async {
    await searchFor(tester, db, 'MOLLY');
    await tapText(tester, 'Add "MOLLY" as your own substance');

    expect(
      find.textContaining('The catalog has this name: MDMA.'),
      findsOneWidget,
    );
    expect(find.text('Save my own anyway'), findsOneWidget);
    await tapText(tester, 'Use MDMA from the catalog');

    expect(find.byType(OwnSubstanceForm), findsNothing);
    expect(find.byType(SubstancePickerScreen), findsNothing);
    expect(find.text('MDMA'), findsOneWidget);
    await chooseRoute(tester, 'Oral');
    expect(find.text('from 75 mg'), findsOneWidget);
    expect(await own(tester), isEmpty);
  });

  ownTest('a catalog name can be saved all the same', (tester) async {
    await searchFor(tester, db, 'Molly');
    await tapText(tester, 'Add "Molly" as your own substance');
    await type(tester, 'Unit', 'pills');
    await tapText(tester, 'Save my own anyway');

    expect((await own(tester)).single.name, 'Molly');
    expect(find.byType(LogIngestionScreen), findsOneWidget);
  });

  ownTest('a name the user already has is refused, and that one offered', (
    tester,
  ) async {
    await addOwn(tester, 'Valériane');
    await searchFor(tester, db, 'VALERIANE');
    await tapText(tester, 'Add "VALERIANE" as your own substance');
    await type(tester, 'Unit', 'mg');

    expect(
      find.textContaining('You already have a substance called Valériane.'),
      findsOneWidget,
    );
    await tapText(tester, 'Save');
    expect(find.byType(OwnSubstanceForm), findsOneWidget);
    expect(await own(tester), hasLength(1));

    await tapText(tester, 'Use Valériane');
    expect(find.byType(LogIngestionScreen), findsOneWidget);
    expect(find.text('Valériane'), findsOneWidget);
    expect(await own(tester), hasLength(1));
  });

  ownTest('blank and long texts are refused, and say why', (tester) async {
    await searchFor(tester, db, '');
    await tapText(tester, 'Add your own substance');
    expect(find.text('Enter a name.'), findsNothing);
    await type(tester, 'Name', '\u200b ');
    await tapText(tester, 'Save');

    expect(find.text('Enter a name.'), findsOneWidget);
    expect(find.text('Enter a unit.'), findsOneWidget);

    await type(tester, 'Name', 'a' * 61);
    await type(tester, 'Unit', 'b' * 21);
    await type(tester, 'Description (optional)', 'c' * 1001);
    expect(find.text('At most 60 characters.'), findsOneWidget);
    expect(find.text('At most 20 characters.'), findsOneWidget);
    expect(find.text('At most 1,000 characters.'), findsNothing);
    expect(find.text('At most 1000 characters.'), findsOneWidget);
    await tapText(tester, 'Save');
    expect(await own(tester), isEmpty);
  });

  ownTest('a failure to save keeps the form open and says so', (tester) async {
    await searchFor(tester, db, 'Kanna');
    await tapText(tester, 'Add "Kanna" as your own substance');
    await type(tester, 'Unit', 'mg');
    await tester.runAsync(
      () => db.customStatement(
        'CREATE TRIGGER refuse BEFORE INSERT ON custom_substance '
        "BEGIN SELECT RAISE(ABORT, 'no'); END",
      ),
    );
    await tapText(tester, 'Save');

    expect(
      find.text('The substance could not be saved. Nothing was changed.'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(field('Name')).controller!.text, 'Kanna');
  });

  ownTest('nothing can be saved while the own ones cannot be read', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      dataset: logDataset,
      overrides: [
        ...logOverrides(db),
        customSubstancesProvider.overrideWithValue(
          const AsyncError(JournalStorageException('X'), StackTrace.empty),
        ),
      ],
    );
    unawaited(addOwnSubstance(tester.element(find.byType(AppShell)), 'Kanna'));
    await tester.pumpAndSettle();

    expect(find.text('Your own substances could not be read.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );
  });

  ownTest('a long search does not cut what the button does', (tester) async {
    await searchFor(tester, db, 'x' * 70);
    expect(
      find.text('Add "${'x' * 29}\u2026" as your own substance'),
      findsOneWidget,
    );
  });
}
