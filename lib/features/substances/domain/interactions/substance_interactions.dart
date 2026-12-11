// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';

/// The interactions the substance page shows, by severity
/// (docs/SPEC.md, Substances; docs/adr/0025-catalog-search-and-substance-screens.md).
///
/// Each entry is an [InteractionReason]: those whose
/// [InteractionReason.listedBy] is the page's substance come from its own
/// lists, as the dataset writes them; the others come from another
/// substance's list and name this one, or a group it is a member of.
@immutable
final class SubstanceInteractions {
  const new _({
    required this.name,
    required this.dangerous,
    required this.unsafe,
    required this.uncertain,
    required this.hasNoData,
  });

  /// The interactions of the substance called [name] in [dataset].
  ///
  /// Per severity: the substance's own entries in the dataset's order, then
  /// every entry of another substance (in the dataset's order) that names
  /// it or a group it is a member of, unless the substance's own list at
  /// the same severity names that other substance. Throws an
  /// [ArgumentError] when [dataset] has no substance called [name].
  factory of(SubstanceDataset dataset, String name) {
    final substance = dataset.substances
        .where((s) => s.name == name)
        .firstOrNull;
    if (substance == null) {
      throw ArgumentError.value(name, 'name', 'not in the dataset');
    }
    final groups = {for (final g in dataset.interactionGroups) g.id: g};

    List<InteractionReason> entries(InteractionSeverity severity) {
      final own = _targets(substance.interactions, severity);
      final named = {
        for (final t in own)
          if (t is SubstanceTarget) t.name,
      };
      return List.unmodifiable([
        for (final target in own)
          InteractionReason(
            listedBy: name,
            severity: severity,
            target: target,
            group: target is GroupTarget ? groups[target.groupId] : null,
          ),
        for (final other in dataset.substances)
          if (other.name != name && !named.contains(other.name))
            for (final target in _targets(other.interactions, severity))
              if (_matches(target, groups, name))
                InteractionReason(
                  listedBy: other.name,
                  severity: severity,
                  target: target,
                  group: target is GroupTarget ? groups[target.groupId] : null,
                ),
      ]);
    }

    final interactions = substance.interactions;
    return SubstanceInteractions._(
      name: name,
      dangerous: entries(InteractionSeverity.dangerous),
      unsafe: entries(InteractionSeverity.unsafe),
      uncertain: entries(InteractionSeverity.uncertain),
      hasNoData:
          interactions.dangerous.isEmpty &&
          interactions.unsafe.isEmpty &&
          interactions.uncertain.isEmpty,
    );
  }

  /// The substance of the page.
  final String name;

  /// Dangerous entries.
  final List<InteractionReason> dangerous;

  /// Unsafe entries.
  final List<InteractionReason> unsafe;

  /// Uncertain entries.
  final List<InteractionReason> uncertain;

  /// Whether the substance's own lists are all empty: the dataset has no
  /// interaction data for it (Zadrya/Data ADR 5, Known limitations), which
  /// is never "no interactions".
  final bool hasNoData;

  /// The entries of [severity].
  List<InteractionReason> at(InteractionSeverity severity) =>
      switch (severity) {
        InteractionSeverity.dangerous => dangerous,
        InteractionSeverity.unsafe => unsafe,
        InteractionSeverity.uncertain => uncertain,
      };

  static List<InteractionTarget> _targets(
    Interactions interactions,
    InteractionSeverity severity,
  ) => switch (severity) {
    InteractionSeverity.dangerous => interactions.dangerous,
    InteractionSeverity.unsafe => interactions.unsafe,
    InteractionSeverity.uncertain => interactions.uncertain,
  };

  /// Whether another substance's [target] stands for the substance [name]:
  /// it names it, or a group it is a member of. An `other` target never
  /// matches a catalog substance (docs/adr/0019-interaction-engine.md).
  static bool _matches(
    InteractionTarget target,
    Map<String, SubstanceGroup> groups,
    String name,
  ) => switch (target) {
    SubstanceTarget(name: final named) => named == name,
    GroupTarget(:final groupId) =>
      groups[groupId]?.members.contains(name) ?? false,
    OtherTarget() => false,
  };
}
