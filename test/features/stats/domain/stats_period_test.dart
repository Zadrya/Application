// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/stats/periods.json').readAsStringSync(),
) as Map<String, Object?>;

DateTime date(Object? value) => DateTime.parse('${value! as String}T00:00:00Z');

/// The period a fixture case describes.
StatsPeriod periodFrom(Map<String, Object?> json) => switch (json['kind']) {
  'last30Days' => StatsPeriod.last30Days(today: date(json['today'])),
  'last26Weeks' => StatsPeriod.last26Weeks(
    today: date(json['today']),
    firstWeekday: json['firstWeekday']! as int,
  ),
  'last12Months' => StatsPeriod.last12Months(today: date(json['today'])),
  'calendarYear' => StatsPeriod.calendarYear(json['year']! as int),
  final kind => throw FormatException('unknown period kind $kind'),
};

void main() {
  group('StatsPeriod', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final period = periodFrom(entry['period']! as Map<String, Object?>);
        final expected = entry['expect']! as Map<String, Object?>;
        expect(period.start, date(expected['start']));
        expect(period.end, date(expected['end']));
        expect(period.bucketStarts, hasLength(expected['bars']));
        expect(period.bucketStarts.first, date(expected['firstBar']));
        expect(period.bucketStarts.last, date(expected['lastBar']));
        for (final pair in expected['bucketOf']! as List<Object?>) {
          final [at, index] = pair! as List<Object?>;
          expect(period.bucketOf(date(at)), index, reason: 'bucketOf($at)');
        }
      });
    }

    test('gives each period its bar size', () {
      final today = DateTime.utc(2026, 12, 2);
      expect(
        StatsPeriod.last30Days(today: today).bucketSize,
        StatsBucketSize.day,
      );
      expect(
        StatsPeriod.last26Weeks(today: today, firstWeekday: 1).bucketSize,
        StatsBucketSize.week,
      );
      expect(
        StatsPeriod.last12Months(today: today).bucketSize,
        StatsBucketSize.month,
      );
      expect(StatsPeriod.calendarYear(2026).bucketSize, StatsBucketSize.month);
    });

    test('bars are consecutive and cannot be changed', () {
      final period = StatsPeriod.last30Days(today: DateTime.utc(2026, 3, 30));
      // 2026-03-29 is a DST day in Europe; civil dates in UTC never skip.
      for (var index = 1; index < period.bucketStarts.length; index++) {
        expect(
          period.bucketStarts[index].difference(period.bucketStarts[index - 1]),
          const Duration(days: 1),
        );
      }
      expect(
        () => period.bucketStarts.add(DateTime.utc(2026)),
        throwsUnsupportedError,
      );
    });

    test('refuses a today that is not a civil date', () {
      for (final today in [
        DateTime.utc(2026, 12, 2, 1),
        DateTime(2026, 12, 2),
      ]) {
        expect(() => StatsPeriod.last30Days(today: today), throwsArgumentError);
        expect(
          () => StatsPeriod.last26Weeks(today: today, firstWeekday: 1),
          throwsArgumentError,
        );
        expect(
          () => StatsPeriod.last12Months(today: today),
          throwsArgumentError,
        );
      }
    });

    test('refuses a first weekday out of range', () {
      for (final weekday in [0, 8]) {
        expect(
          () => StatsPeriod.last26Weeks(
            today: DateTime.utc(2026, 12, 2),
            firstWeekday: weekday,
          ),
          throwsArgumentError,
        );
      }
    });
  });
}
