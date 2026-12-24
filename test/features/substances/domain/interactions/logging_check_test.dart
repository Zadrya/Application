// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/logging_check.dart';

import 'interaction_fixtures.dart';

final loggingAt = DateTime.utc(2026, 12, 2, 12);

DateTime minutesFromLogging(num minutes) =>
    loggingAt.add(Duration(minutes: minutes.toInt()));

Ingestion ingestionFrom(int index, Map<String, Object?> json) => Ingestion(
  id: '019ad2a0-0000-7000-8000-${(index + 1).toString().padLeft(12, '0')}',
  experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
  substanceRef: json['substance']! as String,
  route: IngestionRoute.parse(json['route'] as String? ?? 'oral'),
  units: 'mg',
  startAt: minutesFromLogging(json['at']! as num),
  endAt: json['end'] == null ? null : minutesFromLogging(json['end']! as num),
  zoneId: 'Europe/Madrid',
  consumerName: json['consumer'] as String?,
  isPlanned: json['planned'] as bool? ?? false,
);

void main() {
  final fixture = readFixture('logging_check.json');
  final index = InteractionIndex(
    syntheticDataset(fixture['dataset']! as Map<String, Object?>),
  );

  group('LoggingCheck.run', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final (i, json)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(i, json! as Map<String, Object?>),
        ];
        final options = entry['options'] as Map<String, Object?>? ?? const {};
        final check = LoggingCheck.run(
          index: index,
          substanceRef: entry['logged'] as String? ?? 'Logged',
          at: loggingAt,
          ingestions: ingestions,
          consumerName: options['consumer'] as String?,
          allConsumers: options['allConsumers'] as bool? ?? false,
          window: Duration(hours: options['windowHours'] as int? ?? 24),
        );
        final expected = entry['expect']! as Map<String, Object?>;
        expect([
          for (final e in check.entries)
            {
              'substance': e.interaction.second,
              'level': e.interaction.level.name,
              'ingestions': [
                for (final i in e.ingestions) ingestions.indexOf(i),
              ],
              'stillActive': e.stillActive,
              if (e.onlyFollows) 'onlyFollows': true,
            },
        ], expected['entries']);
        for (final e in check.entries) {
          expect(e.interaction.first, entry['logged'] as String? ?? 'Logged');
        }
        expect(check.requiresConfirmation, expected['requiresConfirmation']);
      });
    }
  });

  test('the default window is 24 h', () {
    expect(defaultInteractionWindow, const Duration(hours: 24));
  });

  test('the level of a noData entry never reads as no known interaction', () {
    expect(
      InteractionLevel.noData.index,
      greaterThan(InteractionLevel.noneKnown.index),
    );
  });
}
