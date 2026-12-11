// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/stats/domain/dose_history.dart';

import 'stats_fixture.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/stats/dose_history.json').readAsStringSync(),
) as Map<String, Object?>;

void main() {
  group('doseHistory', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final (:ingestions, localDateOf: _) = ingestionsFrom(
          entry['ingestions'],
        );
        final history = doseHistory(
          ingestions,
          substanceRef: entry['substance']! as String,
          consumerName: entry['consumer'] as String?,
        );
        expect(
          [
            for (final item in history)
              [item.ingestion.id, item.sincePrevious?.inMinutes],
          ],
          [
            for (final pair in entry['expect']! as List<Object?>)
              switch (pair! as List<Object?>) {
                [final id, final minutes] => [fixtureId(id! as int), minutes],
                _ => throw FormatException('an entry is [id, minutes]: $pair'),
              },
          ],
        );
      });
    }

    test('cannot be changed', () {
      final (:ingestions, localDateOf: _) = ingestionsFrom([
        {
          'id': 1,
          'substance': 'MDMA',
          'dose': 1,
          'startAt': '2026-11-20T20:00:00Z',
          'localDate': '2026-11-20',
        },
      ]);
      final history = doseHistory(ingestions, substanceRef: 'MDMA');
      expect(history.clear, throwsUnsupportedError);
    });
  });
}
