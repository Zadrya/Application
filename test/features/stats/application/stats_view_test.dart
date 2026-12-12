// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/tolerance/tolerance_model.dart';

import '../../journal/data/journal_test_support.dart';
import '../stats_test_data.dart';

StatsSources sourcesOf(
  List<Ingestion> ingestions, {
  List<ReadProblem> problems = const [],
  List<String> companions = const ['Alex'],
  String zone = 'Europe/Madrid',
  bool zoneIsFallback = false,
  DateTime? now,
}) => StatsSources(
  journal: StatsJournal(
    ingestions: JournalRead(ingestions, problems),
    customSubstances: JournalRead([customHerb]),
    customUnits: JournalRead([spoon]),
    companions: companions,
    catalog: SubstanceCatalog(statsDataset),
  ),
  now: now ?? statsNow,
  deviceZoneId: zone,
  deviceZoneIsFallback: zoneIsFallback,
);

void main() {
  setUpAll(initializeTimeZoneDatabase);

  group('civilDateIn (the calendar rule, ADR 0021)', () {
    test('places an instant on its date in the zone it was logged in', () {
      // 23:30 UTC on 31 December is 00:30 on 1 January in Madrid.
      final placed = civilDateIn(
        DateTime.utc(2026, 12, 31, 23, 30),
        'Europe/Madrid',
      );
      expect(placed.date, DateTime.utc(2027));
      expect(placed.resolved, isTrue);
    });

    test('places an unknown zone on its UTC date and reports it', () {
      final placed = civilDateIn(
        DateTime.utc(2026, 12, 31, 23, 30),
        'Mars/Olympus',
      );
      expect(placed.date, DateTime.utc(2026, 12, 31));
      expect(placed.resolved, isFalse);
    });
  });

  group('statsOverview (ADR 0033)', () {
    test('today is the device zone date, and its bar is in progress', () {
      // 23:30 UTC on 11 December is already the 12th in Madrid.
      final sources = sourcesOf(
        statsIngestions,
        now: DateTime.utc(2026, 12, 11, 23, 30),
      );
      expect(sources.today(), DateTime.utc(2026, 12, 12));
      final overview = statsOverview(
        sources,
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
        year: 2026,
      );
      expect(overview.period.bucketStarts.last, DateTime.utc(2026, 12, 12));
      expect(overview.partialBar, 29);
    });

    test('counts only the chosen consumer, never planned doses', () {
      final sources = sourcesOf(statsIngestions);
      final mine = statsOverview(
        sources,
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
        year: 2026,
      );
      final mdma = mine.substances.firstWhere((s) => s.substanceRef == 'MDMA');
      // The 20 November estimate, and the dose and redose of 10 and 11
      // December (the redose falls on 11 December in Madrid), not Alex's
      // dose nor the planned one.
      expect(mdma.ingestionCount, 3);
      expect(mdma.experienceCount, 2);
      final alex = statsOverview(
        sources,
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
        year: 2026,
        consumer: 'Alex',
      );
      expect(alex.substances.single.ingestionCount, 1);
    });

    test('a custom unit is a total of its own, never added to grams', () {
      final overview = statsOverview(
        sourcesOf(statsIngestions),
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
        year: 2026,
      );
      final herb = overview.substances.firstWhere(
        (s) => s.substanceRef == customHerb.id,
      );
      expect(herb.totals, hasLength(2));
      expect(herb.totals.first.customUnitId, isNull);
      expect(herb.totals.first.amount, 3);
      expect(herb.totals.last.customUnitId, spoon.id);
      expect(herb.totals.last.amount, 2);
    });

    test('a past calendar year shows all its months, none in progress', () {
      final overview = statsOverview(
        sourcesOf([
          ...statsIngestions,
          statsIngestion(60, 'MDMA', DateTime.utc(2025, 5, 1, 20), dose: 90),
        ]),
        kind: StatsPeriodKind.calendarYear,
        firstWeekday: DateTime.monday,
        year: 2025,
      );
      expect(overview.year, 2025);
      expect(overview.years, [2026, 2025]);
      expect(overview.partialBar, isNull);
      expect(overview.barCount, 12);
      expect(overview.substances.single.ingestionCount, 1);
    });

    test('a year without doses falls back to the newest year', () {
      final overview = statsOverview(
        sourcesOf(statsIngestions),
        kind: StatsPeriodKind.calendarYear,
        firstWeekday: DateTime.monday,
        year: 2020,
      );
      expect(overview.year, 2026);
    });

    test('the current calendar year ends at the current month', () {
      // 15 March 2026: January, February and March (in progress) only.
      final overview = statsOverview(
        sourcesOf(statsIngestions, now: DateTime.utc(2026, 3, 15, 12)),
        kind: StatsPeriodKind.calendarYear,
        firstWeekday: DateTime.monday,
      );
      expect(overview.partialBar, 2);
      expect(overview.barCount, 3);
      // The other periods always show every bar.
      final days = statsOverview(
        sourcesOf(statsIngestions, now: DateTime.utc(2026, 3, 15, 12)),
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
      );
      expect(days.barCount, 30);
    });

    test('weeks start on the locale weekday given', () {
      final overview = statsOverview(
        sourcesOf(statsIngestions),
        kind: StatsPeriodKind.last26Weeks,
        firstWeekday: DateTime.sunday,
        year: 2026,
      );
      // Friday 11 December 2026: its week starts on Sunday 6 December.
      expect(overview.period.bucketStarts.last, DateTime.utc(2026, 12, 6));
      expect(overview.partialBar, 25);
    });

    test('counts the doses placed by an unknown zone, in the period only', () {
      final ingestions = [
        Ingestion(
          id: statsId(50),
          experienceId: statsId(1050),
          substanceRef: 'MDMA',
          route: statsIngestions.first.route,
          units: 'mg',
          startAt: DateTime.utc(2026, 12, 1, 12),
          zoneId: 'Mars/Olympus',
        ),
        Ingestion(
          id: statsId(51),
          experienceId: statsId(1051),
          substanceRef: 'MDMA',
          route: statsIngestions.first.route,
          units: 'mg',
          startAt: DateTime.utc(2025, 1, 1, 12),
          zoneId: 'Mars/Olympus',
        ),
      ];
      final overview = statsOverview(
        sourcesOf(ingestions),
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
        year: 2026,
      );
      expect(overview.unresolvedZoneCount, 1);
    });
  });

  group('StatsSources', () {
    test('lists the years from the first dose to today, newest first', () {
      expect(sourcesOf(statsIngestions).years(null), [2026]);
      expect(sourcesOf(const []).years(null), [2026]);
    });

    test('counts every read problem of the three reads', () {
      final sources = sourcesOf(
        statsIngestions,
        problems: [ZoneReadAsUtc(statsId(1)), ZoneReadAsUtc(statsId(2))],
      );
      expect(sources.problemCount, 2);
    });

    test('finds custom substances and units, null when missing', () {
      final sources = sourcesOf(statsIngestions);
      expect(sources.customSubstance(customHerb.id), customHerb);
      expect(sources.customSubstance(statsId(999)), isNull);
      expect(sources.customUnit(spoon.id), spoon);
      expect(sources.customUnit(statsId(999)), isNull);
    });
  });

  group('history and classes', () {
    test('the history is newest first, with the time since the previous', () {
      final history = historyNewestFirst(sourcesOf(statsIngestions), 'MDMA');
      expect(history.first.ingestion.id, statsId(6));
      expect(
        history.first.sincePrevious,
        const Duration(hours: 2, minutes: 30),
      );
      expect(history.last.sincePrevious, isNull);
      expect(history, hasLength(5));
    });

    test('a substance lists its cross-tolerance classes by name', () {
      final sources = sourcesOf(statsIngestions);
      expect(crossToleranceClassesOf(sources, 'MDMA'), [
        (id: 'serotonergic', name: 'Serotonergic'),
      ]);
      expect(crossToleranceClassesOf(sources, 'Ketamine'), isEmpty);
      expect(crossToleranceClassName(sources, 'serotonergic'), 'Serotonergic');
      expect(crossToleranceClassName(sources, 'nope'), isNull);
    });
  });

  group('companions (folded as logging folds them)', () {
    test("each companion shows the journal's spelling, counted per row, "
        'not the spelling of the rows at hand', () {
      final sources = sourcesOf(
        [
          for (var i = 0; i < 3; i++)
            statsIngestion(
              80 + i,
              'MDMA',
              DateTime.utc(2026, 12, 1 + i, 20),
              consumer: 'ALEX',
            ),
          statsIngestion(
            84,
            'MDMA',
            DateTime.utc(2026, 12, 5, 20),
            consumer: '  Bo ',
          ),
        ],
        // The default list is the journal's: as for ten rows of "Alex" and
        // one of "ALEX" (test/features/journal/data/).
      );
      expect(sources.companions, ['Alex', 'Bo']);
      expect({for (final i in sources.items) i.consumerName}, {'Alex', 'Bo'});
    });

    test('the filter counts every spelling of one companion', () {
      final sources = sourcesOf(
        [
          statsIngestion(
            70,
            'MDMA',
            DateTime.utc(2026, 12, 1, 20),
            consumer: 'Alex',
          ),
          statsIngestion(
            71,
            'MDMA',
            DateTime.utc(2026, 12, 2, 20),
            consumer: 'alex ',
          ),
          statsIngestion(
            72,
            'MDMA',
            DateTime.utc(2026, 12, 3, 20),
            consumer: 'ALEX',
            experience: 2,
          ),
        ],
        companions: const ['Alex', 'alex ', 'ALEX'],
      );
      expect(sources.companions, ['ALEX']);
      final overview = statsOverview(
        sources,
        kind: StatsPeriodKind.last30Days,
        firstWeekday: DateTime.monday,
        consumer: 'ALEX',
      );
      expect(overview.substances.single.ingestionCount, 3);
      expect(
        historyNewestFirst(sources, 'MDMA', consumer: 'ALEX'),
        hasLength(3),
      );
    });
  });

  group('device zone', () {
    test('a zone the database does not know is not resolved', () {
      final sources = sourcesOf(const [], zone: 'Mars/Olympus');
      expect(sources.deviceZoneResolved(), isFalse);
      expect(sources.today(), DateTime.utc(2026, 12, 11));
      expect(sourcesOf(const []).deviceZoneResolved(), isTrue);
      expect(
        sourcesOf(
          const [],
          zone: 'UTC',
          zoneIsFallback: true,
        ).deviceZoneResolved(),
        isFalse,
      );
    });
  });

  group('toleranceView (ADR 0033)', () {
    ToleranceView viewOf(
      List<Ingestion> ingestions,
      String target, {
      bool isClass = false,
      DateTime? now,
    }) {
      final sources = sourcesOf(ingestions, now: now);
      final estimate = isClass
          ? estimateGroupTolerance(sources.tolerance, target, sources.items)
          : estimateSubstanceTolerance(
              sources.tolerance,
              target,
              sources.items,
            );
      return toleranceView(
        estimate,
        now: sources.now,
        isClass: isClass,
        substance: isClass ? null : target,
      );
    }

    test('the headline counts own doses only; cross is apart', () {
      // Only a class member was taken: no own tolerance, some cross.
      final view = viewOf([
        statsIngestion(
          80,
          'Ayahuasca',
          DateTime.utc(2026, 12, 8, 20),
          units: 'mL',
        ),
      ], 'MDMA');
      expect(view.ownNow, 0);
      expect(view.hasCross, isTrue);
      expect(view.crossNow, greaterThan(0));
      expect(view.ownWindows, isEmpty);
      expect(view.crossWindows, isNotEmpty);
      for (final (_, value) in view.ownPoints) {
        expect(value, 0);
      }
    });

    test('lists the build-up wording of every counted substance', () {
      final both = [
        statsIngestion(81, 'MDMA', DateTime.utc(2026, 12, 1, 20), dose: 80),
        statsIngestion(
          82,
          'Ayahuasca',
          DateTime.utc(2026, 12, 8, 20),
          units: 'mL',
        ),
      ];
      expect(viewOf(both, 'MDMA').buildUps, [
        (substance: 'MDMA', text: 'with prolonged and repeated use'),
        (substance: 'Ayahuasca', text: 'almost immediately after ingestion'),
      ]);
      expect(viewOf(both, 'serotonergic', isClass: true).buildUps, [
        (substance: 'Ayahuasca', text: 'almost immediately after ingestion'),
        (substance: 'MDMA', text: 'with prolonged and repeated use'),
      ]);
      // Without a cross line, the substance's own wording only.
      expect(viewOf([both.first], 'MDMA').buildUps, [
        (substance: 'MDMA', text: 'with prolonged and repeated use'),
      ]);
    });

    test('own-dose uncertainty is shaded even under a cross window', () {
      // MDMA's own uncertain span (60 to 90 days after 1 December) lies
      // under Ayahuasca's recovering window of a later dose.
      final view = viewOf(
        [
          statsIngestion(83, 'MDMA', DateTime.utc(2026, 12, 1, 20), dose: 80),
          statsIngestion(
            84,
            'Ayahuasca',
            DateTime.utc(2027, 2, 5, 20),
            units: 'mL',
          ),
        ],
        'MDMA',
        now: DateTime.utc(2027, 2, 6, 12),
      );
      final ownUncertain = view.ownWindows.firstWhere(
        (w) => w.kind == ToleranceWindowKind.recoveryTimeUncertain,
      );
      expect(
        view.uncertain.any(
          (s) =>
              !s.start.isAfter(ownUncertain.start) &&
              !s.end.isBefore(ownUncertain.end),
        ),
        isTrue,
      );
    });

    test('doses recovered before the range do not add work', () {
      final old = [
        for (var i = 0; i < 3000; i++)
          statsIngestion(
            100 + i,
            'MDMA',
            DateTime.utc(2020).add(Duration(hours: 7 * i)),
            dose: 50,
          ),
      ];
      final view = viewOf(old, 'MDMA');
      expect(view.ownNow, 0);
      expect(view.ownWindows, isEmpty);
      // Only the evenly spaced samples and the range ends.
      expect(view.ownPoints.length, lessThanOrEqualTo(241));
    });

    test('no data has no chart', () {
      final view = viewOf(statsIngestions, 'Ketamine');
      expect(view.estimate, isA<NoToleranceData>());
      expect(view.range, isNull);
    });
  });

  group('tolerance chart (ADR 0033)', () {
    final sources = sourcesOf(statsIngestions);
    final timeline = estimateSubstanceTolerance(
      sources.tolerance,
      'MDMA',
      statsIngestions,
    ) as ToleranceTimeline;

    test('the range runs from 30 days ago to the latest recovery end', () {
      final range = toleranceRange(timeline, statsNow);
      expect(range.from, statsNow.subtract(const Duration(days: 30)));
      // The 11 December redose recovers fully by the longest zero time,
      // 90 days after it.
      expect(range.to, DateTime.utc(2027, 3, 11, 0, 30));
    });

    test('the range is at least 7 and at most 180 days ahead', () {
      final empty = ToleranceTimeline(
        contributions: const [],
        uncounted: const [],
      );
      expect(
        toleranceRange(empty, statsNow).to,
        statsNow.add(const Duration(days: 7)),
      );
      final far = estimateSubstanceTolerance(
        sources.tolerance,
        'MDMA',
        statsIngestions,
      );
      expect(
        toleranceRange(far as ToleranceTimeline, DateTime.utc(2026, 6, 16)).to,
        DateTime.utc(2026, 6, 16).add(const Duration(days: 180)),
      );
    });

    test('the points hit every breakpoint and the model values', () {
      final range = toleranceRange(timeline, statsNow);
      final points = tolerancePoints(
        timeline,
        from: range.from,
        to: range.to,
        includeCross: false,
        samples: 10,
      );
      final start = DateTime.utc(2026, 12, 10, 22);
      final before = start.subtract(const Duration(milliseconds: 1));
      final values = {for (final (t, v) in points) t: v};
      expect(values[start], 1);
      // Before the 10 December dose, the 20 November one is still
      // recovering: never drawn below the model.
      expect(
        values[before],
        timeline.unrecoveredAt(before, includeCross: false),
      );
      for (final (instant, value) in points) {
        expect(value, timeline.unrecoveredAt(instant, includeCross: false));
      }
      expect(
        points.map((p) => p.$1).toList(),
        orderedEquals([...points.map((p) => p.$1)]..sort()),
      );
    });
  });

  test('statsSources reads the journal through the providers', () async {
    initializeTimeZoneDatabase();
    final container = ProviderContainer(
      overrides: [
        ...statsOverrides(),
        activeDatasetProvider.overrideWith((ref) async => statsDataset),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      statsSourcesProvider.future,
      (_, _) {},
    );
    addTearDown(subscription.close);
    final sources = await subscription.read();
    expect(sources.journal.ingestions.items, hasLength(statsIngestions.length));
    expect(sources.companions, ['Alex']);
    expect(sources.now, statsNow);
    expect(sources.deviceZoneId, 'Europe/Madrid');
  });

  test('statsSources reads the encrypted journal database', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    await insertRawExperience(db, statsId(1001));
    await insertRawIngestion(
      db,
      id: statsId(1),
      experienceId: statsId(1001),
      substanceRef: 'MDMA',
      startAt: DateTime.utc(2026, 12, 9, 20).millisecondsSinceEpoch,
      consumerName: 'Alex',
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(statsNow)),
        deviceTimeZoneProvider.overrideWithValue(const FixedDeviceTimeZone()),
        activeDatasetProvider.overrideWith((ref) async => statsDataset),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      statsSourcesProvider.future,
      (_, _) {},
    );
    addTearDown(subscription.close);
    final sources = await subscription.read();
    expect(sources.journal.ingestions.items.single.substanceRef, 'MDMA');
    expect(sources.companions, ['Alex']);
    final overview = statsOverview(
      sources,
      kind: StatsPeriodKind.last30Days,
      firstWeekday: DateTime.monday,
      year: 2026,
      consumer: 'Alex',
    );
    expect(overview.substances.single.totals.single.unknownCount, 1);
    expect(overview.substances.single.totals.single.amount, isNull);
  });

  test('statsSources fails when the journal cannot be read', () async {
    final container = ProviderContainer(
      overrides: [
        ...statsOverrides(failure: StateError('read failed')),
        activeDatasetProvider.overrideWith((ref) async => statsDataset),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      statsSourcesProvider.future,
      (_, _) {},
    );
    addTearDown(subscription.close);
    await expectLater(subscription.read(), throwsStateError);
  });
}
