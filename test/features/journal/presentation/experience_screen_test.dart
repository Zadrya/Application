// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_ticks.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/features/journal/presentation/timeline/experience_timeline.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../goldens.dart';
import '../data/journal_test_support.dart';
import 'experience_test_support.dart';
import 'log_test_support.dart';

AppLocalizations l10nOf(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).last));

Future<void> scrollTo(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

/// Opens the menu of the item named [name] and taps [action].
Future<void> menu(WidgetTester tester, String name, String action) async {
  final button = find.byTooltip('Actions for $name').first;
  await scrollTo(tester, button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

/// Lets the database finish a write the screen started: drift completes it
/// outside the test's fake time.
/// Pumps until [done] holds. A write started from the screen completes
/// outside fake time, so real time passes between tries; fails after about
/// two seconds rather than hanging.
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

/// Taps Undo and waits for its outcome to be said.
Future<void> tapUndo(WidgetTester tester) async {
  await tester.tap(find.text('Undo'));
  final outcome = find.textContaining(RegExp('^(Undone|Could not undo)'));
  await pumpUntil(tester, () => outcome.evaluate().isNotEmpty);
}

/// Saves the logging form, going through the interaction warning when the
/// other ingestions of the experience raise one.
Future<void> saveForm(WidgetTester tester) async {
  final save = find.widgetWithText(FilledButton, 'Save');
  await scrollTo(tester, save);
  await tester.tap(save);
  await tester.pumpAndSettle();
  final proceed = find.textContaining(RegExp(r'^(Continue|Log anyway)$'));
  if (proceed.evaluate().isNotEmpty) {
    await tester.tap(proceed.first);
    await tester.pumpAndSettle();
  }
  // The form closes once its save has landed.
  await pumpUntil(
    tester,
    () => find.byType(LogIngestionScreen).evaluate().isEmpty,
  );
}

Future<int> count(WidgetTester tester, AppDatabase db, String table) async =>
    (await tester.runAsync(() => countRows(db, table)))!;

/// Opens the experience on a surface tall enough that every section is
/// built (the list builds lazily).
Future<void> open(
  WidgetTester tester,
  AppDatabase db,
  String id, {
  DeviceTimeZone? zone,
  SubstanceDataset Function()? readDataset,
  List<Override> overrides = const [],
  Clock? clock,
  bool settle = true,
}) async {
  setGoldenSurface(tester, height: 4000);
  await openExperience(
    tester,
    db,
    id,
    zone: zone,
    readDataset: readDataset,
    overrides: overrides,
    clock: clock,
    settle: settle,
  );
}

final class _FallbackZone implements DeviceTimeZone {
  @override
  Future<DeviceZone> current() async => DeviceZone.utcFallback;
}

void main() {
  late AppDatabase db;
  setUpAll(initializeTimeZoneDatabase);
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  testWidgets('shows the header, every ingestion with its zone, the totals, '
      'ratings and notes (UC-03)', (tester) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);

    expect(find.text('Night at home'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Calm evening.'), findsOneWidget);
    expect(find.textContaining('(Europe/Madrid)'), findsWidgets);
    expect(find.textContaining('120 mg'), findsWidgets);
    expect(find.text('Unknown dose · Oral'), findsOneWidget);
    expect(find.text('60 mg, estimate ± 10 · Oral'), findsOneWidget);
    expect(find.text('Taken by Alex'), findsWidgets);
    expect(find.text('Planned, not taken yet'), findsOneWidget);
    // Only the first dose has them.
    expect(find.textContaining('Stomach'), findsOneWidget);
    expect(find.text('Stomach: Half full'), findsOneWidget);
    expect(find.textContaining('Notes: '), findsOneWidget);
    expect(find.text('Notes: Tested first.'), findsOneWidget);
    // Totals: the planned 40 mg is left out, the unknown dose counted, the
    // companion apart and flagged as an estimate.
    await scrollTo(tester, find.text('Total doses'));
    expect(find.text('MDMA: 120 mg'), findsOneWidget);
    expect(
      find.text('plus 1 ingestion of unknown dose, not added'),
      findsOneWidget,
    );
    expect(find.text('MDMA: 60 mg'), findsOneWidget);
    expect(find.text('includes estimated doses'), findsOneWidget);
    await scrollTo(tester, find.text('Drank water'));
    expect(find.text('++ (a clear effect)'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('now moves while the screen stays open and when the app '
      'resumes', (tester) async {
    final seeded = await seedExperience(tester, db);
    final clock = FixedClock(logNow);
    await open(tester, db, seeded.experienceId, clock: clock);
    DateTime now() =>
        tester.widget<ExperienceTimeline>(find.byType(ExperienceTimeline)).now;
    expect(now(), logNow);

    clock.advance(const Duration(minutes: 1));
    await tester.pump(currentTimeTick);
    await tester.pumpAndSettle();
    expect(now(), logNow.add(const Duration(minutes: 1)));

    clock.advance(const Duration(hours: 1));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(now(), logNow.add(const Duration(minutes: 61)));

    // A change of the journal does not wait for the next minute.
    clock.advance(const Duration(seconds: 20));
    await tester.tap(find.byTooltip(RegExp('favorite')));
    await tester.pumpAndSettle();
    expect(now(), logNow.add(const Duration(minutes: 61, seconds: 20)));
    await closeApp(tester);
  });

  testWidgets('now is read again when its tab is shown again', (tester) async {
    final seeded = await seedExperience(tester, db);
    final clock = FixedClock(logNow);
    await open(tester, db, seeded.experienceId, clock: clock);
    Future<void> show(String tab) async {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
    }

    await show('Guides');
    clock.advance(const Duration(hours: 2));
    await tester.pump(const Duration(seconds: 30));
    await show('Journal');
    expect(
      tester.widget<ExperienceTimeline>(find.byType(ExperienceTimeline)).now,
      logNow.add(const Duration(hours: 2)),
    );
    await closeApp(tester);
  });

  testWidgets('a tap next to a dialog closes none of them', (tester) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);
    for (final button in [
      'Edit title, location and notes',
      'Add rating',
      'Add timed note',
    ]) {
      await scrollTo(tester, find.text(button));
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: button);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: button);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    }
    await closeApp(tester);
  });

  testWidgets('the clock or relative time choice is kept', (tester) async {
    final seeded = await seedExperience(tester, db);
    Set<TimelineTimeMode> chosen() => tester
        .widget<SegmentedButton<TimelineTimeMode>>(
          find.byType(SegmentedButton<TimelineTimeMode>),
        )
        .selected;
    await open(tester, db, seeded.experienceId);
    expect(chosen(), {TimelineTimeMode.clock});
    await tester.tap(find.text('Relative'));
    await tester.pumpAndSettle();
    expect(chosen(), {TimelineTimeMode.relative});
    await closeApp(tester);

    await open(tester, db, seeded.experienceId);
    expect(chosen(), {TimelineTimeMode.relative});
    await closeApp(tester);
  });

  testWidgets('a time mode that cannot be kept says so and is still shown', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);
    await tester.runAsync(
      () => db.customStatement(
        'CREATE TRIGGER refuse BEFORE INSERT ON setting '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      ),
    );
    await tester.tap(find.text('Relative'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be saved. It holds'), findsOneWidget);
    expect(
      tester
          .widget<SegmentedButton<TimelineTimeMode>>(
            find.byType(SegmentedButton<TimelineTimeMode>),
          )
          .selected,
      {TimelineTimeMode.relative},
    );
    await closeApp(tester);
  });

  // UC-13: the new dataset may have renamed or removed a substance.
  testWidgets('a dose by a route the dataset does not list keeps its dose and '
      'says why it has no curve', (tester) async {
    final logged = await tester.runAsync(
      () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: 'MDMA',
          route: const DatasetRoute(AdministrationRoute.rectal),
          units: 'mg',
          dose: 120,
          startAt: logNow.subtract(const Duration(hours: 2)),
          zoneId: 'Europe/Madrid',
        ),
      ),
    );
    await open(tester, db, logged!.ingestion.experienceId);

    expect(find.textContaining('120 mg · Rectal'), findsOneWidget);
    expect(
      find.textContaining('No duration data for this substance and route.'),
      findsOneWidget,
    );
    await closeApp(tester);
  });

  testWidgets('an ingestion whose substance a dataset update removed keeps its '
      'name and dose, with no data', (tester) async {
    final seeded = await seedExperience(tester, db);
    var dataset = logDataset;
    await open(tester, db, seeded.experienceId, readDataset: () => dataset);
    expect(find.textContaining('No duration data'), findsNothing);

    // "Use now" replaces the dataset under the open screen.
    dataset = SubstanceDataset(
      schemaVersion: logDataset.schemaVersion,
      datasetVersion: SemanticVersion.parse('1.0.1'),
      attribution: const [],
      categories: const [],
      interactionGroups: const [],
      crossToleranceGroups: const [],
      substances: [
        for (final substance in logDataset.substances)
          if (substance.name != 'MDMA') substance,
      ],
    );
    ProviderScope.containerOf(tester.element(find.byType(ExperienceScreen)))
        .invalidate(activeDatasetProvider);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('MDMA'), findsWidgets);
    expect(find.textContaining('120 mg'), findsWidgets);
    expect(
      find.textContaining('No duration data for this substance and route.'),
      // The user's MDMA and Alex's, each on its own.
      findsNWidgets(2),
    );
    expect(find.textContaining('does not mean'), findsWidgets);
    expect(await count(tester, db, 'ingestion'), 4);
    await closeApp(tester);
  });

  testWidgets('an experience that does not exist says so', (tester) async {
    await open(tester, db, '019ad2a0-0000-7000-8000-0000000000e9');
    expect(
      find.text(
        'This experience is not in the journal. It may have been deleted.',
      ),
      findsOneWidget,
    );
    await closeApp(tester);
  });

  testWidgets('read problems are shown, an unreadable zone is never shown as '
      'UTC, and such an ingestion can only be deleted', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await tester.runAsync(() async {
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000008',
        experienceId: seeded.experienceId,
        substanceRef: 'Ketamine',
        route: 'insufflated',
        startAt: logNow.millisecondsSinceEpoch,
        tz: 'not a zone',
      );
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000009',
        experienceId: seeded.experienceId,
        substanceRef: ' ',
        startAt: logNow.millisecondsSinceEpoch,
      );
    });
    await open(tester, db, seeded.experienceId);

    expect(
      find.textContaining('2 entries of this experience could not be read'),
      findsOneWidget,
    );
    final ketamine = find.text('Ketamine');
    await scrollTo(tester, ketamine);
    expect(
      find.textContaining('the zone where it was logged is unknown'),
      findsOneWidget,
    );
    expect(find.textContaining('(UTC)'), findsNothing);
    await tester.tap(find.byTooltip('Actions for Ketamine'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the favorite saves at once and its undo restores it', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);

    await tester.tap(find.byTooltip('Mark as favorite'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    await tapUndo(tester);
    expect(find.byTooltip('Mark as favorite'), findsOneWidget);
    expect(find.text('Undone'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a rating is added, deleted and brought back by the undo', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);
    await scrollTo(tester, find.text('No ratings yet.'));

    await scrollTo(tester, find.text('Add rating'));
    await tester.tap(find.text('Add rating'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+++ (the full effect)'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('+++ (the full effect)'), findsOneWidget);
    expect(await count(tester, db, 'shulgin_rating'), 1);

    await menu(tester, '+++ (the full effect)', 'Delete');
    expect(await count(tester, db, 'shulgin_rating'), 0);
    expect(find.text('Deleted'), findsOneWidget);
    await tapUndo(tester);
    expect(await count(tester, db, 'shulgin_rating'), 1);
    await closeApp(tester);
  });

  testWidgets('a timed note is added and its undo removes it', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(tester, db, seeded.experienceId);

    await scrollTo(tester, find.text('Add timed note'));
    await tester.tap(find.text('Add timed note'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Add timed note')),
      findsOneWidget,
    );
    // A note says something: an empty one, or one of spaces, is refused.
    FilledButton save() =>
        tester.widget(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);
    final text = find.widgetWithText(TextField, 'Note');
    await tester.enterText(text, '   ');
    await tester.pump();
    expect(save().onPressed, isNull);
    // No color until the user picks one.
    expect(
      find.descendant(of: dialog, matching: find.text('No color')),
      findsOneWidget,
    );
    await tester.enterText(text, 'Music');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await count(tester, db, 'timed_note'), 1);
    final note = await tester.runAsync(
      () => db.select(db.timedNotes).getSingle(),
    );
    expect(note!.colorArgb, TimedNote.noColorArgb);
    await tapUndo(tester);
    expect(await count(tester, db, 'timed_note'), 0);
    await closeApp(tester);
  });

  testWidgets('a timed note is edited under its own title and keeps its '
      'stored color until another one is picked', (tester) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);
    Future<TimedNoteRow> stored() async =>
        (await tester.runAsync(() => db.select(db.timedNotes).getSingle()))!;
    final before = await stored();

    await menu(tester, 'Drank water', 'Edit');
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Edit timed note'),
      ),
      findsOneWidget,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Note'),
      'Drank a glass of water',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await pumpUntil(
      tester,
      () => find.text('Drank a glass of water').evaluate().isNotEmpty,
    );

    final after = await stored();
    expect(after.noteText, 'Drank a glass of water');
    expect(after.colorArgb, before.colorArgb);
    Color? marker() =>
        tester.widget<Icon>(find.byIcon(Icons.sticky_note_2_outlined)).color;
    final scheme = Theme.of(
      tester.element(find.byIcon(Icons.sticky_note_2_outlined)),
    ).colorScheme;
    expect(marker(), substanceStrokeOn(scheme, before.colorArgb));

    Future<void> pick(String color) async {
      await menu(tester, 'Drank a glass of water', 'Edit');
      await tester.tap(find.byType(NoteColorTile));
      await tester.pumpAndSettle();
      final chip = find.widgetWithText(ChoiceChip, color);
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
      // The hues of a note stand for no class.
      expect(find.text('Entactogen'), findsNothing);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NoteColorTile, color), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await pick('Teal');
    expect((await stored()).colorArgb, SubstanceColor.teal.argb);
    expect(marker(), substanceStrokeOn(scheme, SubstanceColor.teal.argb));
    await pick('No color');
    expect((await stored()).colorArgb, TimedNote.noColorArgb);
    expect(marker(), scheme.onSurfaceVariant);
    await closeApp(tester);
  });

  testWidgets('custom substances or units that cannot be read are said', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    await open(
      tester,
      db,
      seeded.experienceId,
      overrides: [
        customUnitsProvider.overrideWith(
          (ref) => Stream.error(StateError('unreadable')),
        ),
      ],
    );

    expect(
      find.textContaining('custom substances or units could not all be read'),
      findsOneWidget,
    );
    await closeApp(tester);
  });

  testWidgets('a custom substance that cannot be named is never shown by its '
      'identifier', (tester) async {
    final seeded = await seedExperience(tester, db, withExtras: false);
    // A custom substance deleted or never imported: no row names it.
    const missing = '019ad2a0-0000-7000-8000-00000000c0de';
    await tester.runAsync(
      () => insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000010',
        experienceId: seeded.experienceId,
        substanceRef: missing,
        startAt: logNow
            .subtract(const Duration(minutes: 90))
            .millisecondsSinceEpoch,
      ),
    );
    await open(tester, db, seeded.experienceId);

    expect(
      find.text('Custom substance …c0de (name unavailable)'),
      findsWidgets,
    );
    expect(find.textContaining(missing), findsNothing);
    await closeApp(tester);
  });

  testWidgets('without any known zone, times follow the system clock and a '
      'fallback device zone is not used', (tester) async {
    const experienceId = '019ad2a0-0000-7000-8000-000000000001';
    await tester.runAsync(() async {
      await insertRawExperience(db, experienceId);
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-000000000002',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: logNow.millisecondsSinceEpoch,
        tz: 'not a zone',
      );
    });
    await open(tester, db, experienceId, zone: _FallbackZone());

    final name = logNow.toLocal().timeZoneName;
    expect(
      find.text(
        'Neither a zone of this experience nor this '
        "device's zone could be read: times are shown on this device's clock "
        '($name), with its daylight saving changes.',
      ),
      findsOneWidget,
    );
    await closeApp(tester);
  });

  testWidgets('deleting one ingestion is undone with its identifier', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);

    await menu(tester, 'MDMA', 'Delete');
    expect(await count(tester, db, 'ingestion'), 3);
    await tapUndo(tester);
    expect(await count(tester, db, 'ingestion'), 4);
    final ids = await tester.runAsync(
      () => db.select(db.ingestions).map((row) => row.id).get(),
    );
    expect(ids, contains(seeded.firstId));
    await closeApp(tester);
  });

  testWidgets('deleting the last ingestion asks, deletes the experience, '
      'leaves the screen, and the undo restores everything', (tester) async {
    final seeded = await seedExperience(tester, db);
    await tester.runAsync(
      () => (db.delete(
        db.ingestions,
      )..where((t) => t.id.equals(seeded.firstId).not())).go(),
    );
    await open(tester, db, seeded.experienceId);

    await menu(tester, 'MDMA', 'Delete');
    expect(find.text('Delete the experience?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await count(tester, db, 'experience'), 1);

    await menu(tester, 'MDMA', 'Delete');
    await tester.tap(find.text('Delete experience'));
    await tester.pumpAndSettle();
    expect(await count(tester, db, 'experience'), 0);
    expect(find.byType(ExperienceScreen), findsNothing);
    expect(find.text('Experience deleted'), findsOneWidget);

    await tapUndo(tester);
    expect(await count(tester, db, 'experience'), 1);
    expect(await count(tester, db, 'ingestion'), 1);
    expect(await count(tester, db, 'shulgin_rating'), 1);
    expect(await count(tester, db, 'timed_note'), 1);
    await closeApp(tester);
  });

  testWidgets('the menu deletes the whole experience without a question, '
      'leaves the screen, and the undo restores everything', (tester) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);
    final doses = await count(tester, db, 'ingestion');

    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete experience'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(await count(tester, db, 'experience'), 0);
    expect(await count(tester, db, 'ingestion'), 0);
    expect(find.byType(ExperienceScreen), findsNothing);
    expect(find.text('Experience deleted'), findsOneWidget);

    await tapUndo(tester);
    expect(find.text('Undone'), findsOneWidget);
    expect(await count(tester, db, 'experience'), 1);
    expect(await count(tester, db, 'ingestion'), doses);
    expect(await count(tester, db, 'shulgin_rating'), 1);
    expect(await count(tester, db, 'timed_note'), 1);
    await closeApp(tester);
  });

  testWidgets('a whole delete that fails says so and keeps the screen', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db);
    await tester.runAsync(
      () => db.customStatement(
        'CREATE TRIGGER refuse BEFORE DELETE ON experience '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      ),
    );
    await open(tester, db, seeded.experienceId);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete experience'));
    await tester.pumpAndSettle();
    expect(find.text('Could not delete. Nothing was deleted.'), findsOneWidget);
    expect(find.byType(ExperienceScreen), findsOneWidget);
    expect(await count(tester, db, 'experience'), 1);
    await closeApp(tester);
  });

  testWidgets('a write that fails says so and changes nothing', (tester) async {
    final seeded = await seedExperience(tester, db);
    await tester.runAsync(
      () => db.customStatement(
        'CREATE TRIGGER refuse BEFORE UPDATE ON experience '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      ),
    );
    await open(tester, db, seeded.experienceId);

    await tester.tap(find.byTooltip('Mark as favorite'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Nothing was changed.'), findsOneWidget);
    expect(find.byTooltip('Mark as favorite'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an ingestion is edited in the logging form, which keeps its '
      'values, and the undo writes them back', (tester) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);

    await menu(tester, 'MDMA', 'Edit');
    expect(find.byType(LogIngestionScreen), findsOneWidget);
    expect(find.text('Edit ingestion'), findsOneWidget);
    final dose = find.widgetWithText(TextField, 'Dose');
    expect(tester.widget<TextField>(dose).controller!.text, '120');
    await tester.enterText(dose, '100');
    await tester.pump();
    await saveForm(tester);
    expect(find.byType(LogIngestionScreen), findsNothing);
    Future<double?> storedDose() => tester.runAsync<double?>(
      () =>
          (db.select(db.ingestions)..where((t) => t.id.equals(seeded.firstId)))
              .map<double?>((row) => row.dose)
              .getSingle(),
    );
    expect(await storedDose(), 100);
    await tapUndo(tester);
    expect(await storedDose(), 120);
    await closeApp(tester);
  });

  testWidgets('an edit stores the one spelling of a companion already '
      'stored (ADR 0038)', (tester) async {
    final seeded = await seedExperience(tester, db);
    await open(tester, db, seeded.experienceId);

    await menu(tester, 'MDMA', 'Edit');
    final consumer = find.widgetWithText(TextField, 'Taken by');
    await tester.ensureVisible(consumer);
    await tester.enterText(consumer, '  alex  ');
    await tester.pump();
    await saveForm(tester);
    expect(find.byType(LogIngestionScreen), findsNothing);
    final stored = await tester.runAsync(
      () =>
          (db.select(db.ingestions)..where((t) => t.id.equals(seeded.firstId)))
              .map((row) => row.consumerName)
              .getSingle(),
    );
    expect(stored, 'Alex');
    await closeApp(tester);
  });

  testWidgets('editing an ingestion in an archived custom unit keeps the '
      'unit, so the dose keeps its meaning', (tester) async {
    final unitId = await tester.runAsync(() async {
      final units = CustomSubstanceRepository(db, clock: FixedClock(logNow));
      final unit = await units.createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 100,
      );
      await IngestionRepository(database: db, clock: FixedClock(logNow)).log(
        IngestionDraft(
          substanceRef: 'MDMA',
          route: const DatasetRoute(AdministrationRoute.oral),
          units: 'mg',
          dose: 2,
          customUnitId: unit.id,
          startAt: logNow.subtract(const Duration(hours: 1)),
          zoneId: 'Europe/Madrid',
        ),
      );
      await units.updateUnit(
        CustomUnit(
          id: unit.id,
          substanceRef: unit.substanceRef,
          name: unit.name,
          unit: unit.unit,
          dosePerUnit: unit.dosePerUnit,
          createdAt: unit.createdAt,
          archived: true,
        ),
      );
      return unit.id;
    });
    final experienceId = (await tester.runAsync(
      () => db.select(db.experiences).map((row) => row.id).getSingle(),
    ))!;
    await open(tester, db, experienceId);
    expect(find.text('2 × blue pill · Oral'), findsOneWidget);

    await menu(tester, 'MDMA', 'Edit');
    expect(find.text('blue pill'), findsOneWidget);
    await saveForm(tester);
    final row = (await tester.runAsync(
      () => db.select(db.ingestions).getSingle(),
    ))!;
    expect(row.customUnitId, unitId);
    expect(row.dose, 2);
    await closeApp(tester);
  });

  testWidgets('waits for the custom units before it shows a dose', (
    tester,
  ) async {
    final seeded = await seedExperience(tester, db);
    final units = StreamController<JournalRead<CustomUnit>>();
    // Not awaited: without a listener it never ends.
    addTearDown(() => unawaited(units.close()));
    await open(
      tester,
      db,
      seeded.experienceId,
      settle: false,
      overrides: [customUnitsProvider.overrideWith((ref) => units.stream)],
    );
    expect(find.textContaining('120 mg'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    units.add(JournalRead<CustomUnit>(const []));
    await tester.pumpAndSettle();
    expect(find.textContaining('120 mg'), findsWidgets);
    await closeApp(tester);
  });

  group('a dose in a custom unit on the timeline', () {
    Future<void> openWithUnit(
      WidgetTester tester,
      double? dosePerUnit, {
      List<Override> overrides = const [],
    }) async {
      await tester.runAsync(() async {
        final units = CustomSubstanceRepository(db, clock: FixedClock(logNow));
        final unit = await units.createUnit(
          substanceRef: 'MDMA',
          name: 'blue pill',
          unit: 'pill',
          dosePerUnit: dosePerUnit,
        );
        await IngestionRepository(database: db, clock: FixedClock(logNow)).log(
          IngestionDraft(
            substanceRef: 'MDMA',
            route: const DatasetRoute(AdministrationRoute.oral),
            units: 'mg',
            dose: 2,
            customUnitId: unit.id,
            startAt: logNow.subtract(const Duration(hours: 2)),
            zoneId: 'Europe/Madrid',
          ),
        );
      });
      final experienceId = (await tester.runAsync(
        () => db.select(db.experiences).map((row) => row.id).getSingle(),
      ))!;
      await open(tester, db, experienceId, overrides: overrides);
    }

    testWidgets('whose unit is not found is never a count of mg, in the dose '
        'nor in the total', (tester) async {
      await openWithUnit(
        tester,
        50,
        overrides: [
          customUnitsProvider.overrideWith(
            (ref) => Stream.value(JournalRead<CustomUnit>(const [])),
          ),
        ],
      );
      const dose = '2 × a custom unit that could not be found';
      expect(find.text('$dose · Oral'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('MDMA: $dose'), 200);
      expect(find.text('MDMA: $dose'), findsOneWidget);
      expect(find.textContaining('× mg'), findsNothing);
      await closeApp(tester);
    });

    /// The timeline's readout one step after now.
    Future<String> readout(WidgetTester tester) async {
      final plot = find.semantics.byAction(SemanticsAction.increase);
      tester.semantics.increase(plot);
      await tester.pump();
      return plot.evaluate().single.value;
    }

    testWidgets('is read through its dose per unit', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await openWithUnit(tester, 50);
        expect(await readout(tester), contains('Equivalent dose: 100 mg'));
      } finally {
        handle.dispose();
      }
      await closeApp(tester);
    });

    testWidgets('stays unknown without a dose per unit', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await openWithUnit(tester, null);
        expect(await readout(tester), contains('Equivalent dose: unknown'));
      } finally {
        handle.dispose();
      }
      await closeApp(tester);
    });
  });

  testWidgets('a blank stored name is the user, never a companion, and a '
      'stored name is shown cleaned (ADR 0038)', (tester) async {
    const experienceId = '019ad2a0-0000-7000-8000-0000000000e1';
    await tester.runAsync(() async {
      await insertRawExperience(db, experienceId);
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000000a1',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: logNow
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch,
        consumerName: '   ',
      );
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000000a4',
        experienceId: experienceId,
        substanceRef: 'MDMA',
        startAt: logNow
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch,
        consumerName: '  Alex   ',
      );
    });
    await open(tester, db, experienceId);
    expect(find.text('Me'), findsOneWidget);
    // The ingestion and the totals header.
    expect(find.text('Taken by Alex'), findsNWidgets(2));
    expect(find.textContaining(RegExp(r'^Taken by\s*$')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('an ingestion and the totals show a companion with the '
      "journal's spelling, counted over every row (ADR 0038)", (tester) async {
    const opened = '019ad2a0-0000-7000-8000-0000000000e3';
    const other = '019ad2a0-0000-7000-8000-0000000000e4';
    final startAt = logNow
        .subtract(const Duration(hours: 1))
        .millisecondsSinceEpoch;
    await tester.runAsync(() async {
      await insertRawExperience(db, opened);
      await insertRawExperience(db, other);
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000002a0',
        experienceId: opened,
        substanceRef: 'MDMA',
        startAt: startAt,
        consumerName: 'ALEX',
      );
      // Ten rows of "Alex" elsewhere in the journal.
      for (var i = 0; i < 10; i++) {
        await insertRawIngestion(
          db,
          id: '019ad2a0-0000-7000-8000-0000000002b$i',
          experienceId: other,
          substanceRef: 'MDMA',
          startAt: startAt - Duration.millisecondsPerDay * 30,
          consumerName: 'Alex',
        );
      }
    });
    await open(tester, db, opened);
    // The ingestion and the totals header.
    expect(find.text('Taken by Alex'), findsNWidgets(2));
    expect(find.text('Taken by ALEX'), findsNothing);
    // The timeline's legend (docs/adr/0031-timeline-painter.md, Series).
    expect(find.text('1. MDMA, Oral, taken by Alex'), findsOneWidget);
    await closeApp(tester);
  });
}
