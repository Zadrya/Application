// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';
import 'package:zadrya/features/substances/domain/interactions/active_window.dart';

Map<String, Object?> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

void main() {
  final fixture = _json('test/fixtures/substances/effect_duration.json');

  group('EffectDuration.of', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final duration = entry['duration'] as Map<String, Object?>?;
        final effects = EffectDuration.of(
          duration == null ? null : PhaseDurations.fromJson(duration),
        );
        final expected = entry['expect'] as Map<String, Object?>?;
        expect(effects?.minutes, expected?['minutes']);
        expect(effects?.isEndKnown, expected?['isEndKnown']);
      });
    }
  });

  test('the bundled routes whose end is not known are the listed ones', () {
    final dataset = SubstanceDataset.fromJson(
      _json('assets/dataset/substances.json'),
    );
    expect([
      for (final substance in dataset.substances)
        for (final roa in substance.roas)
          if (EffectDuration.of(roa.duration) case EffectDuration(
            :final minutes,
            isEndKnown: false,
          ))
            {
              'substance': substance.name,
              'route': roa.route.name,
              'minutes': minutes,
              'active': longestActiveMinutes(roa.duration),
            },
    ], unorderedEquals(fixture['bundled']! as List<Object?>));
  });
}
