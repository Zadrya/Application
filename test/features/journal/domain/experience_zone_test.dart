// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:zadrya/features/journal/domain/experience_zone.dart';

import 'fixture_ingestions.dart';

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final fixture = journalFixture('experience_zone.json');
  final defaults = fixture['defaults']! as Map<String, Object?>;

  group('experienceZoneId reference cases', () {
    for (final entry
        in (fixture['cases']! as List<Object?>).cast<Map<String, Object?>>()) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestions = [
          for (final (index, raw)
              in (entry['ingestions']! as List<Object?>).indexed)
            ingestionFrom(
              defaults,
              raw! as Map<String, Object?>,
              id: 'i${index + 1}',
            ),
        ];
        final unknown = {
          for (final short in (entry['unknownZones']! as List<Object?>))
            uuid(short! as String),
        };
        expect(
          experienceZoneId(ingestions, unknownZones: unknown),
          entry['expect'],
        );
      });
    }
  });
}
