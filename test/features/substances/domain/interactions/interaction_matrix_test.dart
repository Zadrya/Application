// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_matrix.dart';

import 'interaction_fixtures.dart';

void main() {
  final fixture = readFixture('matrix.json');
  final index = InteractionIndex(
    bundled,
    customNames: (fixture['customNames']! as Map<String, Object?>).map(
      (ref, name) => MapEntry(ref, name! as String),
    ),
  );

  group('InteractionMatrix.of', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final substances = (entry['substances']! as List<Object?>)
            .cast<String>();
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['error'] case final String name) {
          expect(
            () => InteractionMatrix.of(index, substances),
            throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name)),
          );
          return;
        }
        final matrix = InteractionMatrix.of(index, substances);
        expect(matrix.substances, expected['kept'] ?? substances);
        expect(matrix.merged, expected['merged']);
        expect([
          for (final p in matrix.pairs) [p.first, p.second, p.level.name],
        ], expected['pairs']);
        expect(
          matrix.highest,
          expected['highest'] == null ? isNull : levelOf(expected['highest']),
        );
        for (final pair in matrix.pairs) {
          expect(matrix.pairOf(pair.first, pair.second), same(pair));
          expect(matrix.pairOf(pair.second, pair.first), same(pair));
        }
      });
    }
  });

  test('a pair outside the matrix is refused', () {
    final matrix = InteractionMatrix.of(index, const ['LSD', 'Cannabis']);
    expect(
      () => matrix.pairOf('LSD', 'MDMA'),
      throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'b')),
    );
    expect(matrix.pairs.clear, throwsUnsupportedError);
  });
}
