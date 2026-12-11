// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/substance_interactions.dart';

import 'interaction_fixtures.dart';

/// The fixture notation of [reason]: [listedBy, target], with a `?` after a
/// group target whose group is not in the dataset.
List<String> _notation(InteractionReason reason) {
  final unresolved = reason.target is GroupTarget && reason.group == null;
  return [
    reason.listedBy,
    '${targetText(reason.target)}${unresolved ? '?' : ''}',
  ];
}

void main() {
  final fixture = readFixture('substance_interactions.json');
  final dataset = syntheticDataset(
    fixture['substances']! as Map<String, Object?>,
    groups: fixture['groups']! as Map<String, Object?>,
  );

  group('SubstanceInteractions.of', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final name = entry['substance']! as String;
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected['error'] case final String argument) {
          expect(
            () => SubstanceInteractions.of(dataset, name),
            throwsA(
              isA<ArgumentError>().having((e) => e.name, 'name', argument),
            ),
          );
          return;
        }
        final result = SubstanceInteractions.of(dataset, name);
        expect(result.name, name);
        for (final severity in InteractionSeverity.values) {
          final reasons = result.at(severity);
          expect(
            reasons.map(_notation).toList(),
            expected[severity.name],
            reason: severity.name,
          );
          for (final reason in reasons) {
            expect(reason.severity, severity);
            if (reason.group case final group?) {
              expect(group.id, (reason.target as GroupTarget).groupId);
            }
          }
          expect(reasons.clear, throwsUnsupportedError);
        }
        expect(result.hasNoData, expected['noData']);
      });
    }
  });

  test('the bundled Ibogaine page shows a dangerous entry through a group', () {
    // docs/adr/0019-interaction-engine.md, Missing data: Ibogaine lists no
    // interaction, and Alcohol lists Depressants, of which it is a member.
    final result = SubstanceInteractions.of(bundled, 'Ibogaine');
    expect(result.hasNoData, isTrue);
    expect(result.dangerous.map((r) => r.listedBy), contains('Alcohol'));
  });
}
