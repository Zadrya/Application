// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/domain/dose_totals.dart';

import 'fixture_ingestions.dart';

final Map<String, Object?> fixture = journalFixture('experience_grouping.json');
final Map<String, Object?> defaults =
    fixture['defaults']! as Map<String, Object?>;

void main() {
  group('doseTotals', () {
    for (final entry in casesOf(fixture, 'doseTotals')) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final (index, raw)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(defaults, {
              'startAt': DateTime.utc(
                2026,
                11,
                29,
                20,
                index,
              ).toIso8601String(),
              ...raw! as Map<String, Object?>,
            }, id: 'i${index + 1}'),
        ];
        final totals = doseTotals(
          ingestions,
          companions: [
            for (final name in entry['companions'] as List<Object?>? ?? [])
              name! as String,
          ],
        );
        final expected = (entry['expect']! as List<Object?>)
            .cast<Map<String, Object?>>();
        expect(totals, hasLength(expected.length));
        for (final (index, want) in expected.indexed) {
          final got = totals[index];
          final customUnit = want['customUnit'] as String?;
          expect(got.consumerName, want['consumer']);
          expect(got.substanceRef, want['substance']);
          expect(got.units, want['units']);
          expect(
            got.customUnitId,
            customUnit == null ? null : uuid(customUnit),
          );
          final total = want['total'] as num?;
          expect(got.total, total?.toDouble());
          expect(got.knownDoses, want['known']);
          expect(got.unknownDoses, want['unknown']);
          expect(got.includesEstimate, want['estimate']);
        }
      });
    }

    test('totals are values', () {
      DoseTotal total({double? dose = 1}) => DoseTotal(
        consumerName: null,
        substanceRef: 'MDMA',
        units: 'mg',
        customUnitId: null,
        total: dose,
        knownDoses: 1,
        unknownDoses: 0,
        includesEstimate: false,
      );
      expect(total(), total());
      expect(total().hashCode, total().hashCode);
      expect(total(), isNot(total(dose: 2)));
      expect('${total()}', contains('MDMA'));
    });
  });
}
