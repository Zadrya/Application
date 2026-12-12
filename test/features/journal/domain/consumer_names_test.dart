// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/consumer_names.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) => [
  for (final raw
      in (fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    raw! as Map<String, Object?>,
];

void main() {
  group('consumerKey reference cases', () {
    for (final entry in casesOf('key')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(consumerKey(entry['value'] as String?), entry['expect']);
      });
    }
  });

  group('sameConsumer reference cases', () {
    for (final entry in casesOf('same')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          sameConsumer(entry['a'] as String?, entry['b'] as String?),
          entry['expect'],
        );
        expect(
          sameConsumer(entry['b'] as String?, entry['a'] as String?),
          entry['expect'],
        );
      });
    }
  });

  group('normalizeConsumerName reference cases', () {
    for (final entry in casesOf('normalize')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          normalizeConsumerName(entry['input'] as String?, [
            for (final name in entry['known']! as List<Object?>)
              name as String?,
          ]),
          entry['expect'],
        );
      });
    }
  });

  group('companionsOf reference cases', () {
    for (final entry in casesOf('companions')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          companionsOf([
            for (final name in entry['stored']! as List<Object?>)
              name as String?,
          ]),
          entry['expect'],
        );
      });
    }
  });

  test('the canonical spelling of every stored name is the same person', () {
    const stored = ['alex', 'Alex', ' ALEX ', 'Sam'];
    for (final name in stored) {
      final canonical = normalizeConsumerName(name, stored);
      expect(sameConsumer(canonical, name), isTrue);
      expect(companionsOf(stored), contains(canonical));
    }
  });
}
