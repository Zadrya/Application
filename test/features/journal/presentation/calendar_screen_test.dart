// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/presentation/calendar_grid.dart';
import 'package:zadrya/features/journal/presentation/calendar_screen.dart';
import 'package:zadrya/features/journal/presentation/calendar_sheets.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';

import 'calendar_test_support.dart';

/// Matches the cell of [day] (1 to 31) of the shown month.
bool Function(Widget) isDay(int day) =>
    (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == day;

/// The semantics label of the cell of [day] (1 to 31) of the shown month.
String cellLabel(WidgetTester tester, int day) {
  final cell = find.byWidgetPredicate(
    (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == day,
  );
  return tester.getSemantics(cell).label;
}

void main() {
  setUpAll(initializeTimeZoneDatabase);

  group('month', () {
    testWidgets('opens on the current month, with a label per day that '
        'names its substances and count (UC-07)', (tester) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);

      expect(find.text('December 2026'), findsOneWidget);
      expect(
        cellLabel(tester, 5),
        'Saturday, December 5, 2026: Caffeine, MDMA. '
        '2 ingestions started this day',
      );
      expect(
        cellLabel(tester, 6),
        'Sunday, December 6, 2026: MDMA. no ingestion started this day. '
        'continues an experience from an earlier day',
      );
      expect(
        cellLabel(tester, 11),
        'Friday, December 11, 2026, today: Caffeine, Ketamine, Ayahuasca, '
        'Tramadol, Kava. 5 ingestions started this day',
      );
      expect(cellLabel(tester, 1), 'Tuesday, December 1, 2026: nothing logged');
      handle.dispose();
    });

    testWidgets('a day with many substances shows three dots and "+N"', (
      tester,
    ) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('a dose across the DST change stays on its local date', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      final e = await addExperience(db, 1);
      // 00:30 on October 25 in Madrid, half an hour before clocks go back.
      await addIngestion(db, e, 'Kava', '2026-10-24T22:30:00Z');
      await pumpCalendar(tester, db);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('October 2026'), findsOneWidget);
      expect(cellLabel(tester, 24), contains('nothing logged'));
      expect(cellLabel(tester, 25), contains('Kava'));
      handle.dispose();
    });

    testWidgets('effects across the 25 h fall-back night show on both days', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      final e = await addExperience(db, 1);
      // 22:30 CEST on October 24 in Madrid: MDMA (oral) lasts up to 6 h,
      // until 03:30 CET on the 25th, after clocks went back at 03:00 CEST.
      await addIngestion(db, e, 'MDMA', '2026-10-24T20:30:00Z');
      await pumpCalendar(tester, db);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
      }
      expect(find.text('October 2026'), findsOneWidget);
      expect(
        cellLabel(tester, 24),
        'Saturday, October 24, 2026: MDMA. 1 ingestion started this day',
      );
      expect(
        cellLabel(tester, 25),
        'Sunday, October 25, 2026: MDMA. no ingestion started this day. '
        'continues an experience from an earlier day',
      );
      expect(cellLabel(tester, 26), contains('nothing logged'));
      await tester.tap(find.byWidgetPredicate(isDay(25)));
      await tester.pumpAndSettle();
      expect(
        find.text('Sat, Oct 24, 10:30 PM (Europe/Madrid)'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('swipes between months and comes back with Today', (
      tester,
    ) async {
      final db = calendarDatabase();
      await pumpCalendar(tester, db);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('February 2027'), findsOneWidget);
      await tester.tap(find.byTooltip('Go to today'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Nothing logged this month.'), findsOneWidget);
    });

    // The device's locale decides, not the app's language: en-GB starts on
    // Monday and es-MX on Sunday although the app shows English or Spanish.
    for (final (locale, first, weekday) in [
      (const Locale('en', 'US'), DateTime.utc(2026, 11, 29), DateTime.sunday),
      (const Locale('es'), DateTime.utc(2026, 11, 30), DateTime.monday),
      (const Locale('en', 'GB'), DateTime.utc(2026, 11, 30), DateTime.monday),
      (const Locale('es', 'MX'), DateTime.utc(2026, 11, 29), DateTime.sunday),
    ]) {
      testWidgets('the week starts by device locale '
          '(${locale.toLanguageTag()})', (tester) async {
        final db = calendarDatabase();
        await pumpCalendar(tester, db, locale: locale);
        final cell = tester.widget<CalendarDayCell>(
          find.byType(CalendarDayCell).first,
        );
        expect(cell.day.date, first);
        expect(cell.day.date.weekday, weekday);
      });
    }

    // The app's language stays English, so only the device's locales say
    // that the region changed.
    testWidgets('the week start follows a change of region within one '
        'language (en-US to en-GB)', (tester) async {
      final db = calendarDatabase();
      await pumpCalendar(tester, db);
      DateTime firstCell() => tester
          .widget<CalendarDayCell>(find.byType(CalendarDayCell).first)
          .day
          .date;
      expect(firstCell().weekday, DateTime.sunday);

      tester.platformDispatcher.localesTestValue = [const Locale('en', 'GB')];
      await tester.pumpAndSettle();
      expect(firstCell(), DateTime.utc(2026, 11, 30));
      expect(firstCell().weekday, DateTime.monday);
    });
  });

  testWidgets('the Journal tab opens the calendar, and Back returns', (
    tester,
  ) async {
    final db = calendarDatabase();
    await pumpCalendar(tester, db);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsNothing);
    await tester.tap(find.byTooltip('Open the calendar'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
  });

  testWidgets('the "+" button logs, and leaving the form returns to the '
      'calendar (docs/SPEC.md, Journal: "+" from any Journal view)', (
    tester,
  ) async {
    final db = calendarDatabase();
    await pumpCalendar(tester, db);
    await tester.tap(find.byTooltip('Log ingestion'));
    await tester.pumpAndSettle();
    expect(find.byType(LogIngestionScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(LogIngestionScreen), findsNothing);
    expect(find.byType(CalendarScreen), findsOneWidget);
  });

  group('120 Hz', () {
    testWidgets('with 2000 ingestions a month change shows no loading frame '
        'and recomputes no month already built', (tester) async {
      final db = calendarDatabase();
      await seedMany(db, 2000);
      final builds = CalendarBuilds();
      await pumpCalendar(tester, db, observers: [builds]);
      expect(find.text('December 2026'), findsOneWidget);
      // The journal gathered once, and December and the months on each
      // side computed before any swipe.
      expect(builds.sources, 1);
      expect(builds.months, 3);
      final sources = builds.sources;
      final months = builds.months;

      await tester.tap(find.byTooltip('Previous month'));
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      // November was already built beside December; only October, the new
      // neighbour, is computed, and the journal is not gathered again.
      expect(builds.sources, sources);
      expect(builds.months - months, lessThanOrEqualTo(1));
    });
  });

  group('intensity', () {
    testWidgets('writes how many ingestions started each day', (tester) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byTooltip('Show how many ingestions started each day'),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Show the substances of each day'), findsOneWidget);
      String? countIn(int day) {
        final cell = find.byWidgetPredicate(
          (w) =>
              w is CalendarDayCell && w.day.isInMonth && w.day.date.day == day,
        );
        final texts = tester
            .widgetList<Text>(
              find.descendant(of: cell, matching: find.byType(Text)),
            )
            .map((t) => t.data)
            .toList();
        return texts.length > 1 ? texts[1] : null;
      }

      expect(countIn(2), '1');
      expect(countIn(5), '2');
      expect(countIn(6), isNull);
      expect(countIn(8), '3');
      expect(countIn(11), '5');
      expect(find.text('+2'), findsNothing);
    });
  });

  group('day sheet', () {
    testWidgets('shows a continuation with its start in the zone it was '
        'logged in', (tester) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 6,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sunday, December 6, 2026'), findsOneWidget);
      expect(find.text('Night out'), findsOneWidget);
      expect(find.text('Started on an earlier day'), findsOneWidget);
      expect(find.text('Sat, Dec 5, 10:30 PM (Europe/Madrid)'), findsOneWidget);
      expect(find.text('Taken by Alex'), findsOneWidget);
      expect(find.text('100 mg'), findsOneWidget);
    });

    testWidgets('a blank stored name is the user, never a companion, and a '
        'stored name is shown cleaned', (tester) async {
      final db = calendarDatabase();
      final experience = await addExperience(db, 9);
      await addIngestion(
        db,
        experience,
        'Caffeine',
        '2026-12-03T08:00:00Z',
        dose: 80,
        consumer: '  ',
      );
      await addIngestion(
        db,
        experience,
        'Caffeine',
        '2026-12-03T09:00:00Z',
        dose: 40,
        consumer: '  Alex ',
      );
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thursday, December 3, 2026'), findsOneWidget);
      expect(find.text('80 mg'), findsOneWidget);
      expect(find.text('Taken by Alex'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Taken by\s*$')), findsNothing);
    });

    testWidgets('names unknown doses and estimates', (tester) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 8,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Untitled experience'), findsOneWidget);
      expect(find.text('30 mg, estimate'), findsOneWidget);
      expect(find.text('9:00 AM (Europe/Madrid)'), findsOneWidget);
    });

    testWidgets('an experience of the day sheet opens, and leaving it returns '
        'to the calendar', (tester) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 5,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open the experience: Night out'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarDaySheet), findsNothing);
      expect(find.byType(ExperienceScreen), findsOneWidget);
      expect(find.text('Night out'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ExperienceScreen), findsNothing);
      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(find.byType(CalendarDaySheet), findsNothing);
      handle.dispose();
    });

    group('a dose of 2 pills of 100 mg', () {
      Future<void> openDay(
        WidgetTester tester, {
        List<Override> overrides = const [],
        bool archived = false,
      }) async {
        final db = calendarDatabase();
        final unitId = testId('c', 1);
        await db
            .into(db.customUnits)
            .insert(
              CustomUnitsCompanion.insert(
                id: unitId,
                substanceRef: 'MDMA',
                name: 'blue pill',
                unit: 'pill',
                dosePerUnit: const Value(100),
                archived: Value(archived),
                createdAt: 0,
              ),
            );
        await addIngestion(
          db,
          await addExperience(db, 1),
          'MDMA',
          '2026-12-03T12:00:00Z',
          dose: 2,
          customUnitId: unitId,
        );
        await pumpCalendar(tester, db, overrides: overrides);
        await tester.tap(
          find.byWidgetPredicate(
            (w) =>
                w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 3,
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('names the unit, and never reads as 2 mg', (tester) async {
        await openDay(tester);
        expect(find.text('2 × blue pill'), findsOneWidget);
        expect(find.textContaining('mg'), findsNothing);
      });

      testWidgets('names an archived unit too', (tester) async {
        await openDay(tester, archived: true);
        expect(find.text('2 × blue pill'), findsOneWidget);
        expect(find.textContaining('mg'), findsNothing);
      });

      for (final (name, units) in [
        ('not found', Stream.value(JournalRead<CustomUnit>(const []))),
        ('not read', Stream<JournalRead<CustomUnit>>.error(StateError('x'))),
      ]) {
        testWidgets('says that the unit was $name, and never reads as 2 mg', (
          tester,
        ) async {
          await openDay(
            tester,
            overrides: [customUnitsProvider.overrideWith((ref) => units)],
          );
          expect(
            find.text('2 × a custom unit that could not be found'),
            findsOneWidget,
          );
          expect(find.textContaining('mg'), findsNothing);
        });
      }

      testWidgets('waits for the units', (tester) async {
        final db = calendarDatabase();
        await addIngestion(
          db,
          await addExperience(db, 1),
          'MDMA',
          '2026-12-03T12:00:00Z',
          dose: 2,
        );
        final units = StreamController<JournalRead<CustomUnit>>();
        // Not awaited: without a listener it never ends.
        addTearDown(() => unawaited(units.close()));
        await pumpCalendar(
          tester,
          db,
          overrides: [customUnitsProvider.overrideWith((ref) => units.stream)],
        );
        await tester.tap(
          find.byWidgetPredicate(
            (w) =>
                w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 3,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('MDMA'), findsNothing);
        units.add(JournalRead<CustomUnit>(const []));
        await tester.pumpAndSettle();
        expect(find.text('2 mg'), findsOneWidget);
      });
    });

    testWidgets('a very small dose is never rounded to zero', (tester) async {
      final db = calendarDatabase();
      await addIngestion(
        db,
        await addExperience(db, 1),
        'LSD',
        '2026-12-03T12:00:00Z',
        dose: 0.0001,
      );
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0.0001 mg'), findsOneWidget);
    });

    testWidgets('a zone the journal could not read is never shown as UTC '
        'fact', (tester) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      final e = await addExperience(db, 1);
      await addIngestion(
        db,
        e,
        'Kava',
        '2026-12-03T12:00:00Z',
        zone: 'not a zone',
      );
      await pumpCalendar(tester, db);
      expect(
        find.text(
          '1 entry has an unreadable time zone and is placed by its UTC '
          'date.',
        ),
        findsOneWidget,
      );
      expect(
        cellLabel(tester, 3),
        contains('Logged in a time zone this device does not know'),
      );
      await tester.tap(find.byWidgetPredicate(isDay(3)));
      await tester.pumpAndSettle();
      expect(find.text('12:00 PM UTC (time zone unknown)'), findsOneWidget);
      expect(find.textContaining('(UTC)'), findsNothing);
      handle.dispose();
    });

    testWidgets('an experience whose row cannot be read has no made-up '
        'title, and says so', (tester) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await db.customStatement(
        // An instant out of range: the mapper skips the row (ADR 0026).
        'UPDATE experience SET created_at = 9000000000000000000 '
        "WHERE id = '${testId('e', 2)}'",
      );
      await pumpCalendar(tester, db);
      await tester.tap(find.byWidgetPredicate(isDay(5)));
      await tester.pumpAndSettle();
      expect(find.text('Experience (title unavailable)'), findsOneWidget);
      expect(
        find.text(
          'Some experiences could not be read, so their titles may be '
          'missing.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('custom substances whose names cannot be read are told '
        'apart', (tester) async {
      final db = calendarDatabase();
      final e = await addExperience(db, 1);
      // The first is stored with a blank name, which the mapper skips; the
      // second is not stored at all.
      await db.customStatement(
        'INSERT INTO custom_substance (id, name, units) '
        "VALUES ('${testId('c', 1)}', ' ', 'mg')",
      );
      await addIngestion(db, e, testId('c', 1), '2026-12-03T12:00:00Z');
      await addIngestion(db, e, testId('c', 2), '2026-12-03T13:00:00Z');
      await pumpCalendar(tester, db);
      expect(
        find.text('Some names of your custom substances could not be read.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(
          FilterChip,
          'Custom substance …0001 (name unavailable)',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(
          FilterChip,
          'Custom substance …0002 (name unavailable)',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a day in an unknown zone says it may be off', (tester) async {
      final db = calendarDatabase();
      final e = await addExperience(db, 1);
      await addIngestion(
        db,
        e,
        'Kava',
        '2026-12-03T12:00:00Z',
        zone: 'Mars/Olympus',
        dose: null,
      );
      await pumpCalendar(tester, db);
      expect(
        find.textContaining('time zone this device does not know'),
        findsOneWidget,
      );
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unknown dose'), findsOneWidget);
      expect(find.text('12:00 PM UTC (time zone unknown)'), findsOneWidget);
    });
  });

  group('filters', () {
    testWidgets('a consumer filter keeps only their ingestions, and says '
        'a filter is on', (tester) async {
      final handle = tester.ensureSemantics();
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Alex'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Filter (on)'), findsOneWidget);
      expect(
        find.text('A filter is on: only some ingestions are shown.'),
        findsOneWidget,
      );
      expect(
        cellLabel(tester, 5),
        'Saturday, December 5, 2026: Caffeine. 1 ingestion started this day',
      );
      expect(cellLabel(tester, 6), contains('nothing logged'));

      await tester.tap(find.text('Show everything'));
      await tester.pumpAndSettle();
      expect(cellLabel(tester, 5), contains('Caffeine, MDMA'));
      handle.dispose();
    });

    testWidgets('the day sheet and the consumer filter show a companion '
        "with the journal's spelling, counted over every row", (tester) async {
      final db = calendarDatabase();
      final shown = await addExperience(db, 10);
      await addIngestion(
        db,
        shown,
        'Caffeine',
        '2026-12-03T08:00:00Z',
        dose: 80,
        consumer: 'ALEX',
      );
      // Ten rows of "Alex" the calendar cannot read, so only the journal's
      // companions list counts them.
      final other = await addExperience(db, 11);
      for (var i = 0; i < 10; i++) {
        await addIngestion(
          db,
          other,
          ' ',
          '2026-12-04T08:00:00Z',
          consumer: 'Alex',
        );
      }
      await pumpCalendar(tester, db);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Taken by Alex'), findsOneWidget);
      expect(find.text('Taken by ALEX'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'Alex'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'ALEX'), findsNothing);
    });

    testWidgets('a substance filter that hides a month says so', (
      tester,
    ) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(tester, db);
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'Me'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'MDMA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(
        find.text('Nothing this month matches the filter.'),
        findsOneWidget,
      );
    });
  });

  group('failures', () {
    testWidgets('a journal that cannot be read is never shown as an empty '
        'month', (tester) async {
      final db = calendarDatabase();
      await pumpCalendar(
        tester,
        db,
        overrides: [
          allIngestionsProvider.overrideWith(
            (ref) => Stream.error(StateError('unreadable')),
          ),
        ],
      );
      expect(
        find.text(
          'Your journal could not be read, so this month is not shown. '
          'It may not be empty.',
        ),
        findsOneWidget,
      );
      expect(find.byType(CalendarGrid), findsNothing);
      expect(find.text('Nothing logged this month.'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a companions list that cannot be read still shows the '
        'month, with the companions of its own rows', (tester) async {
      final db = calendarDatabase();
      await seedDecember(db);
      await pumpCalendar(
        tester,
        db,
        overrides: [
          companionNamesProvider.overrideWith(
            (ref) => Stream.error(StateError('unreadable')),
          ),
        ],
      );
      expect(find.byType(CalendarGrid), findsOneWidget);
      expect(cellLabel(tester, 5), contains('Caffeine, MDMA'));
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'Alex'), findsOneWidget);
    });

    testWidgets('rows that cannot be read are reported above the month', (
      tester,
    ) async {
      final db = calendarDatabase();
      final e = await addExperience(db, 1);
      await addIngestion(db, e, 'Kava', '2026-12-03T12:00:00Z', route: ' ');
      await pumpCalendar(tester, db);
      expect(
        find.text('1 entry could not be read and is not shown.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Nothing readable is logged this month. Some entries could not be '
          'read (see above).',
        ),
        findsOneWidget,
      );
    });
  });

  group('accessibility', () {
    for (final brightness in Brightness.values) {
      testWidgets('meets the touch target, label and contrast guidelines '
          '(${brightness.name})', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view
          // A 360 dp phone: each of the seven cells is a 48 dp target.
          ..physicalSize = const Size(360, 1400)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final db = calendarDatabase();
        await seedDecember(db);
        await pumpCalendar(tester, db, brightness: brightness);
        for (final intensity in [false, true]) {
          if (intensity) {
            await tester.tap(
              find.byTooltip('Show how many ingestions started each day'),
            );
            await tester.pumpAndSettle();
          }
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        await tester.tap(
          find.byWidgetPredicate(
            (w) =>
                w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 5,
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }

    for (final locale in [const Locale('en', 'US'), const Locale('es')]) {
      testWidgets('lays out with text at 200 % on a small phone '
          '(${locale.languageCode})', (tester) async {
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final db = calendarDatabase();
        await seedDecember(db);
        await pumpCalendar(tester, db, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final today = find.byWidgetPredicate(
          (w) =>
              w is CalendarDayCell && w.day.isInMonth && w.day.date.day == 11,
        );
        await tester.ensureVisible(today);
        await tester.pumpAndSettle();
        await tester.tap(today);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byType(CalendarDaySheet))).pop();
        await tester.pumpAndSettle();
        final list = find.descendant(
          of: find.byType(CalendarScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        for (var i = 0; i < 10; i++) {
          await tester.drag(list.first, const Offset(0, -300));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
