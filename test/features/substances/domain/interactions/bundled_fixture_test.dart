// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'interaction_fixtures.dart';

/// Checks the bundled reference cases against the raw dataset JSON, without
/// the engine: the reasons of a pair are exactly the entries of both lists
/// that name the other substance or a group it is a member of, plus the
/// `other` entries the case expects, and a matrix level is the highest of
/// those entries. A new dataset that changes a pair fails here, naming the
/// case to update.
void main() {
  final substances = {
    for (final s
        in (bundledJson['substances']! as List<Object?>)
            .cast<Map<String, Object?>>())
      s['name']! as String: s,
  };
  final members = {
    for (final g
        in (bundledJson['interactionGroups']! as List<Object?>)
            .cast<Map<String, Object?>>())
      g['id']! as String: (g['members']! as List<Object?>).toSet(),
  };
  const severities = ['dangerous', 'unsafe', 'uncertain'];

  /// Every entry of [listedBy]'s lists, as 'listedBy|severity|target', that
  /// names [other], a group with [other] as a member, or (for an `other`
  /// entry) anything.
  Set<String> entries(String listedBy, String other) {
    final lists =
        substances[listedBy]!['interactions']! as Map<String, Object?>;
    return {
      for (final severity in severities)
        for (final t in lists[severity]! as List<Object?>)
          if (t case {'kind': 'substance', 'name': final String name}
              when name == other)
            '$listedBy|$severity|substance:$name'
          else if (t case {'kind': 'group', 'groupId': final String id}
              when members[id]!.contains(other))
            '$listedBy|$severity|group:$id'
          else if (t case {'kind': 'other', 'name': final String name})
            '$listedBy|$severity|other:$name',
    };
  }

  /// Whether the dataset has no interaction data for [name]: not in it, or
  /// all three lists empty (Zadrya/Data ADR 5, Known limitations).
  bool noData(String name) =>
      !substances.containsKey(name) ||
      severities.every(
        (s) => ((substances[name]!['interactions']! as Map)[s] as List).isEmpty,
      );

  Set<String> matching(String a, String b) => {
    ...entries(a, b),
    ...entries(b, a),
  }.where((e) => !e.contains('|other:')).toSet();

  test('no name or alias of the bundled dataset stands for two substances '
      '(docs/adr/0019-interaction-engine.md: a custom name resolves to the '
      'catalog substance of that name or alias)', () {
    final owners = <String, Set<String>>{};
    for (final MapEntry(key: name, value: substance) in substances.entries) {
      for (final text in [name, ...(substance['aliases']! as List<Object?>)]) {
        final key = (text! as String).trim().toLowerCase();
        owners.putIfAbsent(key, () => {}).add(name);
      }
    }
    final shared = {
      for (final MapEntry(:key, :value) in owners.entries)
        if (value.length > 1) key: value,
    };
    expect(shared, isEmpty, reason: 'names or aliases of several substances');
  });

  group('pairs.json', () {
    for (final raw in readFixture('pairs.json')['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      if (entry['dataset'] != 'bundled') continue;
      test('${entry['name']} matches the bundled dataset', () {
        final [a, b] = (entry['pair']! as List<Object?>).cast<String>();
        final expected = entry['expect']! as Map<String, Object?>;
        final reasons = {
          for (final r in expected['reasons']! as List<Object?>)
            (r! as List<Object?>).join('|'),
        };
        final known = [a, b].where(substances.containsKey).toList();
        final listed = {for (final k in known) ...entries(k, a == k ? b : a)};
        expect(listed, containsAll(reasons));
        if (known.length == 2) expect(matching(a, b), reasons);
        expect(expected['missingData'], [a, b].where(noData).toList());
      });
    }
  });

  group('matrix.json', () {
    for (final raw in readFixture('matrix.json')['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      final expected = entry['expect']! as Map<String, Object?>;
      if (expected['pairs'] case final List<Object?> pairs) {
        test('${entry['name']} matches the bundled dataset', () {
          for (final [a as String, b as String, level as String]
              in pairs.cast<List<Object?>>()) {
            if (!substances.containsKey(a) || !substances.containsKey(b)) {
              expect(level, 'noData');
              continue;
            }
            final found = matching(a, b).map((e) => e.split('|')[1]);
            final highest = severities.where(found.contains).firstOrNull;
            final none = noData(a) || noData(b) ? 'noData' : 'noneKnown';
            expect(highest ?? none, level, reason: '$a, $b');
          }
        });
      }
    }
  });
}
