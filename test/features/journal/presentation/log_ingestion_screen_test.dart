// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

import '../../../pump_app.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../data/journal_test_support.dart';
import 'log_test_support.dart';

/// Opens the logging form from the Journal tab's "+" button.
Future<void> openForm(
  WidgetTester tester,
  AppDatabase db, {
  List<Override> overrides = const [],
  FixedClock? clock,
}) async {
  await pumpApp(
    tester,
    dataset: logDataset,
    overrides: [
      ...overrides,
      ...logOverrides(db, clock: clock),
    ],
  );
  await tester.tap(find.byTooltip('Log ingestion'));
  await tester.pumpAndSettle();
}

/// Picks [query] and, when the form chooses no route, [route].
Future<void> pickSubstance(
  WidgetTester tester,
  String query, {
  String? route = 'Oral',
}) async {
  await tester.tap(find.text('Choose a substance'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
  await tester.tap(find.byType(ListTile).last);
  await tester.pumpAndSettle();
  if (route != null && routeOf(tester) == null) {
    await chooseRoute(tester, route);
  }
}

/// The route chosen in the open form.
IngestionRoute? routeOf(WidgetTester tester) => tester
    .state<FormFieldState<IngestionRoute>>(
      find.byType(DropdownButtonFormField<IngestionRoute>),
    )
    .value;

/// A widget test that closes the app at the end, so that the database's
/// stream queries close inside the test (drift closes them on a timer).
void logTest(String name, Future<void> Function(WidgetTester) body) =>
    testWidgets(name, (tester) async {
      await body(tester);
      await closeApp(tester);
    });

Finder field(String label) => find.widgetWithText(TextField, label);

final Finder stomachField = find.byType(DropdownButtonFormField<String?>);

Finder inStomach(String text) =>
    find.descendant(of: stomachField, matching: find.text(text));

Future<void> pickStomach(WidgetTester tester, String label) async {
  await scrollTo(tester, stomachField);
  await tester.ensureVisible(stomachField);
  await tester.pumpAndSettle();
  await tester.tap(stomachField);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> scrollTo(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

/// Changes the substance of the open form to [query] and, when the form then
/// chooses no route, picks [route].
Future<void> changeSubstance(
  WidgetTester tester,
  String from,
  String query, {
  String? route = 'Oral',
}) async {
  final tile = find.widgetWithText(ListTile, from);
  await tester.tap(tile.first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
  await tester.tap(find.byType(ListTile).last);
  await tester.pumpAndSettle();
  if (route != null && routeOf(tester) == null) {
    await chooseRoute(tester, route);
  }
}

/// Picks [unit] in the open form.
Future<void> changeUnit(WidgetTester tester, String unit) async {
  await tester.tap(find.byType(DropdownButtonFormField<Object>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(unit).last);
  await tester.pumpAndSettle();
}

Object? unitOf(WidgetTester tester) => tester
    .state<FormFieldState<Object>>(find.byType(DropdownButtonFormField<Object>))
    .value;

Finder notOffered(String unit) => find.text(
  'The unit used until now ($unit) is not offered. Check the number and '
  'choose a unit before you save.',
);

Future<void> expectNoUnitNorSave(WidgetTester tester, String unit) async {
  expect(unitOf(tester), isNull);
  expect(find.textContaining('Dose class'), findsNothing);
  expect(notOffered(unit), findsOneWidget);
  final save = find.widgetWithText(FilledButton, 'Save');
  await scrollTo(tester, save);
  expect(tester.widget<FilledButton>(save).onPressed, isNull);
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
  await tester.pumpAndSettle();
}

Future<void> tapSave(WidgetTester tester) async {
  final save = find.widgetWithText(FilledButton, 'Save');
  await scrollTo(tester, save);
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

/// Logs [substance] directly through the repository, [ago] before
/// [logNow].
Future<void> seed(
  WidgetTester tester,
  AppDatabase db,
  String substance, {
  Duration ago = const Duration(hours: 1),
  String? consumer,
}) => tester.runAsync(
  () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
    IngestionDraft(
      substanceRef: substance,
      route: const DatasetRoute(AdministrationRoute.oral),
      units: 'mg',
      dose: 10,
      startAt: logNow.subtract(ago),
      zoneId: 'Europe/Madrid',
      consumerName: consumer,
    ),
  ),
);

Future<List<IngestionRow>> stored(WidgetTester tester, AppDatabase db) async =>
    (await tester.runAsync(() => db.select(db.ingestions).get()))!;

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  logTest('the color picked is stored with the dose, as chosen', (
    tester,
  ) async {
    await openForm(tester, db);
    expect(find.byType(SubstanceColorTile, skipOffstage: false), findsNothing);

    Future<void> pickColor(String name) async {
      final tile = find.byType(SubstanceColorTile);
      await scrollTo(tester, tile);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final chip = find.widgetWithText(ChoiceChip, name);
      await tester.scrollUntilVisible(
        chip,
        100,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    await pickSubstance(tester, 'Ketamine');
    await tester.enterText(field('Dose'), '30');
    await changeUnit(tester, 'mg');
    await pickColor('Dark green');
    expect(find.text('Dark green'), findsOne);
    expect(await countRows(db, 'substance_color'), 0);
    await tapSave(tester);
    final color = await db.select(db.substanceColors).getSingle();
    expect(color.substanceRef, 'Ketamine');
    expect(color.colorArgb, SubstanceColor.darkGreen.argb);
  });

  logTest('the stomach fullness is optional and stored as picked', (
    tester,
  ) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Dose'), '100');
    await scrollTo(tester, stomachField);
    expect(inStomach('Not given'), findsOneWidget);
    await pickStomach(tester, 'Very full');
    await tapSave(tester);
    expect((await stored(tester, db)).single.stomach, 'very_full');
  });

  logTest('a stomach fullness nobody gave stays empty', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Dose'), '100');
    await tapSave(tester);
    expect((await stored(tester, db)).single.stomach, isNull);
  });

  logTest('the Journal tab opens the form', (tester) async {
    await openForm(tester, db);

    expect(find.byType(LogIngestionScreen), findsOneWidget);
    expect(find.text('Choose a substance'), findsOneWidget);
  });

  logTest('shows the class and the ranges while typing the dose', (
    tester,
  ) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'molly');

    expect(find.text('MDMA'), findsOneWidget);
    expect(find.text('from 75 mg'), findsOneWidget);
    await tester.enterText(field('Dose'), '120');
    await tester.pumpAndSettle();
    expect(find.text('Dose class: Common'), findsOneWidget);

    await tester.enterText(field('Dose'), '1.2.3');
    await tester.pumpAndSettle();
    expect(find.text('Enter a number, using . for decimals.'), findsOneWidget);
    expect(find.textContaining('Dose class'), findsNothing);

    await tester.enterText(field('Dose'), '1,500');
    await tester.pumpAndSettle();
    expect(
      find.text(
        'This could mean thousands. Write it so it reads only one way, for '
        'example 1.5 or 1500.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Dose class'), findsNothing);

    // The language's own separator too: 1.000 is a thousand to a European
    // habit.
    await tester.enterText(field('Dose'), '1.000');
    await tester.pumpAndSettle();
    expect(find.textContaining('This could mean thousands.'), findsOneWidget);

    await tester.enterText(field('Dose'), '0');
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a number from 0.000001 to 1000000.'),
      findsOneWidget,
    );

    await tester.enterText(field('Dose'), '1234567.12345678901');
    await tester.pumpAndSettle();
    expect(find.text('Use at most 15 significant digits.'), findsOneWidget);

    // A comma that cannot group thousands is a decimal separator.
    await tester.enterText(field('Dose'), '120,5');
    await tester.pumpAndSettle();
    expect(find.text('Dose class: Common'), findsOneWidget);
  });

  logTest('a missing boundary gives a range of classes', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.tap(find.text('Oral'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insufflated').last);
    await tester.pumpAndSettle();

    await tester.enterText(field('Dose'), '30');
    await tester.pumpAndSettle();
    expect(find.text('Dose class: Threshold to Light'), findsOneWidget);
    expect(find.text('no data'), findsNWidgets(3));
  });

  logTest('another substance resets the route', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.tap(find.text('Oral'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insufflated').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('MDMA'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Phenelzine');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).last);
    await tester.pumpAndSettle();
    expect(find.text('Oral'), findsOneWidget);
    expect(find.text('Insufflated'), findsNothing);
  });

  logTest('says so when the substance data cannot be loaded', (tester) async {
    // pumpApp always serves a dataset, so this test builds its own scope.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initializationPortsProvider.overrideWithValue(
            FakeInitializationPorts(FakeDevice.onboarded()),
          ),
          activeDatasetProvider.overrideWith(
            (ref) async => throw const FormatException('damaged'),
          ),
          liveDisplayPortProvider.overrideWithValue(const NoLiveDisplay()),
          surfaceStoreProvider.overrideWithValue(
            FakeSurfaceStore()..presence = WidgetPresence.none,
          ),
          ...logOverrides(db),
        ],
        child: const ZadryaApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Log ingestion'));
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be loaded'), findsOneWidget);
    final choose = find.widgetWithText(ListTile, 'Choose a substance');
    expect(tester.widget<ListTile>(choose).enabled, isFalse);
  });

  logTest('a route without doses is never shown as safe', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'Ketamine');

    await tester.enterText(field('Dose'), '30');
    await changeUnit(tester, 'mg');
    expect(
      find.text(
        'No dose data for this route, so the dose has no class. This does '
        'not mean it is safe.',
      ),
      findsOneWidget,
    );
    expect(find.text('No dose data for this route.'), findsOneWidget);
  });

  logTest('an unknown dose has no class and can be saved', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.tap(find.text('Unknown dose'));
    await tester.pumpAndSettle();

    expect(find.text('Unknown dose: no class.'), findsOneWidget);
    await tapSave(tester);
    final rows = await stored(tester, db);
    expect(rows.single.dose, isNull);
  });

  logTest('saves the ingestion, then undo removes it and its new '
      'experience', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Dose'), '120');
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Starts a new experience'));
    expect(find.text('Starts a new experience'), findsOneWidget);

    await tapSave(tester);
    expect(find.byType(LogIngestionScreen), findsNothing);
    expect(find.text('Ingestion logged'), findsOneWidget);
    final row = (await stored(tester, db)).single;
    expect(row.substanceRef, 'MDMA');
    expect(row.route, 'oral');
    expect(row.dose, 120);
    expect(row.units, 'mg');
    expect(row.startAt, logNow.millisecondsSinceEpoch);
    expect(row.tz, 'Europe/Madrid');
    expect(row.isPlanned, isFalse);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Ingestion removed'), findsOneWidget);
    expect(await stored(tester, db), isEmpty);
    expect(await tester.runAsync(() => countRows(db, 'experience')), 0);
  });

  group('undo that cannot be done says so', () {
    Future<void> deleteRow(WidgetTester tester, String id) => tester.runAsync(
      () => (db.delete(db.ingestions)..where((t) => t.id.equals(id))).go(),
    );

    logTest('the ingestion is already gone', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '120');
      await tapSave(tester);
      await deleteRow(tester, (await stored(tester, db)).single.id);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Already removed: this ingestion is no longer in the journal.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Could not undo'), findsNothing);
    });

    logTest('the journal refuses the delete', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '120');
      await tapSave(tester);
      await tester.runAsync(
        () => db.customStatement(
          'CREATE TRIGGER keep_ingestions BEFORE DELETE ON ingestion '
          "BEGIN SELECT RAISE(ABORT, 'kept'); END",
        ),
      );

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not undo. The ingestion is still logged; open its '
          'experience in the journal to delete it.',
        ),
        findsOneWidget,
      );
      expect(await stored(tester, db), hasLength(1));
    });

    logTest('it would empty an experience this log did not create', (
      tester,
    ) async {
      await seed(tester, db, 'Caffeine');
      final seeded = (await stored(tester, db)).single.id;
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '120');
      await tapSave(tester);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await deleteRow(tester, seeded);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Not undone: removing it would leave its experience empty. Open '
          'the experience in the journal to delete it.',
        ),
        findsOneWidget,
      );
      expect(await stored(tester, db), hasLength(1));
    });
  });

  group('when the custom substances cannot be read nothing is saved', () {
    final broken = customSubstancesProvider.overrideWith(
      (ref) => Stream<JournalRead<CustomSubstance>>.error(StateError('x')),
    );

    Future<Ingestion> storedIngestion(
      WidgetTester tester, {
      bool planned = false,
    }) async => (await tester.runAsync(
      () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: 'MDMA',
          route: const DatasetRoute(AdministrationRoute.oral),
          units: 'mg',
          dose: 100,
          startAt: logNow.subtract(const Duration(hours: 2)),
          endAt: planned ? logNow.subtract(const Duration(hours: 1)) : null,
          zoneId: 'Europe/Madrid',
          isPlanned: planned,
        ),
      ),
    ))!.ingestion;

    Future<void> openMode(WidgetTester tester, LogIngestionScreen form) async {
      await pumpApp(
        tester,
        dataset: logDataset,
        overrides: [broken, ...logOverrides(db)],
      );
      Navigator.of(tester.element(find.byType(NavigationBar)))
          .push(MaterialPageRoute<void>(builder: (_) => form));
      await tester.pumpAndSettle();
    }

    Future<void> expectBlocked(WidgetTester tester) async {
      final notice = find.text(
        'Your custom substances could not be read, so interactions cannot '
        'be checked: a custom substance may be named like a catalog one. '
        'Nothing can be saved until they can be read.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      final save = find.descendant(
        of: find.byType(LogIngestionScreen),
        matching: find.byType(FilledButton),
      );
      await scrollTo(tester, save);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    }

    logTest('when logging', (tester) async {
      await openForm(tester, db, overrides: [broken]);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '120');
      await tester.pumpAndSettle();
      await expectBlocked(tester);
      expect(await stored(tester, db), isEmpty);
    });

    logTest('when editing', (tester) async {
      final ingestion = await storedIngestion(tester);
      await openMode(tester, LogIngestionScreen(editing: ingestion));
      await expectBlocked(tester);
    });

    logTest('when planning a redose', (tester) async {
      final ingestion = await storedIngestion(tester);
      await openMode(tester, LogIngestionScreen(redoseOf: ingestion));
      // A plan starts without a dose: with one, only the read blocks it.
      await tester.enterText(field('Dose'), '50');
      await tester.pumpAndSettle();
      await expectBlocked(tester);
    });

    logTest('when marking a planned time range as taken', (tester) async {
      final ingestion = await storedIngestion(tester, planned: true);
      await openMode(
        tester,
        LogIngestionScreen(editing: ingestion, markingTaken: true),
      );
      await expectBlocked(tester);
    });
  });

  logTest('any failure while saving keeps the form open and says so', (
    tester,
  ) async {
    await openForm(
      tester,
      db,
      overrides: [
        ingestionRepositoryProvider.overrideWithValue(
          IngestionRepository(
            database: db,
            clock: FixedClock(logNow),
            groupingWindow: () async => throw StateError('broken'),
          ),
        ),
      ],
    );
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Dose'), '120');
    await tapSave(tester);

    expect(find.byType(LogIngestionScreen), findsOneWidget);
    final failed = find.text(
      'The ingestion could not be saved. Nothing was logged.',
    );
    await scrollTo(tester, failed);
    expect(failed, findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save');
    await scrollTo(tester, save);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    expect(await stored(tester, db), isEmpty);
  });

  logTest('the undo offer ends after 5 seconds', (tester) async {
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.enterText(field('Dose'), '120');
    await tapSave(tester);

    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(undoDuration);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(await stored(tester, db), hasLength(1));
  });

  logTest('joins the ongoing experience, or a new one when forced', (
    tester,
  ) async {
    await seed(tester, db, 'Caffeine');
    await openForm(tester, db);
    await pickSubstance(tester, 'Ketamine');
    await tester.enterText(field('Dose'), '30');
    await changeUnit(tester, 'mg');

    final joins = find.textContaining('Joins Experience of');
    await scrollTo(tester, joins);
    expect(joins, findsOneWidget);
    await tester.tap(find.text('Automatic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New experience').last);
    await tester.pumpAndSettle();
    expect(find.text('Starts a new experience'), findsOneWidget);

    await tapSave(tester);
    // Ketamine has no interaction data: the warning says so.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final rows = await stored(tester, db);
    expect(rows, hasLength(2));
    expect(rows[0].experienceId, isNot(rows[1].experienceId));
  });

  group('interaction warning', () {
    logTest('a dangerous combination needs explicit confirmation', (
      tester,
    ) async {
      await seed(tester, db, 'Phenelzine');
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tapSave(tester);

      expect(find.byType(InteractionWarningScreen), findsOneWidget);
      expect(find.text('Dangerous'), findsOneWidget);
      expect(
        find.text(
          'MDMA lists MAOIs as dangerous, and Phenelzine is one of them.',
        ),
        findsOneWidget,
      );
      final logAnyway = find.widgetWithText(FilledButton, 'Log anyway');
      expect(tester.widget<FilledButton>(logAnyway).onPressed, isNull);

      await tester.tap(find.text('I understand this combination is dangerous'));
      await tester.pumpAndSettle();
      await tester.tap(logAnyway);
      await tester.pumpAndSettle();
      expect(await stored(tester, db), hasLength(2));
    });

    logTest('going back saves nothing', (tester) async {
      await seed(tester, db, 'Caffeine');
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tapSave(tester);

      expect(find.text('Uncertain'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(LogIngestionScreen), findsOneWidget);
      expect(await stored(tester, db), hasLength(1));
    });

    logTest('no interaction data is shown as unknown, not safe', (
      tester,
    ) async {
      await seed(tester, db, 'Ketamine');
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tapSave(tester);

      expect(find.text('Unknown: no interaction data'), findsOneWidget);
      expect(
        find.text(
          'The data has gaps: this does not mean the combination is safe.',
        ),
        findsOneWidget,
      );
      expect(find.text('No interaction data for Ketamine.'), findsOneWidget);
      expect(find.text('Its effects may still be active.'), findsNothing);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(await stored(tester, db), hasLength(2));
    });

    logTest("a companion's combinations are checked whatever the case of "
        'the name', (tester) async {
      await seed(tester, db, 'Phenelzine', consumer: 'Alex');
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await scrollTo(tester, field('Taken by'));
      await tester.enterText(field('Taken by'), 'alex ');
      await tapSave(tester);

      expect(find.byType(InteractionWarningScreen), findsOneWidget);
      expect(find.text('Dangerous'), findsOneWidget);
    });

    logTest("a companion is stored with the journal's spelling, counted "
        'over every row (ADR 0038)', (tester) async {
      const other = '019ad2a0-0000-7000-8000-0000000003e0';
      await tester.runAsync(() async {
        await insertRawExperience(db, other);
        for (var i = 0; i < 11; i++) {
          await insertRawIngestion(
            db,
            id: '019ad2a0-0000-7000-8000-0000000003a${i.toRadixString(16)}',
            experienceId: other,
            consumerName: i == 0 ? 'ALEX' : 'Alex',
          );
        }
      });
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await scrollTo(tester, field('Taken by'));
      await tester.enterText(field('Taken by'), 'alex');
      await tapSave(tester);

      final logged = (await stored(
        tester,
        db,
      )).where((row) => row.substanceRef == 'MDMA');
      expect(logged.single.consumerName, 'Alex');
    });

    logTest('an empty window shows no warning', (tester) async {
      await seed(tester, db, 'Phenelzine', ago: const Duration(days: 3));
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tapSave(tester);

      expect(find.byType(InteractionWarningScreen), findsNothing);
      expect(await stored(tester, db), hasLength(2));
    });
  });

  group('fails closed', () {
    Future<void> fillMdma(WidgetTester tester) async {
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tester.pumpAndSettle();
    }

    FilledButton saveButton(WidgetTester tester) =>
        tester.widget(find.widgetWithText(FilledButton, 'Save'));

    logTest('a journal that cannot be read allows no save', (tester) async {
      await openForm(
        tester,
        db,
        overrides: [
          allIngestionsProvider.overrideWith(
            (ref) => Stream.error(const FormatException('damaged')),
          ),
        ],
      );
      await fillMdma(tester);

      final notice = find.text(
        'Your journal could not be read, so interactions cannot be checked. '
        'Nothing can be saved until it can be read.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      await scrollTo(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(saveButton(tester).onPressed, isNull);
    });

    logTest("companions' names that cannot be read allow no save", (
      tester,
    ) async {
      await openForm(
        tester,
        db,
        overrides: [
          companionNamesProvider.overrideWith(
            (ref) => Stream.error(const FormatException('damaged')),
          ),
        ],
      );
      await fillMdma(tester);

      await scrollTo(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(find.textContaining('Your journal could not be read'), findsOne);
      expect(saveButton(tester).onPressed, isNull);
    });

    logTest('rows that could not be read are named as not checked', (
      tester,
    ) async {
      await openForm(
        tester,
        db,
        overrides: [
          allIngestionsProvider.overrideWith(
            (ref) => Stream.value(
              JournalRead<Ingestion>(const [], const [
                SkippedRow(
                  JournalTable.ingestion,
                  'not-a-uuid',
                  SkipReason.invalidIdentifier,
                ),
                ZoneReadAsUtc('019ad2a0-0000-7000-8000-000000000001'),
              ]),
            ),
          ),
        ],
      );
      await fillMdma(tester);

      final notice = find.text(
        '1 journal entry could not be read, so it is not checked for '
        'interactions.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      await scrollTo(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(saveButton(tester).onPressed, isNotNull);
    });

    logTest('a grouping window that cannot be read hides the preview', (
      tester,
    ) async {
      await openForm(
        tester,
        db,
        overrides: [
          groupingWindowSettingProvider.overrideWith(
            (ref) => Stream.error(const FormatException('damaged')),
          ),
        ],
      );
      await fillMdma(tester);

      final notice = find.text(
        'The grouping setting could not be read, so the experience this '
        'joins cannot be shown.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      expect(find.text('Starts a new experience'), findsNothing);
      expect(find.textContaining('Joins'), findsNothing);
    });
  });

  logTest('a custom unit is converted for the class and stored as a '
      'count', (tester) async {
    final unit = (await tester.runAsync(
      () => CustomSubstanceRepository(db, clock: FixedClock(logNow)).createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 100,
      ),
    ))!;
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.tap(find.text('mg').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('blue pill').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Dose'), '2');
    await tester.pumpAndSettle();

    expect(find.text('Equals 200 mg'), findsOneWidget);
    expect(find.text('Dose class: Heavy'), findsOneWidget);
    await tapSave(tester);
    final row = (await stored(tester, db)).single;
    expect(row.dose, 2);
    expect(row.units, 'mg');
    expect(row.customUnitId, unit.id);
  });

  group('any route (ADR 0027, Route)', () {
    FilledButton save(WidgetTester tester) =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));

    Future<void> expectSave(WidgetTester tester, {required bool on}) async {
      final button = find.widgetWithText(FilledButton, 'Save');
      await scrollTo(tester, button);
      expect(save(tester).onPressed, on ? isNotNull : isNull);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
    }

    Future<void> seedRoute(
      WidgetTester tester,
      String substance,
      AdministrationRoute route, {
      String? consumer,
    }) => tester.runAsync(
      () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: substance,
          route: DatasetRoute(route),
          units: 'mg',
          dose: 10,
          startAt: logNow.subtract(const Duration(hours: 1)),
          zoneId: 'Europe/Madrid',
          consumerName: consumer,
        ),
      ),
    );

    logTest('one without data is offered after the others, marked, and '
        'stored with the one unit of the substance', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.tap(find.byType(DropdownButtonFormField<IngestionRoute>));
      await tester.pumpAndSettle();
      final offered = tester
          .widget<DropdownButton<IngestionRoute>>(
            find.byType(DropdownButton<IngestionRoute>),
          )
          .items!;
      expect(offered.map((i) => (i.child as Text).data), [
        'Oral',
        'Insufflated',
        for (final other in [
          'Sublingual',
          'Buccal',
          'Rectal',
          'Transdermal',
          'Subcutaneous',
          'Intramuscular',
          'Intravenous',
          'Smoked',
          'Inhaled',
        ])
          '$other (no dose data)',
      ]);
      await tester.tap(find.text('Rectal (no dose data)').last);
      await tester.pumpAndSettle();
      expect(unitOf(tester), 'mg');
      await tester.enterText(field('Dose'), '100');
      await tester.pumpAndSettle();
      expect(find.textContaining('Dose class'), findsNothing);
      expect(
        find.textContaining('This does not mean it is safe.'),
        findsOneWidget,
      );
      await tapSave(tester);

      final row = (await stored(tester, db)).single;
      expect((row.route, row.dose, row.units), ('rectal', 100, 'mg'));
    });

    logTest('none is chosen when nothing says which, and nothing is saved '
        'until one is', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA', route: null);
      expect(routeOf(tester), isNull);
      expect(find.text('Choose the route'), findsOneWidget);
      expect(find.textContaining('none is chosen for you'), findsOneWidget);
      expect(field('Dose'), findsNothing);
      await expectSave(tester, on: false);

      await chooseRoute(tester, 'Insufflated');
      expect(find.textContaining('none is chosen for you'), findsNothing);
      await tester.enterText(field('Dose'), '50');
      await tapSave(tester);
      expect((await stored(tester, db)).single.route, 'insufflated');
    });

    logTest('the one the user logged last is chosen, not the only one of the '
        'data', (tester) async {
      await seedRoute(tester, 'Phenelzine', AdministrationRoute.rectal);
      await openForm(tester, db);
      await pickSubstance(tester, 'Phenelzine', route: null);
      expect(routeOf(tester), const DatasetRoute(AdministrationRoute.rectal));
    });

    logTest("a companion's is not the user's", (tester) async {
      await seedRoute(
        tester,
        'Phenelzine',
        AdministrationRoute.rectal,
        consumer: 'Alex',
      );
      await openForm(tester, db);
      await pickSubstance(tester, 'Phenelzine', route: null);
      expect(routeOf(tester), const DatasetRoute(AdministrationRoute.oral));
    });

    logTest('the one chosen stays when the same substance is picked again', (
      tester,
    ) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Phenelzine');
      await chooseRoute(tester, 'Rectal');
      await changeSubstance(tester, 'Phenelzine', 'Phenelzine', route: null);
      expect(routeOf(tester), const DatasetRoute(AdministrationRoute.rectal));
    });

    logTest('no unit is guessed: it is asked for, and another route does not '
        'answer', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis', route: 'Rectal');
      const ask =
          'No unit is set for this dose. Choose a unit before you '
          'save.';
      expect(unitOf(tester), isNull);
      expect(find.text(ask), findsOneWidget);
      await tester.enterText(field('Dose'), '50');
      await tester.pumpAndSettle();
      await expectSave(tester, on: false);

      // 50 of nothing is not 50 mg because smoking is counted in mg.
      await chooseRoute(tester, 'Smoked');
      expect(unitOf(tester), isNull);
      expect(find.text(ask), findsOneWidget);
      expect(find.textContaining('Dose class'), findsNothing);
      await expectSave(tester, on: false);

      await changeUnit(tester, 'g');
      expect(find.text(ask), findsNothing);
      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect((row.route, row.dose, row.units), ('smoked', 50, 'g'));
    });

    logTest('without a number the route brings its unit', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis', route: 'Rectal');
      expect(unitOf(tester), isNull);
      await chooseRoute(tester, 'Smoked');
      expect(unitOf(tester), 'mg');
    });

    logTest('an unknown dose needs no unit and stores none', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Ketamine');
      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Choose a unit'), findsNothing);
      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect((row.dose, row.units), (null, ''));
    });
  });

  group('a typed number keeps its unit (ADR 0027, Units)', () {
    logTest('when the route changes: 2 g is never saved as 2 mg', (
      tester,
    ) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '2');
      await tester.pumpAndSettle();
      await changeUnit(tester, 'g');
      await chooseRoute(tester, 'Insufflated');
      expect(unitOf(tester), 'g');

      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.route, 'insufflated');
      expect(row.dose, 2);
      expect(row.units, 'g');
    });

    logTest('when the route changes to one with another unit', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis');
      // The default unit of the oral route, never picked.
      await tester.enterText(field('Dose'), '10');
      await tester.pumpAndSettle();
      await chooseRoute(tester, 'Smoked');

      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.route, 'smoked');
      expect(row.dose, 10);
      expect(row.units, 'mg THC');
    });

    logTest('when the default unit of the next substance is another one', (
      tester,
    ) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '2');
      await tester.pumpAndSettle();
      // Caffeine has no doses here, so it brings no unit.
      await changeSubstance(tester, 'MDMA', 'Caffeine');
      expect(unitOf(tester), 'mg');

      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.substanceRef, 'Caffeine');
      expect(row.dose, 2);
      expect(row.units, 'mg');
    });

    logTest('or has none when the next substance cannot read it', (
      tester,
    ) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis');
      await tester.enterText(field('Dose'), '10');
      await tester.pumpAndSettle();
      await changeSubstance(tester, 'Cannabis', 'MDMA');
      await expectNoUnitNorSave(tester, 'mg THC');
      // A route is no answer to the question.
      await chooseRoute(tester, 'Insufflated');
      await expectNoUnitNorSave(tester, 'mg THC');

      await changeUnit(tester, 'mg');
      expect(notOffered('mg THC'), findsNothing);
      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.substanceRef, 'MDMA');
      expect(row.dose, 10);
      expect(row.units, 'mg');
    });

    logTest('and has it again with the first substance', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis');
      await tester.enterText(field('Dose'), '10');
      await tester.pumpAndSettle();
      await changeSubstance(tester, 'Cannabis', 'MDMA');
      await changeSubstance(tester, 'MDMA', 'Cannabis');
      expect(unitOf(tester), 'mg THC');
      expect(notOffered('mg THC'), findsNothing);
    });

    logTest('also while "Unknown dose" hides it', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis');
      await tester.enterText(field('Dose'), '10');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      await changeSubstance(tester, 'Cannabis', 'MDMA');
      expect(notOffered('mg THC'), findsNothing);
      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      await expectNoUnitNorSave(tester, 'mg THC');
    });

    logTest('also when only the deviation is typed', (tester) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'Cannabis');
      await tester.tap(find.text('Estimate'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byType(TextField).at(1));
      await tester.enterText(find.byType(TextField).at(1), '5');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await changeSubstance(tester, 'Cannabis', 'MDMA');
      expect(unitOf(tester), isNull);
      expect(notOffered('mg THC'), findsOneWidget);
    });

    logTest('without a number, a substance starts in its own unit', (
      tester,
    ) async {
      await openForm(tester, db);
      await pickSubstance(tester, 'MDMA');
      await changeUnit(tester, 'g');
      await changeSubstance(tester, 'MDMA', 'Cannabis');
      expect(unitOf(tester), 'mg THC');
      expect(notOffered('g'), findsNothing);
    });
  });

  group('a custom unit picked in a new log', () {
    /// The form with 2 of a picked "blue pill" of 100 mg.
    Future<void> openCounted(
      WidgetTester tester, {
      List<Override> overrides = const [],
    }) async {
      await tester.runAsync(
        () =>
            CustomSubstanceRepository(db, clock: FixedClock(logNow)).createUnit(
              substanceRef: 'MDMA',
              name: 'blue pill',
              unit: 'pill',
              dosePerUnit: 100,
            ),
      );
      await openForm(tester, db, overrides: overrides);
      await pickSubstance(tester, 'MDMA');
      await tester.tap(find.text('mg').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('blue pill').last);
      await tester.pumpAndSettle();
      await tester.enterText(field('Dose'), '2');
      await tester.pumpAndSettle();
      expect(find.text('Equals 200 mg'), findsOneWidget);
    }

    FormFieldState<Object> unitField(WidgetTester tester) =>
        tester.state(find.byType(DropdownButtonFormField<Object>));

    Future<void> expectNoSave(WidgetTester tester) async {
      final save = find.widgetWithText(FilledButton, 'Save');
      await scrollTo(tester, save);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    }

    logTest('is not stored with an unknown dose, and is back with the '
        'count', (tester) async {
      await openCounted(tester);
      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      // Never 2 mg.
      expect(find.text('Equals 200 mg'), findsOneWidget);

      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.dose, isNull);
      expect(row.units, 'mg');
      expect(row.customUnitId, isNull);
    });

    for (final (name, change, shown) in [
      (
        'is gone',
        (StreamController<JournalRead<CustomUnit>> units) =>
            units.add(JournalRead<CustomUnit>(const [])),
        'a custom unit that could not be found',
      ),
      (
        'can no longer be read',
        (StreamController<JournalRead<CustomUnit>> units) =>
            units.addError(StateError('x')),
        'a custom unit that could not be found',
      ),
    ]) {
      logTest('never turns into mg when it $name while the form is open', (
        tester,
      ) async {
        final units = StreamController<JournalRead<CustomUnit>>();
        // Not awaited: without a listener it never ends.
        addTearDown(() => unawaited(units.close()));
        units.add(
          JournalRead<CustomUnit>([
            CustomUnit(
              id: '019ad2a0-0000-7000-8000-0000000000c1',
              substanceRef: 'MDMA',
              name: 'blue pill',
              unit: 'pill',
              dosePerUnit: 100,
              createdAt: logNow,
            ),
          ]),
        );
        await openCounted(
          tester,
          overrides: [customUnitsProvider.overrideWith((ref) => units.stream)],
        );
        change(units);
        await tester.pumpAndSettle();

        expect(unitField(tester).value, isNull);
        expect(find.textContaining('Dose class'), findsNothing);
        expect(
          find.text(
            'The unit used until now ($shown) is not offered. Check the '
            'number and choose a unit before you save.',
          ),
          findsOneWidget,
        );
        await expectNoSave(tester);
      });
    }

    logTest('never turns into mg of another substance', (tester) async {
      await openCounted(tester);
      await tester.tap(find.widgetWithText(ListTile, 'MDMA'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Phenelzine');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).last);
      await tester.pumpAndSettle();

      expect(unitField(tester).value, isNull);
      expect(find.textContaining('Dose class'), findsNothing);
      expect(find.textContaining('(blue pill) is not offered'), findsOneWidget);
      await expectNoSave(tester);
    });
  });

  logTest('no custom unit is offered when the routes use different units', (
    tester,
  ) async {
    await tester.runAsync(
      () => CustomSubstanceRepository(db, clock: FixedClock(logNow)).createUnit(
        substanceRef: 'Cannabis',
        name: 'joint',
        unit: 'joint',
        dosePerUnit: 100,
      ),
    );
    await openForm(tester, db);
    await pickSubstance(tester, 'Cannabis');
    await tester.tap(find.text('mg THC').first);
    await tester.pumpAndSettle();

    // The menu is open: the field's unit and the mass units are listed.
    expect(find.text('mg THC'), findsNWidgets(2));
    expect(find.text('µg'), findsOneWidget);
    expect(find.text('g'), findsOneWidget);
    expect(find.text('joint'), findsNothing);
  });

  logTest('a unit with an unknown dose gives an unknown dose', (tester) async {
    await tester.runAsync(
      () => CustomSubstanceRepository(
        db,
        clock: FixedClock(logNow),
      ).createUnit(substanceRef: 'MDMA', name: 'blue pill', unit: 'pill'),
    );
    await openForm(tester, db);
    await pickSubstance(tester, 'MDMA');
    await tester.tap(find.text('mg').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('blue pill').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Dose'), '2');
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The dose of one blue pill is unknown, so the dose is unknown.',
      ),
      findsOneWidget,
    );
    expect(find.text('Unknown dose: no class.'), findsOneWidget);
  });

  group('time', () {
    SwitchListTile plannedSwitch(WidgetTester tester) =>
        tester.widget(find.widgetWithText(SwitchListTile, 'Planned'));

    /// Opens the form with [clock], picks MDMA and types a dose.
    Future<void> openAt(WidgetTester tester, FixedClock clock) async {
      await openForm(tester, db, clock: clock);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tester.pumpAndSettle();
    }

    /// Adds an end time one day after the start, through the pickers.
    Future<void> endNextDay(WidgetTester tester) async {
      await scrollTo(tester, find.text('Add an end time'));
      await tester.tap(find.text('Add an end time'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'End'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    logTest('a start in the future can only be logged as planned', (
      tester,
    ) async {
      final start = logNow.add(const Duration(hours: 2));
      // The form starts at the clock's time; the clock then goes back.
      final clock = FixedClock(start);
      await openForm(tester, db, clock: clock);
      clock.set(logNow);
      await pickSubstance(tester, 'MDMA');
      await tester.enterText(field('Dose'), '100');
      await tester.pumpAndSettle();

      final notice = find.text(
        'This time is in the future, so it can only be logged as planned.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      expect(plannedSwitch(tester).value, isTrue);
      expect(plannedSwitch(tester).onChanged, isNull);

      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.startAt, start.millisecondsSinceEpoch);
      expect(row.isPlanned, isTrue);
    });

    logTest('a running time range is logged as planned', (tester) async {
      await openAt(tester, FixedClock(logNow));
      await endNextDay(tester);

      expect(find.text('End now'), findsOneWidget);
      final notice = find.text(
        'This time range has not ended yet. End it now, or it is logged as '
        'planned.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      expect(plannedSwitch(tester).value, isTrue);
      expect(plannedSwitch(tester).onChanged, isNull);

      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(row.startAt, logNow.millisecondsSinceEpoch);
      expect(
        row.endAt,
        logNow.add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      expect(row.isPlanned, isTrue);
    });

    logTest('"End now" ends a running range, which is then not planned', (
      tester,
    ) async {
      final clock = FixedClock(logNow);
      await openAt(tester, clock);
      await endNextDay(tester);

      clock.set(logNow.add(const Duration(minutes: 30)));
      // Any rebuild reads the clock again.
      await tester.scrollUntilVisible(
        field('Dose'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(field('Dose'), '120');
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('End now'));
      await tester.tap(find.text('End now'));
      await tester.pumpAndSettle();

      expect(find.text('End now'), findsNothing);
      await scrollTo(tester, find.widgetWithText(SwitchListTile, 'Planned'));
      expect(plannedSwitch(tester).value, isFalse);
      expect(plannedSwitch(tester).onChanged, isNotNull);

      await tapSave(tester);
      final row = (await stored(tester, db)).single;
      expect(
        row.endAt,
        logNow.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
      );
      expect(row.isPlanned, isFalse);
    });
  });

  group('edit', () {
    /// Logs an ingestion through the repository and returns it.
    Future<Ingestion> seedEdited(
      WidgetTester tester, {
      String substance = 'MDMA',
      AdministrationRoute route = AdministrationRoute.oral,
      String? customRoute,
      String units = 'mg',
      double? dose = 10,
      bool isEstimate = false,
      double? deviation,
      Duration ago = const Duration(hours: 1),
      String zoneId = 'Europe/Madrid',
      String? stomach,
      String? consumer,
      bool isPlanned = false,
      String? customUnitId,
    }) async => (await tester.runAsync(
      () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: substance,
          route: customRoute == null
              ? DatasetRoute(route)
              : CustomRoute(customRoute),
          units: units,
          dose: dose,
          isEstimate: isEstimate,
          estimateDeviation: deviation,
          startAt: logNow.subtract(ago),
          zoneId: zoneId,
          stomach: stomach,
          consumerName: consumer,
          isPlanned: isPlanned,
          customUnitId: customUnitId,
        ),
      ),
    ))!.ingestion;

    /// Opens the form on [editing], over a page that stays below it, with
    /// [zone] as the device's zone.
    Future<void> openEdit(
      WidgetTester tester,
      Ingestion editing, {
      DeviceTimeZone? zone,
      List<Override> overrides = const [],
      bool markingTaken = false,
    }) async {
      await pumpApp(
        tester,
        dataset: logDataset,
        overrides: [
          ...overrides,
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FixedClock(logNow)),
          deviceTimeZoneProvider.overrideWithValue(zone ?? MadridZone()),
        ],
      );
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => LogIngestionScreen(
                editing: editing,
                markingTaken: markingTaken,
              ),
            ),
          );
      await tester.pumpAndSettle();
      expect(
        find.text(markingTaken ? 'Mark as taken' : 'Edit ingestion'),
        findsOneWidget,
      );
    }

    /// Taps Save, scrolled fully into view.
    Future<void> saveEdit(WidgetTester tester) async {
      final save = find.widgetWithText(FilledButton, 'Save');
      await scrollTo(tester, save);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    FilledButton saveButton(WidgetTester tester) =>
        tester.widget(find.widgetWithText(FilledButton, 'Save'));

    SwitchListTile plannedSwitch(WidgetTester tester) =>
        tester.widget(find.widgetWithText(SwitchListTile, 'Planned'));

    /// The stored row of [id], once a save started from the form landed.
    Future<IngestionRow> storedRow(
      WidgetTester tester,
      String id,
      bool Function(IngestionRow row) landed,
    ) async {
      for (var tries = 0; tries < 50; tries++) {
        final row = (await stored(tester, db)).singleWhere((r) => r.id == id);
        if (landed(row)) return row;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
      }
      fail('the save of $id did not land');
    }

    /// Adds an end time one day after the start, through the pickers.
    Future<void> endNextDay(WidgetTester tester) async {
      await scrollTo(tester, find.text('Add an end time'));
      await tester.tap(find.text('Add an end time'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'End'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    logTest('the check leaves out the ingestion edited', (tester) async {
      // Stored as MDMA: were it checked against itself, Phenelzine would
      // warn of a dangerous combination.
      final edited = await seedEdited(tester);
      await openEdit(tester, edited);
      await tester.tap(find.text('MDMA'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Phenelzine');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).last);
      await tester.pumpAndSettle();
      await tester.enterText(field('Dose'), '15');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      expect(find.byType(InteractionWarningScreen), findsNothing);
      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.substanceRef == 'Phenelzine',
      );
      expect(row.dose, 15);
      expect(await stored(tester, db), hasLength(1));
    });

    logTest('a route of the user can be chosen again after another one', (
      tester,
    ) async {
      final edited = await seedEdited(tester, customRoute: 'eye drops');
      await openEdit(tester, edited);
      await chooseRoute(tester, 'Oral');
      await chooseRoute(tester, 'eye drops');
      await scrollTo(tester, field('Notes'));
      await tester.enterText(field('Notes'), 'edited');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.notes == 'edited',
      );
      expect(row.route, 'eye drops');
      expect((row.dose, row.units), (10, 'mg'));
    });

    logTest('the stomach fullness is changed and taken away', (tester) async {
      final edited = await seedEdited(tester, stomach: 'full');
      await openEdit(tester, edited);
      await scrollTo(tester, stomachField);
      expect(inStomach('Full'), findsOneWidget);
      await pickStomach(tester, 'Empty');
      await pickStomach(tester, 'Not given');
      await saveEdit(tester);

      final row = await storedRow(tester, edited.id, (r) => r.stomach == null);
      expect(row.dose, 10);
    });

    logTest('a stomach fullness of another version is shown and kept', (
      tester,
    ) async {
      final edited = await seedEdited(tester, stomach: 'a little');
      await openEdit(tester, edited);
      await scrollTo(tester, stomachField);
      expect(inStomach('a little'), findsOneWidget);
      await scrollTo(tester, field('Notes'));
      await tester.enterText(field('Notes'), 'edited');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.notes == 'edited',
      );
      expect(row.stomach, 'a little');
    });

    logTest('the check still covers the other ingestions', (tester) async {
      await seedEdited(tester, ago: const Duration(hours: 2));
      final edited = await seedEdited(
        tester,
        substance: 'Ketamine',
        route: AdministrationRoute.insufflated,
      );
      await openEdit(tester, edited);
      await tester.tap(find.text('Ketamine'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Phenelzine');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).last);
      await tester.pumpAndSettle();
      await saveEdit(tester);

      expect(find.byType(InteractionWarningScreen), findsOneWidget);
    });

    logTest("a companion's name is matched as when logging", (tester) async {
      await seedEdited(tester, consumer: 'Alex', ago: const Duration(hours: 3));
      final edited = await seedEdited(tester);
      await openEdit(tester, edited);
      await scrollTo(tester, field('Taken by'));
      await tester.enterText(field('Taken by'), '  alex ');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.consumerName != null,
      );
      expect(row.consumerName, 'Alex');
    });

    logTest('a route and unit the catalog no longer offers are kept', (
      tester,
    ) async {
      // Ketamine is only insufflated in the catalog.
      final edited = await seedEdited(
        tester,
        substance: 'Ketamine',
        units: 'g',
        dose: 1,
      );
      await openEdit(tester, edited);
      expect(find.text('Oral'), findsWidgets);
      await scrollTo(tester, field('Notes'));
      await tester.enterText(field('Notes'), 'edited');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.notes == 'edited',
      );
      expect(row.route, 'oral');
      expect(row.units, 'g');
      expect(row.dose, 1);
    });

    logTest('an unknown dose stored without a unit stays so', (tester) async {
      final edited = await seedEdited(
        tester,
        substance: 'Cannabis',
        units: '',
        dose: null,
      );
      await openEdit(tester, edited);
      await scrollTo(tester, field('Notes'));
      await tester.enterText(field('Notes'), 'edited');
      await tester.pumpAndSettle();
      await saveEdit(tester);
      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.notes == 'edited',
      );
      // Not the unit of the route: nobody said it.
      expect((row.dose, row.units), (null, ''));
    });

    logTest('a dose that was unknown without a unit is not saved without one', (
      tester,
    ) async {
      final edited = await seedEdited(
        tester,
        substance: 'Caffeine',
        units: '',
        dose: null,
      );
      await openEdit(tester, edited);
      await tester.tap(find.text('Unknown dose'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Dose'), '50');
      await tester.pumpAndSettle();
      expect(unitOf(tester), isNull);
      expect(find.textContaining('No unit is set'), findsOneWidget);
      await changeUnit(tester, 'mg');
      await saveEdit(tester);
      final row = await storedRow(tester, edited.id, (r) => r.dose == 50);
      expect(row.units, 'mg');
    });

    logTest('a substance missing from the catalog is kept by its name', (
      tester,
    ) async {
      final edited = await seedEdited(tester, substance: 'Mescaline');
      await openEdit(tester, edited);
      expect(find.text('Mescaline'), findsOneWidget);
      await tester.enterText(field('Dose'), '20');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      final row = await storedRow(tester, edited.id, (r) => r.dose == 20);
      expect(row.substanceRef, 'Mescaline');
    });

    for (final markingTaken in [false, true]) {
      logTest('0.1 g with ${markingTaken ? '"Mark as taken" and ' : ''}another '
          'route stays 0.1 g', (tester) async {
        final edited = await seedEdited(
          tester,
          units: 'g',
          dose: 0.1,
          isPlanned: markingTaken,
        );
        await openEdit(tester, edited, markingTaken: markingTaken);
        await chooseRoute(tester, 'Insufflated');
        await saveEdit(tester);

        final row = await storedRow(
          tester,
          edited.id,
          (r) => r.route == 'insufflated',
        );
        expect(row.dose, 0.1);
        expect(row.units, 'g');
      });
    }

    logTest('0.1 g of another substance stays 0.1 g', (tester) async {
      final edited = await seedEdited(tester, units: 'g', dose: 0.1);
      await openEdit(tester, edited);
      await changeSubstance(tester, 'MDMA', 'Phenelzine');
      await saveEdit(tester);

      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.substanceRef == 'Phenelzine',
      );
      expect(row.dose, 0.1);
      expect(row.units, 'g');
    });

    logTest('a unit the new substance cannot read is asked for', (
      tester,
    ) async {
      final edited = await seedEdited(
        tester,
        substance: 'Cannabis',
        units: 'mg THC',
      );
      await openEdit(tester, edited);
      await changeSubstance(tester, 'Cannabis', 'MDMA');
      await expectNoUnitNorSave(tester, 'mg THC');
    });

    logTest('a custom unit whose base unit is no longer the stored one is '
        'not offered: 100 mg would become 100 g', (tester) async {
      final unit = (await tester.runAsync(
        () =>
            CustomSubstanceRepository(db, clock: FixedClock(logNow)).createUnit(
              substanceRef: 'MDMA',
              name: 'blue pill',
              unit: 'pill',
              dosePerUnit: 100,
            ),
      ))!;
      final edited = await seedEdited(
        tester,
        units: 'g',
        dose: 2,
        customUnitId: unit.id,
      );
      await openEdit(tester, edited);
      expect(find.textContaining('Equals'), findsNothing);
      await expectNoUnitNorSave(tester, 'blue pill');
    });

    group('2 of a custom unit that cannot be resolved', () {
      /// Opens the form on a stored dose of 2 units of 100 mg.
      Future<void> openCounted(
        WidgetTester tester, {
        String substance = 'MDMA',
        AdministrationRoute route = AdministrationRoute.oral,
        List<Override> overrides = const [],
        bool markingTaken = false,
      }) async {
        final unit = (await tester.runAsync(
          () => CustomSubstanceRepository(db, clock: FixedClock(logNow))
              .createUnit(
                substanceRef: substance,
                name: 'blue pill',
                unit: 'pill',
                dosePerUnit: 100,
              ),
        ))!;
        final edited = await seedEdited(
          tester,
          substance: substance,
          route: route,
          dose: 2,
          customUnitId: unit.id,
          isPlanned: markingTaken,
        );
        await openEdit(
          tester,
          edited,
          overrides: overrides,
          markingTaken: markingTaken,
        );
      }

      /// No class and no base unit: 2 mg would read weaker than the dose.
      void expectNeverMilligrams(WidgetTester tester) {
        expect(find.textContaining('Dose class'), findsNothing);
        final unit = tester.state<FormFieldState<Object>>(
          find.byType(DropdownButtonFormField<Object>),
        );
        expect(unit.value, isNull);
      }

      Future<void> expectNoSave(WidgetTester tester) async {
        await scrollTo(tester, find.widgetWithText(FilledButton, 'Save'));
        expect(saveButton(tester).onPressed, isNull);
      }

      const missing = 'a custom unit that could not be found';

      for (final (name, units) in [
        ('not found', Stream.value(JournalRead<CustomUnit>(const []))),
        ('not read', Stream<JournalRead<CustomUnit>>.error(StateError('x'))),
      ]) {
        logTest('$name: says so, with no class, no base unit and no save', (
          tester,
        ) async {
          await openCounted(
            tester,
            overrides: [customUnitsProvider.overrideWith((ref) => units)],
          );
          expectNeverMilligrams(tester);
          expect(notOffered(missing), findsOneWidget);
          await expectNoSave(tester);
        });
      }

      logTest('not offered for the substance: named, with no class, no base '
          'unit and no save', (tester) async {
        // The routes of Cannabis count in different units, so its custom
        // units have no base unit.
        await openCounted(
          tester,
          substance: 'Cannabis',
          route: AdministrationRoute.smoked,
        );
        expectNeverMilligrams(tester);
        expect(notOffered('blue pill'), findsOneWidget);
        await expectNoSave(tester);
      });

      logTest('marked as taken: the same', (tester) async {
        await openCounted(
          tester,
          markingTaken: true,
          overrides: [
            customUnitsProvider.overrideWith(
              (ref) => Stream.value(JournalRead<CustomUnit>(const [])),
            ),
          ],
        );
        expectNeverMilligrams(tester);
        expect(notOffered(missing), findsOneWidget);
        await expectNoSave(tester);
      });

      logTest('another unit chosen on purpose is classified again', (
        tester,
      ) async {
        await openCounted(
          tester,
          overrides: [
            customUnitsProvider.overrideWith(
              (ref) => Stream.value(JournalRead<CustomUnit>(const [])),
            ),
          ],
        );
        await tester.tap(find.byType(DropdownButtonFormField<Object>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('mg').last);
        await tester.pumpAndSettle();
        expect(notOffered(missing), findsNothing);
        expect(find.textContaining('Dose class'), findsOneWidget);
      });

      logTest('still loading: waits for the unit, then names it', (
        tester,
      ) async {
        final units = StreamController<JournalRead<CustomUnit>>();
        // Not awaited: without a listener it never ends.
        addTearDown(() => unawaited(units.close()));
        await openCounted(
          tester,
          overrides: [customUnitsProvider.overrideWith((ref) => units.stream)],
        );
        expectNeverMilligrams(tester);
        // Not known yet, so nothing says that it was not found.
        expect(find.textContaining('is not offered'), findsNothing);
        expect(find.textContaining('could not be found'), findsNothing);
        await expectNoSave(tester);

        units.add(
          (await tester.runAsync(
            () => CustomSubstanceRepository(
              db,
              clock: FixedClock(logNow),
            ).watchUnits().first,
          ))!,
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('blue pill'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('Dose class'), findsOneWidget);
        await scrollTo(tester, find.widgetWithText(FilledButton, 'Save'));
        expect(saveButton(tester).onPressed, isNotNull);
      });
    });

    logTest('the zone and stomach are kept, and the device zone is named', (
      tester,
    ) async {
      final edited = await seedEdited(
        tester,
        zoneId: 'America/New_York',
        stomach: 'full',
      );
      await openEdit(tester, edited);
      await tester.enterText(field('Dose'), '12');
      await tester.pumpAndSettle();
      final notice = find.text(
        "Times in this form are on this device's clock (Europe/Madrid). The "
        'ingestion keeps the zone where it was logged, America/New_York.',
      );
      await scrollTo(tester, notice);
      expect(notice, findsOneWidget);
      await saveEdit(tester);

      final row = await storedRow(tester, edited.id, (r) => r.dose == 12);
      expect(row.tz, 'America/New_York');
      expect(row.stomach, 'full');
      expect(row.startAt, edited.startAt.millisecondsSinceEpoch);
    });

    logTest('the same zone needs no notice', (tester) async {
      final edited = await seedEdited(tester);
      await openEdit(tester, edited);

      expect(find.textContaining("this device's clock"), findsNothing);
    });

    logTest('a fallback zone is not named as the device zone', (tester) async {
      final edited = await seedEdited(tester);
      await openEdit(tester, edited, zone: _FallbackZone());

      final fallback = find.text(
        'Your time zone could not be read: times in this form are on this '
        "device's clock. The ingestion keeps the zone where it was logged, "
        'Europe/Madrid.',
      );
      await scrollTo(tester, fallback);
      expect(fallback, findsOneWidget);
      expect(find.textContaining('(UTC)'), findsNothing);
      expect(find.textContaining('stored in UTC'), findsNothing);
    });

    logTest('the planned switch is locked either way', (tester) async {
      final taken = await seedEdited(tester);
      await openEdit(tester, taken);
      await scrollTo(tester, find.widgetWithText(SwitchListTile, 'Planned'));
      expect(plannedSwitch(tester).value, isFalse);
      expect(plannedSwitch(tester).onChanged, isNull);
      await closeApp(tester);

      final planned = await seedEdited(
        tester,
        ago: const Duration(hours: -2),
        isPlanned: true,
      );
      await openEdit(tester, planned);
      await scrollTo(tester, find.widgetWithText(SwitchListTile, 'Planned'));
      expect(plannedSwitch(tester).value, isTrue);
      expect(plannedSwitch(tester).onChanged, isNull);
    });

    logTest('a taken dose cannot move to the future', (tester) async {
      final edited = await seedEdited(tester);
      await openEdit(tester, edited);
      await endNextDay(tester);

      final error = find.text(
        'A dose that was taken cannot move to the future. Pick a time up to '
        'now.',
      );
      await scrollTo(tester, error);
      expect(error, findsOneWidget);
      expect(find.textContaining('logged as planned'), findsNothing);
      expect(plannedSwitch(tester).value, isFalse);
      await scrollTo(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(saveButton(tester).onPressed, isNull);
    });

    logTest('a planned dose stays planned', (tester) async {
      final edited = await seedEdited(
        tester,
        ago: const Duration(hours: -2),
        isPlanned: true,
      );
      await openEdit(tester, edited);
      await endNextDay(tester);

      expect(find.textContaining('cannot move to the future'), findsNothing);
      await saveEdit(tester);
      final row = await storedRow(tester, edited.id, (r) => r.endAt != null);
      expect(row.isPlanned, isTrue);
    });

    logTest('an unchanged dose and deviation are kept as stored', (
      tester,
    ) async {
      final edited = await seedEdited(
        tester,
        dose: 1.125,
        isEstimate: true,
        deviation: 0,
      );
      await openEdit(tester, edited);
      await scrollTo(tester, field('Notes'));
      await tester.enterText(field('Notes'), 'edited');
      await tester.pumpAndSettle();
      await saveEdit(tester);

      final row = await storedRow(
        tester,
        edited.id,
        (r) => r.notes == 'edited',
      );
      expect(row.dose, 1.125);
      expect(row.isEstimate, isTrue);
      expect(row.estimateDeviation, 0);
    });
  });
}

final class _FallbackZone implements DeviceTimeZone {
  @override
  Future<DeviceZone> current() async => DeviceZone.utcFallback;
}
