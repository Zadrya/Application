// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/calendar_screen_rules.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

import 'fixture_ingestions.dart';

final Map<String, Object?> fixture = journalFixture('calendar_screen.json');
final Map<String, Object?> defaults =
    journalFixture('experience_grouping.json')['defaults']!
        as Map<String, Object?>;

void main() {
  group('calendarActiveUntil', () {
    for (final entry in casesOf(fixture, 'activeUntil')) {
      test('${entry['name']} (${entry['source']})', () {
        final ingestion = ingestionFrom(
          defaults,
          entry['ingestion']! as Map<String, Object?>,
        );
        final raw = entry['roas'];
        final roas = switch (raw) {
          null => null,
          'base' => [Roa.fromJson(fixture['base'])],
          final List<Object?> list => [for (final r in list) Roa.fromJson(r)],
          _ => throw FormatException('roas: $raw'),
        };
        final until = calendarActiveUntil(ingestion, roas);
        expect(until, DateTime.parse(entry['expect']! as String));
        expect(until.isUtc, isTrue);
        // Where the route has a curve, the cheap reading is the curve's.
        final route = ingestion.route;
        final roa = route is DatasetRoute
            ? roas?.where((r) => r.route == route.route).firstOrNull
            : null;
        if (roa != null) {
          final timeline = SubstanceTimeline.build(
            ingestions: [ingestion],
            roa: roa,
          );
          if (timeline is IntensityCurve) {
            expect(until, timeline.effectsEndAt);
          }
        }
      });
    }
  });

  test('no duration at all gives no effect length', () {
    expect(longestEffectMinutes(null), isNull);
  });

  group('calendarDots', () {
    for (final entry in casesOf(fixture, 'dots')) {
      test('${entry['name']} (${entry['source']})', () {
        final expected = entry['expect']! as Map<String, Object?>;
        final dots = calendarDots(
          (entry['substances']! as List<Object?>).cast<String>(),
        );
        expect(dots.shown, expected['shown']);
        expect(dots.more, expected['more']);
        expect(() => dots.shown.add('LSD'), throwsUnsupportedError);
      });
    }
  });
}
