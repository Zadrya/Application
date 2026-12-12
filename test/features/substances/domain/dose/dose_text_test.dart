// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/substances/domain/dose/dose_text.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/substances/dose_text.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) => [
  for (final raw
      in (fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    raw! as Map<String, Object?>,
];

void main() {
  group('parseDoseText reference cases', () {
    for (final entry in casesOf('parse')) {
      test('${entry['name']} (${entry['source']})', () {
        final result = parseDoseText(entry['text']! as String);
        switch (entry['expect']) {
          case 'empty':
            expect(result, const DoseTextEmpty());
          case {'invalid': final String reason}:
            expect(
              result,
              DoseTextInvalid(DoseTextError.values.byName(reason)),
            );
          case final num value:
            expect(result, DoseTextValue(value.toDouble()));
          default:
            fail('unknown expectation ${entry['expect']}');
        }
      });
    }
  });

  group('formatDoseText reference cases', () {
    for (final entry in casesOf('format')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          formatDoseText(
            (entry['value']! as num).toDouble(),
            decimalSeparator: entry['separator']! as String,
          ),
          entry['expect'],
        );
      });
    }
  });

  test('every formatted dose in range reads back as the same value', () {
    for (final entry in casesOf('parse')) {
      if (entry['expect'] case final num value) {
        final text = formatDoseText(value.toDouble(), decimalSeparator: ',');
        // Three decimals after a whole part other than zero are refused as
        // ambiguous, so only the other texts read back.
        final result = parseDoseText(text);
        if (result is DoseTextInvalid) {
          expect(result.error, DoseTextError.ambiguous, reason: text);
        } else {
          expect(result, DoseTextValue(value.toDouble()), reason: text);
        }
      }
    }
  });

  test('a decimal separator other than a point or a comma is refused', () {
    expect(() => formatDoseText(1, decimalSeparator: '٫'), throwsArgumentError);
  });

  test('negative values keep their sign', () {
    expect(formatDoseText(-1.5e-7, decimalSeparator: '.'), '-0.00000015');
  });

  test('results compare by value', () {
    expect(const DoseTextValue(1), const DoseTextValue(1));
    expect(const DoseTextValue(1).hashCode, const DoseTextValue(1).hashCode);
    expect(
      const DoseTextInvalid(DoseTextError.zero).hashCode,
      const DoseTextInvalid(DoseTextError.zero).hashCode,
    );
    expect(const DoseTextEmpty().hashCode, const DoseTextEmpty().hashCode);
    expect(const DoseTextValue(1.5).toString(), contains('1.5'));
    expect(
      const DoseTextInvalid(DoseTextError.zero).toString(),
      contains('zero'),
    );
  });
}
