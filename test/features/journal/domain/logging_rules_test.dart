// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/logging_rules.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/logging_rules.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) => [
  for (final raw
      in (fixture[section]! as Map<String, Object?>)['cases']! as List<Object?>)
    raw! as Map<String, Object?>,
];

Ingestion ingestion(Map<String, Object?> json) => Ingestion(
  id: '019ad2a0-0000-7000-8000-000000000001',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: 'Caffeine',
  route: const DatasetRoute(AdministrationRoute.oral),
  units: 'mg',
  startAt: DateTime.parse(json['startAt']! as String),
  endAt: json['endAt'] == null
      ? null
      : DateTime.parse(json['endAt']! as String),
  zoneId: 'Europe/Madrid',
  isPlanned: json['isPlanned']! as bool,
);

void main() {
  group('isUnplannedFuture reference cases', () {
    final defaultNow =
        (fixture['future']! as Map<String, Object?>)['now']! as String;
    for (final entry in casesOf('future')) {
      test('${entry['name']} (${entry['source']})', () {
        final now = DateTime.parse((entry['now'] ?? defaultNow) as String);
        final value = ingestion(entry);
        if (entry['expect'] == 'invalid') {
          expect(
            () => isUnplannedFuture(value, now),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.name,
                'name',
                entry['field'],
              ),
            ),
          );
        } else {
          expect(isUnplannedFuture(value, now), entry['expect']);
        }
      });
    }
  });

  group('normalizeConsumerName reference cases', () {
    for (final entry in casesOf('consumer')) {
      test('${entry['name']} (${entry['source']})', () {
        final known = (entry['known']! as List<Object?>).cast<String>();
        expect(
          normalizeConsumerName(entry['input'] as String?, known),
          entry['expect'],
        );
      });
    }
  });

  test('the stored spelling does not depend on the order of the names', () {
    expect(normalizeConsumerName('ALEX', ['Alex', 'alex']), 'Alex');
  });
}
