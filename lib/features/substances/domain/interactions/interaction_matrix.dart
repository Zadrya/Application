// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';

/// The risk matrix of the manual checker (docs/SPEC.md, UC-06;
/// docs/adr/0019-interaction-engine.md).
@immutable
final class InteractionMatrix {
  const new _(this.substances, this.pairs);

  /// Every pair of [substances], each substance_ref with each later one.
  /// Throws an [ArgumentError] when fewer than two are given or one is
  /// given twice.
  factory of(InteractionIndex index, List<String> substances) {
    if (substances.length < 2) {
      throw ArgumentError.value(substances, 'substances', 'fewer than two');
    }
    if (substances.toSet().length != substances.length) {
      throw ArgumentError.value(substances, 'substances', 'a duplicate');
    }
    return InteractionMatrix._(
      List.unmodifiable(substances),
      List.unmodifiable([
        for (var i = 0; i < substances.length; i++)
          for (var j = i + 1; j < substances.length; j++)
            index.pair(substances[i], substances[j]),
      ]),
    );
  }

  /// The substances picked, in order.
  final List<String> substances;

  /// Every pair, in the order of [substances]: the first with each later
  /// one, then the second, and so on.
  final List<PairInteraction> pairs;

  /// The highest level of all pairs.
  InteractionLevel get highest =>
      pairs.map((p) => p.level).reduce((a, b) => a.index >= b.index ? a : b);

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
