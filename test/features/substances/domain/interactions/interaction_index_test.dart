// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';

import 'interaction_fixtures.dart';

void main() {
  final fixture = readFixture('pairs.json');
  final customNames = (fixture['customNames']! as Map<String, Object?>).map(
    (ref, name) => MapEntry(ref, name! as String),
  );
  final synthetic = fixture['synthetic']! as Map<String, Object?>;
  final indexes = {
    'bundled': InteractionIndex(bundled, customNames: customNames),
    'synthetic': InteractionIndex(
      syntheticDataset(
        synthetic['substances']! as Map<String, Object?>,
        groups: synthetic['groups']! as Map<String, Object?>,
      ),
      customNames: customNames,
    ),
  };

  group('InteractionIndex.pair', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final index = indexes[entry['dataset']]!;
        final [first, second] = (entry['pair']! as List<Object?>)
            .cast<String>();
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['error'] case final String name) {
          expect(
            () => index.pair(first, second),
            throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name)),
          );
          return;
        }
        final result = index.pair(first, second);
        expect(result.first, first);
        expect(result.second, second);
        expect(result.level, levelOf(expected['level']));
        expect([
          for (final r in result.reasons)
            [r.listedBy, r.severity.name, targetText(r.target)],
        ], expected['reasons']);
        expect(result.missingData, expected['missingData']);
        for (final reason in result.reasons) {
          final target = reason.target;
          expect(
            reason.group?.id,
            target is GroupTarget ? target.groupId : isNull,
          );
        }
      });
    }
  });

  group('InteractionIndex.listedWith', () {
    for (final raw in fixture['listedWith']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final ref = entry['ref']! as String;
        final pairs = indexes[entry['dataset']]!.listedWith(ref);
        expect(
          pairs.map((p) => p.first).toSet(),
          pairs.isEmpty ? <String>{} : {ref},
        );
        expect([
          for (final p in pairs) [p.second, p.level.name],
        ], entry['expect']);
      });
    }
  });

  test('only dangerous requires explicit confirmation', () {
    expect(
      [
        for (final level in InteractionLevel.values)
          if (level.requiresConfirmation) level,
      ],
      [InteractionLevel.dangerous],
    );
  });

  test('the dataset entry of a ref, or null outside the dataset', () {
    final index = indexes['bundled']!;
    expect(index.substance('MDMA')?.name, 'MDMA');
    expect(index.substance(customBlend), isNull);
  });
}
