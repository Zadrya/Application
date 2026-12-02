// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/substances/mass_units.json').readAsStringSync(),
) as Map<String, Object?>;

void main() {
  group('convertDose', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final result = convertDose(
          (entry['amount']! as num).toDouble(),
          from: entry['from']! as String,
          to: entry['to']! as String,
        );
        final expected = entry['expect'] as num?;
        if (expected == null) {
          expect(result, isNull);
        } else {
          expect(result, closeTo(expected, expected.abs() * 1e-12));
        }
      });
    }
  });

  group('MassUnit.parse', () {
    test('reads the three mass units and both spellings of µg', () {
      expect(MassUnit.parse('µg'), MassUnit.microgram);
      expect(MassUnit.parse('μg'), MassUnit.microgram);
      expect(MassUnit.parse('mg'), MassUnit.milligram);
      expect(MassUnit.parse('g'), MassUnit.gram);
    });

    test('refuses anything else', () {
      for (final units in ['mL', 'mg THC', 'kg', 'mcg', 'Mg', '']) {
        expect(MassUnit.parse(units), isNull, reason: units);
      }
    });
  });
}
