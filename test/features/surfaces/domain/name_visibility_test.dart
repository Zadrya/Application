// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/domain/name_visibility.dart';

/// The reference cases (test/fixtures/README.md).
final List<Map<String, Object?>> cases = [
  for (final raw
      in (jsonDecode(
            File('test/fixtures/surfaces/name_visibility.json')
                .readAsStringSync(),
          ) as Map<String, Object?>)['cases']!
          as List<Object?>)
    raw! as Map<String, Object?>,
];

void main() {
  group('mayShowSubstanceNames reference cases', () {
    for (final entry in cases) {
      test('${entry['name']} (${entry['source']})', () {
        final reading = HideNamesReading.values.byName(
          entry['reading']! as String,
        );
        expect(mayShowSubstanceNames(reading), entry['expect']);
      });
    }

    test('every reading has a case', () {
      expect(
        cases.map((entry) => entry['reading']).toSet(),
        HideNamesReading.values.map((reading) => reading.name).toSet(),
      );
    });
  });
}
