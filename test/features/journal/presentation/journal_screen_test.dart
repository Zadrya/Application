// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_list_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/presentation/calendar_screen.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

import '../../substances/presentation/screen_dataset.dart';

import 'journal_list_test_support.dart';

/// The titles of the cards, top to bottom.
List<String> cardTitles(WidgetTester tester) => [
  for (final card in tester.widgetList<Card>(
    find.descendant(of: find.byType(ListView), matching: find.byType(Card)),
  ))
    if (find
        .descendant(
          of: find.byWidget(card),
          matching: find.byType(MergeSemantics),
        )
        .evaluate()
        .isNotEmpty)
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byWidget(card),
              matching: find.byType(Text),
            ),
          )
          .first
          .data!,
];

Future<void> search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pump();
}

void main() {
  setUpAll(initializeTimeZoneDatabase);

  testWidgets('favorites on top, then newest first, with what each card '
      'shows', (tester) async {
    final handle = tester.ensureSemantics();
    final db = calendarDatabase();
    await seedJournal(db);
    await pumpJournal(tester, db);

    expect(cardTitles(tester), [
      'Ayahuasca ceremony',
      'Untitled experience',
      'Night out',
      'Quiet evening',
    ]);
    expect(
      find.text('Sat, Dec 5, 2026, 10:00 PM (Europe/Madrid)'),
      findsOneWidget,
    );
    expect(
      find.text('Tue, Dec 8, 2026, 3:00 AM (America/New_York)'),
      findsOneWidget,
    );
    expect(find.text('Caffeine, MDMA'), findsOneWidget);
    expect(find.text('1 planned dose'), findsOneWidget);
    expect(find.text('Ayahuasca, Blue Lotus tea'), findsOneWidget);
    // The star is not the only cue: the card says "Favorite".
    expect(
      tester
          .getSemantics(
            find.ancestor(
              of: find.text('Ayahuasca ceremony'),
              matching: find.byType(MergeSemantics),
            ),
          )
          .label,
      contains('Favorite'),
    );
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a card opens its experience, and Back returns to the list', (
    tester,
  ) async {
    final db = calendarDatabase();
    await seedJournal(db);
    await pumpJournal(tester, db);

    await tester.tap(find.text('Night out'));
    await tester.pumpAndSettle();
    expect(find.byType(ExperienceScreen), findsOneWidget);
    expect(find.byType(JournalScreen), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ExperienceScreen), findsNothing);
    expect(find.text('Night out'), findsOneWidget);
  });

  testWidgets('a tap on a card opens its experience', (tester) async {
    final db = calendarDatabase();
    await seedJournal(db);
    final opened = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeDatasetProvider.overrideWith((ref) async => screenDataset),
        ],
        child: MaterialApp(
          localizationsDelegates: ZadryaApp.localizationsDelegates,
          home: JournalScreen(
            onLog: () {},
            onOpenCalendar: () {},
            onOpenExperience: opened.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Night out'));
    expect(opened, [testId('e', 1)]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('the "+" button logs and the app bar opens the calendar', (
    tester,
  ) async {
    final db = calendarDatabase();
    await pumpJournal(tester, db);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(LogIngestionScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open the calendar'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
  });

  testWidgets('an empty journal says so, without a search field', (
    tester,
  ) async {
    final db = calendarDatabase();
    await pumpJournal(tester, db);
    expect(
      find.text('Nothing logged yet. Tap + to log an ingestion.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });

  group('search', () {
    testWidgets('by an alias, accents ignored, every word required', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      await seedJournal(db);
      await pumpJournal(tester, db);

      await search(tester, 'molly');
      expect(cardTitles(tester), ['Night out']);
      expect(find.text('1 experience matches'), findsOneWidget);

      await search(tester, 'nandu');
      expect(cardTitles(tester), ['Ayahuasca ceremony']);

      await search(tester, 'night ketamine');
      expect(cardTitles(tester), isEmpty);
      expect(find.text('No experience matches your search.'), findsOneWidget);

      await search(tester, 'e');
      expect(find.text('4 experiences match'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear the search'));
      await tester.pump();
      expect(cardTitles(tester), hasLength(4));
      handle.dispose();
    });

    testWidgets('typing builds no index again and never waits, over 2000 '
        'experiences', (tester) async {
      final db = calendarDatabase();
      await db.batch((batch) {
        for (var i = 0; i < 2000; i++) {
          final id = testId('e', 1000 + i);
          final at = calendarNow.subtract(Duration(hours: 4 * (i + 1)));
          batch
            ..insert(
              db.experiences,
              ExperiencesCompanion.insert(
                id: id,
                title: Value('Evening $i'),
                isFavorite: Value(i % 100 == 0),
                createdAt: 0,
                sortAt: at.millisecondsSinceEpoch,
              ),
            )
            ..insert(
              db.ingestions,
              IngestionsCompanion.insert(
                id: testId('b', i),
                experienceId: id,
                substanceRef: const ['Caffeine', 'MDMA', 'Ketamine'][i % 3],
                route: 'oral',
                units: 'mg',
                startAt: at.millisecondsSinceEpoch,
                tz: 'Europe/Madrid',
              ),
            );
        }
      });
      await pumpJournal(tester, db);
      JournalListSource? source() =>
          ProviderScope.containerOf(tester.element(find.byType(JournalScreen)))
              .read(journalListSourceProvider)
              .value;
      final before = source();
      expect(before, isNotNull);
      expect(cardTitles(tester).first, 'Evening 0');

      for (final query in ['m', 'mo', 'mol', 'moll', 'molly', 'molly 1999']) {
        await search(tester, query);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
      // Evening 1999 is MDMA, whose alias is Molly.
      expect(cardTitles(tester), ['Evening 1999']);
      await search(tester, 'molly 1998');
      expect(cardTitles(tester), isEmpty);
      // The same source: typing built no index again.
      expect(identical(source(), before), isTrue);
    });
  });

  group('states', () {
    testWidgets('loading', (tester) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      await pumpJournal(
        tester,
        db,
        settle: false,
        overrides: [
          journalListSourceProvider.overrideWith(
            (ref) => Completer<JournalListSource>().future,
          ),
        ],
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.bySemanticsLabel('Loading your journal'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a read that fails says so and tries again', (tester) async {
      final db = calendarDatabase();
      await seedJournal(db);
      var attempts = 0;
      await pumpJournal(
        tester,
        db,
        overrides: [
          experiencesProvider.overrideWith(
            (ref) => attempts++ == 0
                ? Stream.error(StateError('locked'))
                : ref.watch(experienceRepositoryProvider).watchAll(),
          ),
        ],
      );
      expect(
        find.text(
          'Your journal could not be read, so it is not shown. '
          'It may not be empty.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Nothing logged yet. Tap + to log an ingestion.'),
        findsNothing,
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), hasLength(4));
    });

    testWidgets('a read that fails after data shows the failure, not the '
        'outdated list', (tester) async {
      final db = calendarDatabase();
      final reads = StreamController<JournalRead<Experience>>();
      addTearDown(reads.close);
      await pumpJournal(
        tester,
        db,
        settle: false,
        overrides: [experiencesProvider.overrideWith((ref) => reads.stream)],
      );
      reads.add(
        JournalRead([
          Experience(
            id: testId('e', 1),
            createdAt: DateTime.utc(2026),
            sortAt: DateTime.utc(2026, 12, 5, 21),
            title: 'Night out',
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(cardTitles(tester), ['Night out']);

      reads.addError(StateError('locked'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your journal could not be read, so it is not shown. '
          'It may not be empty.',
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Night out'), findsNothing);
    });

    testWidgets('rows that cannot be read are counted, an unreadable zone '
        'is not shown as UTC fact, and a nameless substance is named so', (
      tester,
    ) async {
      final db = calendarDatabase();
      await seedJournal(db);
      await seedProblems(db);
      await pumpJournal(tester, db);
      expect(
        find.text(
          '2 entries could not be read. They are not shown and the '
          'search cannot find them.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Thu, Dec 10, 2026, 12:00 PM UTC (time zone unknown)'),
        findsOneWidget,
      );
      expect(
        find.text('Custom substance …0002 (name unavailable)'),
        findsOneWidget,
      );

      await search(tester, 'custom');
      expect(
        find.text(
          'No readable experience matches your search. Some entries '
          'could not be read (see above).',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a zone the time zone database does not know is not shown '
        'as UTC fact', (tester) async {
      final db = calendarDatabase();
      final e = await addListExperience(
        db,
        1,
        sortAt: '2026-12-10T12:00:00Z',
        title: 'Far away',
      );
      await addListIngestion(
        db,
        e,
        'Kava',
        '2026-12-10T12:00:00Z',
        zone: 'Mars/Olympus_Mons',
      );
      await pumpJournal(tester, db);
      expect(
        find.text('Thu, Dec 10, 2026, 12:00 PM UTC (time zone unknown)'),
        findsOneWidget,
      );
      expect(find.textContaining('Mars/Olympus_Mons'), findsNothing);
    });

    testWidgets('custom substances that cannot be read keep the list, '
        'named as unavailable', (tester) async {
      final db = calendarDatabase();
      await seedJournal(db);
      await pumpJournal(
        tester,
        db,
        overrides: [
          customSubstancesProvider.overrideWith(
            (ref) => Stream.error(StateError('locked')),
          ),
        ],
      );
      expect(cardTitles(tester), hasLength(4));
      expect(
        find.text(
          'The names of your custom substances could not be read, so they '
          'are not shown and the search cannot find them.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Ayahuasca, Custom substance …0001 (name unavailable)'),
        findsOneWidget,
      );
      await search(tester, 'lotus');
      expect(cardTitles(tester), isEmpty);
      await search(tester, 'ayahuasca');
      expect(cardTitles(tester), ['Ayahuasca ceremony']);
    });

    testWidgets('the list never waits for the dataset, and finds aliases '
        'once it arrives', (tester) async {
      final catalog = Completer<SubstanceCatalog>();
      final db = calendarDatabase();
      await seedJournal(db);
      await pumpJournal(
        tester,
        db,
        settle: false,
        overrides: [
          substanceCatalogProvider.overrideWith((ref) => catalog.future),
        ],
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(cardTitles(tester), hasLength(4));
      // Still loading is not a failure: no notice.
      expect(
        find.textContaining('The substance data could not be read'),
        findsNothing,
      );
      await tester.enterText(find.byType(TextField), 'molly');
      await tester.pump();
      expect(cardTitles(tester), isEmpty);

      catalog.complete(SubstanceCatalog(screenDataset));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), ['Night out']);
    });

    testWidgets('custom substance names that cannot be read can be read '
        'again from the notice', (tester) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      await seedJournal(db);
      var reads = 0;
      await pumpJournal(
        tester,
        db,
        overrides: [
          customSubstancesProvider.overrideWith(
            (ref) => ++reads == 1
                ? Stream.error(StateError('locked'))
                : Stream.value(JournalRead<CustomSubstance>(const [])),
          ),
        ],
      );
      final notice = find.textContaining(
        'The names of your custom substances could not be read',
      );
      expect(notice, findsOneWidget);
      final retry = find.widgetWithText(TextButton, 'Try again');
      expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(notice, findsNothing);
      expect(find.widgetWithText(TextButton, 'Try again'), findsNothing);
      expect(cardTitles(tester), hasLength(4));
      handle.dispose();
    });

    testWidgets('a dataset read that fails after data loses the aliases and '
        'says so, never keeping the old ones', (tester) async {
      final db = calendarDatabase();
      await seedJournal(db);
      var reads = 0;
      await pumpJournal(
        tester,
        db,
        overrides: [
          substanceCatalogProvider.overrideWith(
            (ref) async => ++reads == 1
                ? SubstanceCatalog(screenDataset)
                : throw StateError('unreadable'),
          ),
        ],
      );
      await search(tester, 'molly');
      expect(cardTitles(tester), ['Night out']);

      // In Riverpod 3 the error keeps the old catalog as its value.
      ProviderScope.containerOf(tester.element(find.byType(JournalScreen)))
          .invalidate(substanceCatalogProvider);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(
        find.textContaining('The substance data could not be read'),
        findsOneWidget,
      );
      await search(tester, 'molly');
      expect(cardTitles(tester), isEmpty);
      await search(tester, 'mdma');
      expect(cardTitles(tester), ['Night out']);
    });

    testWidgets('a dataset that cannot be read loses only the aliases', (
      tester,
    ) async {
      final db = calendarDatabase();
      await seedJournal(db);
      await pumpJournal(
        tester,
        db,
        overrides: [
          substanceCatalogProvider.overrideWith(
            (ref) => Future.error(StateError('unreadable')),
          ),
        ],
      );
      expect(
        find.textContaining('The substance data could not be read'),
        findsOneWidget,
      );
      await search(tester, 'mdma');
      expect(cardTitles(tester), ['Night out']);
      await search(tester, 'molly');
      expect(cardTitles(tester), isEmpty);
    });
  });
}
