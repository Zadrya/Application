// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/calendar_aggregation.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

import 'fixture_ingestions.dart';

final Map<String, Object?> fixture = journalFixture('calendar.json');
final Map<String, Object?> defaults =
    journalFixture('experience_grouping.json')['defaults']!
        as Map<String, Object?>;

String dateKey(DateTime date) => date.toIso8601String().substring(0, 10);

/// The end of activity without duration data: the end of a time range, or
/// the start of a single instant.
DateTime endOrStart(Ingestion ingestion) =>
    ingestion.endAt ?? ingestion.startAt;

void main() {
  group('before the time zone database is initialized', () {
    test('the default zone lookup refuses to guess', () {
      expect(
        () => calendarMonth(
          year: 2026,
          month: 11,
          firstWeekday: DateTime.monday,
          ingestions: [
            ingestionFrom(defaults, {'startAt': '2026-11-29T12:00:00.000Z'}),
          ],
          activeUntil: endOrStart,
        ),
        throwsStateError,
      );
    });
  });

  group('calendarMonth', () {
    setUpAll(tz_data.initializeTimeZones);

    for (final entry
        in (fixture['cases']! as List<Object?>).cast<Map<String, Object?>>()) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final raw in entry['ingestions']! as List<Object?>)
            ingestionFrom(defaults, raw! as Map<String, Object?>),
        ];
        final hours = entry['activeHours'] as int?;
        final fixedEnd = entry['activeUntil'] as String?;
        final filter = entry['filter'] as Map<String, Object?>?;
        final substances = filter?['substances'] as List<Object?>?;
        final consumers = filter?['consumers'] as List<Object?>?;
        CalendarMonth build() => calendarMonth(
          year: entry['year']! as int,
          month: entry['month']! as int,
          firstWeekday: entry['firstWeekday']! as int,
          ingestions: ingestions,
          filter: CalendarFilter(
            substances: substances?.cast<String>().toSet(),
            consumers: consumers?.cast<String?>().toSet(),
          ),
          zoneUnreadable: {
            for (final short
                in (entry['zoneUnreadable'] as List<Object?>? ?? []))
              uuid(short! as String),
          },
          activeUntil: switch ((hours, fixedEnd)) {
            (final int hours, _) => (ingestion) => ingestion.startAt.add(
              Duration(hours: hours),
            ),
            (_, final String end) => (_) => DateTime.parse(end),
            _ => endOrStart,
          },
        );
        if (entry['expect'] == 'invalid') {
          expect(build, throwsArgumentError);
          return;
        }
        final expected = entry['expect']! as Map<String, Object?>;
        final month = build();
        final days = month.days;
        if (expected['grid'] case final Map<String, Object?> grid) {
          expect(dateKey(days.first.date), grid['first']);
          expect(dateKey(days.last.date), grid['last']);
          expect(days, hasLength(grid['days']! as int));
        }
        expect(days.length % 7, 0);
        expect(days.first.date.weekday, entry['firstWeekday']);
        expect(
          month.unresolvedZones,
          (expected['unresolved'] as List<Object?>? ?? []).toSet(),
        );
        final wanted = expected['days']! as Map<String, Object?>;
        for (final day in days) {
          final reason = dateKey(day.date);
          expect(day.date.isUtc, isTrue);
          expect(day.isInMonth, day.date.month == entry['month']);
          final want = wanted[reason] as Map<String, Object?>?;
          expect(
            day.substances,
            want?['substances'] ?? isEmpty,
            reason: reason,
          );
          expect(day.experiences, [
            for (final pair
                in (want?['experiences'] as List<Object?>? ?? [])
                    .cast<List<Object?>>())
              CalendarExperience(
                experienceId: uuid(pair[0]! as String),
                isContinuation: pair[1]! as bool,
              ),
          ], reason: reason);
          expect(day.intensity, want?['intensity'] ?? 0, reason: reason);
          expect(
            day.hasUnresolvedZone,
            want?['unresolvedZone'] ?? false,
            reason: reason,
          );
        }
      });
    }

    test('a custom zone lookup is used', () {
      final month = calendarMonth(
        year: 2026,
        month: 11,
        firstWeekday: DateTime.monday,
        ingestions: [
          ingestionFrom(defaults, {'startAt': '2026-11-29T23:30:00.000Z'}),
        ],
        activeUntil: endOrStart,
        locate: (_) => tz.getLocation('Pacific/Kiritimati'),
      );
      expect(
        month.days
            .where((day) => day.intensity > 0)
            .map((day) => dateKey(day.date)),
        ['2026-11-30'],
      );
    });

    test('a month, its days and a filter are values with copied '
        'collections (docs/adr/0014-domain-layout-and-purity.md)', () {
      CalendarMonth build(CalendarFilter filter) => calendarMonth(
        year: 2026,
        month: 11,
        firstWeekday: DateTime.monday,
        ingestions: [
          ingestionFrom(defaults, {'startAt': '2026-11-29T12:00:00.000Z'}),
          ingestionFrom(defaults, {
            'id': 'i2',
            'startAt': '2026-11-29T13:00:00.000Z',
            'zoneId': 'Mars/Olympus',
          }),
        ],
        activeUntil: endOrStart,
        filter: filter,
      );
      final substances = {'MDMA'};
      final filter = CalendarFilter(
        substances: substances,
        consumers: const {null},
      );
      substances.add('LSD');
      expect(filter.substances, {'MDMA'});
      expect(() => filter.substances!.add('LSD'), throwsUnsupportedError);
      expect(
        filter,
        CalendarFilter(substances: const {'MDMA'}, consumers: const {null}),
      );
      expect(
        filter.hashCode,
        CalendarFilter(
          substances: const {'MDMA'},
          consumers: const {null},
        ).hashCode,
      );
      expect(filter, isNot(CalendarFilter(substances: const {'MDMA'})));
      expect(CalendarFilter(), CalendarFilter());
      expect(CalendarFilter().hashCode, CalendarFilter().hashCode);
      expect(filter, isNot(CalendarFilter(substances: const {'LSD'})));

      final month = build(filter);
      expect(month, build(filter));
      expect(month.hashCode, build(filter).hashCode);
      expect(month, isNot(build(CalendarFilter(substances: const {'LSD'}))));
      expect(month.days.removeLast, throwsUnsupportedError);
      expect(month.unresolvedZones.clear, throwsUnsupportedError);

      final day = month.days.firstWhere((day) => day.intensity > 0);
      final names = ['MDMA'];
      final copy = CalendarDay(
        date: day.date,
        isInMonth: day.isInMonth,
        substances: names,
        experiences: [...day.experiences],
        intensity: day.intensity,
        hasUnresolvedZone: day.hasUnresolvedZone,
      );
      names.add('LSD');
      expect(copy, day);
      expect(copy.hashCode, day.hashCode);
      expect(() => copy.substances.add('LSD'), throwsUnsupportedError);
      expect(copy.experiences.clear, throwsUnsupportedError);
      expect(day, isNot(month.days.first));
      expect('$day', contains('MDMA'));

      // Sets of different sizes differ both ways, whatever they share.
      expect(
        CalendarFilter(substances: const {'MDMA'}),
        isNot(CalendarFilter(substances: const {'MDMA', 'LSD'})),
      );
      expect(
        CalendarFilter(substances: const {'MDMA', 'LSD'}),
        isNot(CalendarFilter(substances: const {'MDMA'})),
      );
      CalendarDay like({List<String>? substances, bool? hasUnresolvedZone}) =>
          CalendarDay(
            date: day.date,
            isInMonth: day.isInMonth,
            substances: substances ?? day.substances,
            experiences: day.experiences,
            intensity: day.intensity,
            hasUnresolvedZone: hasUnresolvedZone ?? day.hasUnresolvedZone,
          );
      expect(like(hasUnresolvedZone: !day.hasUnresolvedZone), isNot(day));
      // Lists compare in order, and the hash depends on the substances.
      expect(
        like(substances: const ['LSD', 'MDMA']),
        isNot(like(substances: const ['MDMA', 'LSD'])),
      );
      expect(like(substances: const ['LSD']).hashCode, isNot(day.hashCode));
      expect(
        CalendarDay(
          date: day.date,
          isInMonth: day.isInMonth,
          substances: const ['LSD'],
          experiences: day.experiences,
          intensity: day.intensity,
          hasUnresolvedZone: day.hasUnresolvedZone,
        ),
        isNot(day),
      );
    });

    test('day entries are values', () {
      const entry = CalendarExperience(experienceId: 'a', isContinuation: true);
      expect(
        entry.hashCode,
        const CalendarExperience(
          experienceId: 'a',
          isContinuation: true,
        ).hashCode,
      );
      expect(
        entry,
        isNot(
          const CalendarExperience(experienceId: 'a', isContinuation: false),
        ),
      );
      expect('$entry', contains('true'));
    });
  });
}
