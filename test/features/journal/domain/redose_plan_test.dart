// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/dose_totals.dart';
import 'package:zadrya/features/journal/domain/redose_plan.dart';

import 'fixture_ingestions.dart';

final Map<String, Object?> fixture = journalFixture('redose_plan.json');
final Map<String, Object?> defaults =
    journalFixture('experience_grouping.json')['defaults']!
        as Map<String, Object?>;

List<Roa> roasOf(Object? raw) => switch (raw) {
  'base' => [Roa.fromJson(fixture['base'])],
  final List<Object?> list => [for (final r in list) Roa.fromJson(r)],
  _ => throw FormatException('roas: $raw'),
};

void main() {
  group('suggestRedoseTime', () {
    for (final entry in casesOf(fixture, 'suggestion')) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final (i, raw)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(
              defaults,
              raw! as Map<String, Object?>,
              id: 'i${i + 1}',
            ),
        ];
        final result = suggestRedoseTime(
          substanceRef: entry['substanceRef']! as String,
          consumerName: entry['consumerName'] as String?,
          ingestions: ingestions,
          roas: roasOf(entry['roas']),
          now: DateTime.parse(entry['now']! as String),
        );
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['none'] case final String reason) {
          expect(result, isA<NoRedoseTime>());
          expect((result as NoRedoseTime).reason.name, reason);
        } else {
          expect(result, isA<SuggestedRedoseTime>());
          final suggested = result as SuggestedRedoseTime;
          expect(suggested.at, DateTime.parse(expected['at']! as String));
          expect(suggested.at.isUtc, isTrue);
          expect(suggested.basis.name, expected['basis']);
        }
      });
    }
  });

  group('markTaken', () {
    for (final entry in casesOf(fixture, 'markTaken')) {
      test('${entry['name']} (${entry['source']})', () {
        final planned = ingestionFrom(defaults, {
          'consumerName': 'Alex',
          'customUnitId': 'c1',
          'dose': 2,
          ...entry['ingestion']! as Map<String, Object?>,
        });
        final now = DateTime.parse(entry['now']! as String);
        final expected = entry['expect'];
        if (expected == 'error') {
          expect(() => markTaken(planned, now), throwsArgumentError);
          return;
        }
        final times = expected! as Map<String, Object?>;
        final taken = markTaken(planned, now);
        expect(taken.isPlanned, isFalse);
        expect(taken.startAt, DateTime.parse(times['startAt']! as String));
        final end = times['endAt'] as String?;
        expect(taken.endAt, end == null ? null : DateTime.parse(end));
        // Nothing else changes.
        expect(taken.id, planned.id);
        expect(taken.experienceId, planned.experienceId);
        expect(taken.substanceRef, planned.substanceRef);
        expect(taken.route, planned.route);
        expect(taken.dose, planned.dose);
        expect(taken.units, planned.units);
        expect(taken.customUnitId, planned.customUnitId);
        expect(taken.consumerName, planned.consumerName);
        expect(taken.zoneId, planned.zoneId);
        expect(taken.notes, planned.notes);
        expect(taken.isEstimate, planned.isEstimate);
      });
    }
  });

  group('redoseChoices', () {
    for (final entry in casesOf(fixture, 'choices')) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final raw in entry['ingestions']! as List<Object?>)
            ingestionFrom(defaults, raw! as Map<String, Object?>),
        ];
        expect(
          [for (final choice in redoseChoices(ingestions)) choice.id],
          [
            for (final short in entry['expect']! as List<Object?>)
              uuid(short! as String),
          ],
        );
      });
    }
  });

  test('a planned dose stays out of the totals until it is marked as taken '
      '(docs/adr/0036-plan-redose.md, Totals and delete)', () {
    final taken = ingestionFrom(defaults, {
      'startAt': '2026-12-05T21:00:00.000Z',
    });
    final planned = ingestionFrom(defaults, {
      'startAt': '2026-12-06T00:20:00.000Z',
      'dose': 40,
      'isPlanned': true,
    }, id: 'i2');
    final before = doseTotals([taken, planned]);
    expect(before.single.total, 100);
    expect(before.single.knownDoses, 1);
    final after = doseTotals([
      taken,
      markTaken(planned, DateTime.utc(2026, 12, 5, 23, 50)),
    ]);
    expect(after.single.total, 140);
    expect(after.single.knownDoses, 2);
  });

  test('now must be whole UTC milliseconds', () {
    final planned = ingestionFrom(defaults, {
      'startAt': '2026-12-06T00:20:00.000Z',
      'isPlanned': true,
    });
    expect(
      () => markTaken(planned, DateTime(2026, 12, 5, 23)),
      throwsArgumentError,
    );
  });
}
