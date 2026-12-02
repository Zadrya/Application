// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/calendar_aggregation.dart';

import 'fixture_ingestions.dart';

final Map<String, Object?> fixture = journalFixture('calendar.json');
final Map<String, Object?> defaults =
    journalFixture('experience_grouping.json')['defaults']!
        as Map<String, Object?>;

String dateKey(DateTime date) => date.toIso8601String().substring(0, 10);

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
        final filter = entry['filter'] as Map<String, Object?>?;
        final substances = filter?['substances'] as List<Object?>?;
        final consumers = filter?['consumers'] as List<Object?>?;
        List<CalendarDay> build() => calendarMonth(
          year: entry['year']! as int,
          month: entry['month']! as int,
          firstWeekday: entry['firstWeekday']! as int,
          ingestions: ingestions,
          filter: CalendarFilter(
            substances: substances?.cast<String>().toSet(),
            consumers: consumers?.cast<String?>().toSet(),
          ),
          activeUntil: hours == null
              ? null
              : (ingestion) => ingestion.startAt.add(Duration(hours: hours)),
        );
        if (entry['expect'] == 'invalid') {
          expect(build, throwsArgumentError);
          return;
        }
        final expected = entry['expect']! as Map<String, Object?>;
        final days = build();
        if (expected['grid'] case final Map<String, Object?> grid) {
          expect(dateKey(days.first.date), grid['first']);
          expect(dateKey(days.last.date), grid['last']);
          expect(days, hasLength(grid['days']! as int));
        }
        expect(days.length % 7, 0);
        expect(days.first.date.weekday, entry['firstWeekday']);
        final wanted = expected['days']! as Map<String, Object?>;
        for (final day in days) {
          expect(day.date.isUtc, isTrue);
          expect(day.isInMonth, day.date.month == entry['month']);
          final want = wanted[dateKey(day.date)] as Map<String, Object?>?;
          expect(
            day.substances,
            want?['substances'] ?? isEmpty,
            reason: dateKey(day.date),
          );
          expect(day.experiences, [
            for (final pair
                in (want?['experiences'] as List<Object?>? ?? [])
                    .cast<List<Object?>>())
              CalendarExperience(
                experienceId: uuid(pair[0]! as String),
                isContinuation: pair[1]! as bool,
              ),
          ], reason: dateKey(day.date));
          expect(
            day.intensity,
            want?['intensity'] ?? 0,
            reason: dateKey(day.date),
          );
        }
      });
    }

    test('a custom zone lookup is used', () {
      final days = calendarMonth(
        year: 2026,
        month: 11,
        firstWeekday: DateTime.monday,
        ingestions: [
          ingestionFrom(defaults, {'startAt': '2026-11-29T23:30:00.000Z'}),
        ],
        locate: (_) => tz.getLocation('Pacific/Kiritimati'),
      );
      expect(
        days.where((day) => day.intensity > 0).map((day) => dateKey(day.date)),
        ['2026-11-30'],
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
