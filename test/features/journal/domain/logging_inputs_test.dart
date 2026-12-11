// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/domain/logging_inputs.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';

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

void main() {
  group('parseDoseInput reference cases', () {
    for (final entry in casesOf('doseInput')) {
      test('${entry['name']} (${entry['source']})', () {
        final result = parseDoseInput(
          entry['text']! as String,
          decimalSeparator: entry['decimalSeparator']! as String,
        );
        switch (entry['expect']) {
          case 'empty':
            expect(result, const DoseInputEmpty());
          case {'invalid': final String reason}:
            expect(
              result,
              DoseInputInvalid(DoseInputError.values.byName(reason)),
            );
          case final num value:
            expect(result, DoseInputValue(value.toDouble()));
          default:
            fail('unknown expectation ${entry['expect']}');
        }
      });
    }
  });

  test('a decimal separator other than a point or a comma is refused', () {
    expect(
      () => parseDoseInput('1', decimalSeparator: '٫'),
      throwsArgumentError,
    );
  });

  group('unitChoices reference cases', () {
    for (final entry in casesOf('unitChoices')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(unitChoices(entry['baseUnit'] as String?), entry['expect']);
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
