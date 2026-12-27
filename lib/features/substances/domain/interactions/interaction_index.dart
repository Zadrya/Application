// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';

/// How serious a combination is, as the dataset lists it, from the least.
enum InteractionSeverity {
  /// Listed under `uncertain`.
  uncertain,

  /// Listed under `unsafe`.
  unsafe,

  /// Listed under `dangerous`: the warning needs explicit confirmation.
  dangerous,
}

/// What the dataset says about a pair, from the least concerning
/// (docs/adr/0019-interaction-engine.md).
enum InteractionLevel {
  /// Both substances have interaction data and nothing matched. This is
  /// never "safe": the dataset has known gaps, so it must be shown as "no
  /// known interaction".
  noneKnown,

  /// At least one substance has no interaction data (unknown, or all lists
  /// empty: [InteractionIndex.hasNoData]) and nothing matched: nothing is
  /// known, which is not the same as no interaction.
  noData,

  /// The highest reason is [InteractionSeverity.uncertain].
  uncertain,

  /// The highest reason is [InteractionSeverity.unsafe].
  unsafe,

  /// The highest reason is [InteractionSeverity.dangerous].
  dangerous;

  /// Whether the warning screen requires explicit confirmation (UC-02).
  bool get requiresConfirmation => this == dangerous;
}

/// One entry of a dataset list that matches the other substance of a pair.
@immutable
final class InteractionReason {
  /// Creates a reason.
  const new({
    required this.listedBy,
    required this.severity,
    required this.target,
    this.group,
  });

  /// The substance whose list has the entry.
  final String listedBy;

  /// The list the entry is in.
  final InteractionSeverity severity;

  /// The entry: the other substance by name, a group it is a member of, or
  /// an `other` name that matches a substance outside the dataset.
  final InteractionTarget target;

  /// The interaction group of a [GroupTarget], to name it in the warning.
  final SubstanceGroup? group;
}

/// What the dataset says about two different substances.
@immutable
final class PairInteraction {
  /// Creates the result.
  const new({
    required this.first,
    required this.second,
    required this.level,
    required this.reasons,
    required this.missingData,
  });

  /// The first substance_ref, as asked.
  final String first;

  /// The second substance_ref, as asked.
  final String second;

  /// The highest severity of [reasons], or why there is none.
  final InteractionLevel level;

  /// Every matching entry, highest severity first; within a severity those
  /// of [first]'s lists before those of [second]'s, in the dataset's order.
  final List<InteractionReason> reasons;

  /// The refs without interaction data: the dataset does not know them, or
  /// lists no interaction at all for them. Shown even when a reason matched.
  final List<String> missingData;
}

/// The pairwise lookup over a dataset (docs/adr/0019-interaction-engine.md).
///
/// Build once when the dataset or the custom substances change.
@immutable
final class InteractionIndex {
  /// Indexes [dataset]. [customNames] maps the substance_ref of each custom
  /// substance (its id) to the name the user gave it.
  new(SubstanceDataset dataset, {Map<String, String> customNames = const {}})
    : _substances = {for (final s in dataset.substances) s.name: s},
      _byName = {
        for (final s in dataset.substances)
          for (final alias in s.aliases) _key(alias): s,
        for (final s in dataset.substances) _key(s.name): s,
      },
      _groups = {for (final g in dataset.interactionGroups) g.id: g},
      _customNames = Map.unmodifiable(customNames);

  final Map<String, Substance> _substances;
  final Map<String, Substance> _byName;
  final Map<String, SubstanceGroup> _groups;
  final Map<String, String> _customNames;

  static String _key(String name) => name.trim().toLowerCase();

  String _nameOf(String ref) => _customNames[ref] ?? ref;

  /// The dataset entry [ref] stands for: the substance of that name, or the
  /// one whose name or alias equals the custom substance's name (or the ref
  /// itself), ignoring case and surrounding spaces. Null when there is none.
  Substance? substance(String ref) =>
      _substances[ref] ?? _byName[_key(_nameOf(ref))];

  /// Whether the dataset has no interaction data for [ref]: it does not know
  /// it, or lists none of its interactions (Zadrya/Data ADR 5, Known
  /// limitations).
  bool hasNoData(String ref) {
    final interactions = substance(ref)?.interactions;
    return interactions == null ||
        (interactions.dangerous.isEmpty &&
            interactions.unsafe.isEmpty &&
            interactions.uncertain.isEmpty);
  }

  /// What the dataset says about [first] and [second]: the highest severity
  /// of a substance target naming the other, a group target whose group has
  /// the other as a member, or an `other` target naming a substance outside
  /// the dataset, read from both lists. Throws an [ArgumentError] when both
  /// stand for the same substance: a redose is not a combination.
  PairInteraction pair(String first, String second) {
    final a = substance(first);
    final b = substance(second);
    if (first == second || (a != null && identical(a, b))) {
      throw ArgumentError.value(second, 'second', 'the same substance');
    }
    final reasons = [
      for (final severity in InteractionSeverity.values.reversed) ...[
        ..._reasons(a, b, second, severity),
        ..._reasons(b, a, first, severity),
      ],
    ];
    final missingData = [
      for (final ref in [first, second])
        if (hasNoData(ref)) ref,
    ];
    final level = reasons.isNotEmpty
        ? InteractionLevel.values.byName(reasons.first.severity.name)
        : missingData.isNotEmpty
        ? InteractionLevel.noData
        : InteractionLevel.noneKnown;
    return PairInteraction(
      first: first,
      second: second,
      level: level,
      reasons: List.unmodifiable(reasons),
      missingData: List.unmodifiable(missingData),
    );
  }

  /// The pairs of [ref] with every catalog substance the data connects it to,
  /// in either list, the highest level first and then in the dataset's order:
  /// what a check of [ref] can find. A pair without a reason is left out; it
  /// is "no data" or "no known interaction", never a clear result.
  List<PairInteraction> listedWith(String ref) {
    final self = substance(ref);
    final pairs = [
      for (final other in _substances.values)
        if (!identical(other, self) && other.name != ref) pair(ref, other.name),
    ];
    return List.unmodifiable([
      for (final level in InteractionLevel.values.reversed)
        for (final pair in pairs)
          if (pair.level == level && pair.reasons.isNotEmpty) pair,
    ]);
  }

  Iterable<InteractionReason> _reasons(
    Substance? listedBy,
    Substance? other,
    String otherRef,
    InteractionSeverity severity,
  ) sync* {
    if (listedBy == null) return;
    final interactions = listedBy.interactions;
    final targets = switch (severity) {
      InteractionSeverity.dangerous => interactions.dangerous,
      InteractionSeverity.unsafe => interactions.unsafe,
      InteractionSeverity.uncertain => interactions.uncertain,
    };
    for (final target in targets) {
      final group = target is GroupTarget ? _groups[target.groupId] : null;
      final matches = switch (target) {
        SubstanceTarget(:final name) => other?.name == name,
        GroupTarget() =>
          other != null && group != null && group.members.contains(other.name),
        OtherTarget(:final name) =>
          other == null && _key(name) == _key(_nameOf(otherRef)),
      };
      if (matches) {
        yield InteractionReason(
          listedBy: listedBy.name,
          severity: severity,
          target: target,
          group: group,
        );
      }
    }
  }
}
