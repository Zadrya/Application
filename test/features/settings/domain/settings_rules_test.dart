// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/settings/domain/custom_unit_input.dart';
import 'package:zadrya/features/settings/domain/grouping_window_choices.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/settings/settings_rules.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) => [
  for (final raw
      in (fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    raw! as Map<String, Object?>,
];

void main() {
  group('isValidGroupingWindow reference cases', () {
    for (final entry in casesOf('validWindow')) {
      test('${entry['name']} (${entry['source']})', () {
        final window = entry.containsKey('seconds')
            ? Duration(seconds: entry['seconds']! as int)
            : Duration(minutes: entry['minutes']! as int);
        expect(isValidGroupingWindow(window), entry['expect']);
      });
    }
  });

  group('groupingWindowOptions reference cases', () {
    for (final entry in casesOf('windowOptions')) {
      test('${entry['name']} (${entry['source']})', () {
        final options = groupingWindowOptions(
          Duration(minutes: entry['current']! as int),
        );
        expect(options.map((d) => d.inMinutes).toList(), entry['expect']);
      });
    }

    test('the default window is a preset', () {
      expect(groupingWindowPresets, contains(const Duration(hours: 12)));
      expect(groupingWindowPresets.every(isValidGroupingWindow), isTrue);
    });
  });

  group('formatDosePerUnit reference cases', () {
    for (final entry in casesOf('format')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          formatDosePerUnit(
            (entry['value']! as num).toDouble(),
            decimalSeparator: entry['separator']! as String,
          ),
          entry['expect'],
        );
      });
    }
  });

  group('cleanUnitLabel reference cases', () {
    for (final entry in casesOf('label')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(cleanUnitLabel(entry['text']! as String), entry['expect']);
      });
    }
  });
}
