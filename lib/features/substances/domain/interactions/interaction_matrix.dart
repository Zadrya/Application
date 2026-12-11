// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';

/// The risk matrix of the manual checker (docs/SPEC.md, UC-06;
/// docs/adr/0019-interaction-engine.md).
@immutable
final class InteractionMatrix {
  const new _(this.substances, this.merged, this.pairs);

  /// Every pair of the substance_refs [picked], each with each later one.
  ///
  /// Picks that stand for the same dataset substance (a custom substance
  /// named like a catalog substance or one of its aliases, such as a custom
  /// "molly" next to MDMA) are merged into the first of them, never paired:
  /// a redose is not a combination. [merged] says which, so the screen can
  /// tell the user. Throws an [ArgumentError] when fewer than two refs are
  /// given or the same ref is given twice.
  factory of(InteractionIndex index, List<String> picked) {
    if (picked.length < 2) {
      throw ArgumentError.value(picked, 'substances', 'fewer than two');
    }
    if (picked.toSet().length != picked.length) {
      throw ArgumentError.value(picked, 'substances', 'a duplicate');
    }
    final kept = <String>[];
    final merged = <String, String>{};
    for (final ref in picked) {
      final entry = index.substance(ref);
      final same = entry == null
          ? null
          : kept.where((k) => identical(index.substance(k), entry)).firstOrNull;
      if (same == null) {
        kept.add(ref);
      } else {
        merged[ref] = same;
      }
    }
    return InteractionMatrix._(
      List.unmodifiable(kept),
      Map.unmodifiable(merged),
      List.unmodifiable([
        for (var i = 0; i < kept.length; i++)
          for (var j = i + 1; j < kept.length; j++)
            index.pair(kept[i], kept[j]),
      ]),
    );
  }

  /// The substances of the matrix, in the order picked, without the merged
  /// ones.
  final List<String> substances;

  /// Each merged pick, mapped to the pick of [substances] it stands for.
  final Map<String, String> merged;

  /// Every pair, in the order of [substances]: the first with each later
  /// one, then the second, and so on.
  final List<PairInteraction> pairs;

  /// The highest level of all pairs, or null when merging left a single
  /// substance. It can hide a pair's missing data: the screen shows each
  /// pair's [PairInteraction.missingData] too.
  InteractionLevel? get highest => pairs.isEmpty
      ? null
      : pairs.map((p) => p.level).reduce((a, b) => a.index >= b.index ? a : b);

  /// The pair of [a] and [b], in either order. Throws an [ArgumentError]
  /// when they are not two different substances of the matrix.
  PairInteraction pairOf(String a, String b) {
    for (final pair in pairs) {
      if ((pair.first == a && pair.second == b) ||
          (pair.first == b && pair.second == a)) {
        return pair;
      }
    }
    throw ArgumentError.value(b, 'b', 'not a pair of the matrix');
  }
}
