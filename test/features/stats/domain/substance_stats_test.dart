// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';

import 'stats_fixture.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/stats/substance_stats.json').readAsStringSync(),
) as Map<String, Object?>;

DoseTotal totalFrom(Object? raw) {
  final json = raw! as Map<String, Object?>;
  return DoseTotal(
    units: json['units']! as String,
    customUnitId: json['customUnit'] == null
        ? null
        : fixtureId(json['customUnit']! as int),
    isMass: json['mass'] as bool? ?? false,
    amount: (json['amount'] as num?)?.toDouble(),
    knownCount: json['known']! as int,
    unknownCount: json['unknown'] as int? ?? 0,
    includesEstimate: json['estimate'] as bool? ?? false,
  );
}

List<DoseTotal> totalsFrom(Object? raw) => [
  for (final total in raw! as List<Object?>) totalFrom(total),
];

/// One ingestion of MDMA on 2026-11-20, inside the last 30 days to
/// 2026-12-02 (bar 17).
final List<Map<String, Object?>> oneIngestion = [
  {
    'id': 1,
    'substance': 'MDMA',
    'dose': 100,
    'startAt': '2026-11-20T21:00:00Z',
    'localDate': '2026-11-20',
  },
];

void main() {
  final lastThirtyDays = StatsPeriod.last30Days(
    today: DateTime.utc(2026, 12, 2),
  );

  group('substanceStats', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final period = periodFrom(entry['period']! as Map<String, Object?>);
        final filterJson = entry['filter'] as Map<String, Object?>? ?? {};
        final (:ingestions, :localDateOf) = ingestionsFrom(entry['ingestions']);
        final stats = substanceStats(
          ingestions,
          period: period,
          localDateOf: localDateOf,
          filter: StatsFilter(
            consumerName: filterJson['consumer'] as String?,
            substanceRef: filterJson['substance'] as String?,
          ),
        );
        final expected = entry['expect']! as List<Object?>;
        expect(
          stats.map((s) => s.substanceRef),
          expected.map((e) => (e! as Map<String, Object?>)['substance']),
        );
        for (final (index, raw) in expected.indexed) {
          final want = raw! as Map<String, Object?>;
          final got = stats[index];
          final name = got.substanceRef;
          expect(got.ingestionCount, want['ingestions'], reason: name);
          expect(got.dayCount, want['days'], reason: name);
          expect(got.experienceCount, want['experiences'], reason: name);
          expect(got.totals, totalsFrom(want['totals']), reason: name);
          expect(got.buckets, hasLength(period.bucketStarts.length));
          final bars = {
            for (final bar in want['buckets']! as List<Object?>)
              (bar! as Map<String, Object?>)['index']! as int:
                  bar as Map<String, Object?>,
          };
          for (final (bar, bucket) in got.buckets.indexed) {
            final wantBar = bars[bar];
            expect(
              bucket.ingestionCount,
              wantBar?['ingestions'] ?? 0,
              reason: '$name bar $bar',
            );
            expect(
              bucket.totals,
              wantBar == null ? isEmpty : totalsFrom(wantBar['totals']),
              reason: '$name bar $bar',
            );
          }
        }
      });
    }

    test('refuses a local date that is not midnight UTC', () {
      final (:ingestions, localDateOf: _) = ingestionsFrom(oneIngestion);
      expect(
        () => substanceStats(
          ingestions,
          period: lastThirtyDays,
          localDateOf: (ingestion) => ingestion.startAt,
        ),
        throwsArgumentError,
      );
    });

    test('results cannot be changed', () {
      final (:ingestions, :localDateOf) = ingestionsFrom(oneIngestion);
      final [stats] = substanceStats(
        ingestions,
        period: lastThirtyDays,
        localDateOf: localDateOf,
      );
      expect(stats.totals.clear, throwsUnsupportedError);
      expect(stats.buckets.clear, throwsUnsupportedError);
      expect(stats.buckets[17].totals.clear, throwsUnsupportedError);
    });
  });

  group('DoseTotal', () {
    const total = DoseTotal(
      units: 'mg',
      isMass: true,
      amount: 80,
      knownCount: 2,
      unknownCount: 1,
      includesEstimate: true,
    );

    test('is equal by value', () {
      const same = DoseTotal(
        units: 'mg',
        isMass: true,
        amount: 80,
        knownCount: 2,
        unknownCount: 1,
        includesEstimate: true,
      );
      expect(total, same);
      expect(total.hashCode, same.hashCode);
      expect(
        total,
        isNot(
          const DoseTotal(
            units: 'mg',
            isMass: true,
            amount: 80,
            knownCount: 2,
            unknownCount: 1,
            includesEstimate: false,
          ),
        ),
      );
    });

    test('describes itself', () {
      expect(total.toString(), contains('80.0 mg (mass)'));
    });
  });
}
