// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/logging_inputs.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/logging_inputs.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) => [
  for (final raw
      in (fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    raw! as Map<String, Object?>,
];

double? number(Object? json) => (json as num?)?.toDouble();

List<Roa> roasOf(Map<String, Object?> entry) => [
  for (final name in entry['roas']! as List<Object?>)
    Roa(route: AdministrationRoute.values.byName(name! as String)),
];

final now = DateTime.utc(2026, 12, 11, 12);

Ingestion ingestionOf(int index, Map<String, Object?> json) => Ingestion(
  id: '019ad2a0-0000-7000-8000-${(index + 1).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: json['substance'] as String? ?? 'MDMA',
  route: IngestionRoute.parse(json['route']! as String),
  units: 'mg',
  startAt: now.add(Duration(minutes: json['at']! as int)),
  zoneId: 'Europe/Madrid',
  consumerName: json['consumer'] as String?,
  isPlanned: json['planned'] as bool? ?? false,
);

void main() {
  group('routeChoices reference cases', () {
    for (final entry in casesOf('routeChoices')) {
      test('${entry['name']} (${entry['source']})', () {
        expect([
          for (final route in routeChoices(roasOf(entry))) route.name,
        ], entry['expect']);
      });
    }
  });

  group('startingRoute reference cases', () {
    for (final entry in casesOf('startingRoute')) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = entry['ingestions']! as List<Object?>;
        final route = startingRoute(
          substanceRef: 'MDMA',
          ingestions: [
            for (final (i, json) in ingestions.indexed)
              ingestionOf(i, json! as Map<String, Object?>),
          ],
          roas: roasOf(entry),
        );
        expect(route?.name, entry['expect']);
      });
    }
  });

  group('startingUnit reference cases', () {
    for (final entry in casesOf('startingUnit')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          startingUnit(
            customSubstanceUnits: entry['customSubstanceUnits'] as String?,
            routeUnits: entry['routeUnits'] as String?,
            catalogDoseUnits: (entry['catalogDoseUnits']! as List<Object?>)
                .cast<String>(),
          ),
          entry['expect'],
        );
      });
    }
  });

  test('a dose without any boundary is no dose data', () {
    expect(hasDoseData(null), isFalse);
    expect(hasDoseData(const Dose(units: 'mg')), isFalse);
    expect(hasDoseData(const Dose(units: 'mg', heavyMin: 1)), isTrue);
  });

  group('unitChoices reference cases', () {
    for (final entry in casesOf('unitChoices')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(unitChoices(entry['baseUnit'] as String?), entry['expect']);
      });
    }
  });

  group('unitKept reference cases', () {
    for (final entry in casesOf('unitKept')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          unitKept(
            entry['unit']! as String,
            baseUnit: entry['baseUnit'] as String?,
          ),
          entry['expect'],
        );
      });
    }
  });

  group('customUnitBaseUnit reference cases', () {
    for (final entry in casesOf('baseUnit')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          customUnitBaseUnit(
            customSubstanceUnits: entry['customSubstanceUnits'] as String?,
            catalogDoseUnits: [
              for (final unit in entry['catalogDoseUnits']! as List<Object?>)
                unit! as String,
            ],
          ),
          entry['expect'],
        );
      });
    }
  });

  group('resolveCustomUnitDose reference cases', () {
    for (final entry in casesOf('customUnitDose')) {
      test('${entry['name']} (${entry['source']})', () {
        final unit = CustomUnit(
          id: '019ad2a0-0000-7000-8000-0000000000a1',
          substanceRef: 'MDMA',
          name: 'blue pill',
          unit: 'pill',
          createdAt: DateTime.utc(2026, 12),
          dosePerUnit: number(entry['dosePerUnit']),
          isEstimate: entry['unitIsEstimate']! as bool,
        );
        CustomUnitDose resolve() => resolveCustomUnitDose(
          count: number(entry['count']),
          unit: unit,
          countIsEstimate: entry['countIsEstimate']! as bool,
          countDeviation: number(entry['countDeviation']),
        );
        if (entry['expect'] == 'invalid') {
          expect(
            resolve,
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.name,
                'name',
                entry['field'],
              ),
            ),
          );
          return;
        }
        final expected = entry['expect']! as Map<String, Object?>;
        expect(
          resolve(),
          CustomUnitDose(
            amount: number(expected['amount']),
            deviation: number(expected['deviation']),
            isEstimate: expected['isEstimate']! as bool,
          ),
        );
      });
    }
  });
}
