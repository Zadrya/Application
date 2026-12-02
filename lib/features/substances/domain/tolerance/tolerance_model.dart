// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/substances/domain/tolerance/tolerance_estimate.dart';

export 'package:zadrya/features/substances/domain/tolerance/tolerance_estimate.dart';

/// What the tolerance model reads from the dataset: each substance's
/// tolerance by canonical name, and the cross-tolerance groups.
@immutable
final class ToleranceCatalog {
  /// Creates a catalog; a substance without tolerance maps to null.
  new({
    required Map<String, Tolerance?> tolerances,
    required List<SubstanceGroup> groups,
  }) : _tolerances = Map.unmodifiable(tolerances),
       _groups = {for (final g in groups) g.id: g};

  /// The catalog of [dataset].
  factory of(SubstanceDataset dataset) => ToleranceCatalog(
    tolerances: {for (final s in dataset.substances) s.name: s.tolerance},
    groups: dataset.crossToleranceGroups,
  );

  final Map<String, Tolerance?> _tolerances;
  final Map<String, SubstanceGroup> _groups;
}

/// The recovery times of one substance, from the end of an ingestion.
typedef _Decay = ({Duration? half, Duration zero});

/// The longest time of [time] (docs/adr/0020-tolerance-model.md), null when
/// it has no positive finite number.
Duration? _longest(ToleranceTime? time) {
  final max = time?.max;
  if (max == null || !max.isFinite || max <= 0) return null;
  return Duration(milliseconds: (max * Duration.millisecondsPerMinute).round());
}

_Decay? _decayOf(ToleranceCatalog catalog, String substance) {
  final tolerance = catalog._tolerances[substance];
  final zero = _longest(tolerance?.zero);
  if (zero == null) return null;
  final half = _longest(tolerance?.half);
  return (half: half != null && half < zero ? half : null, zero: zero);
}

ToleranceContribution _contribute(
  ToleranceCatalog catalog,
  Ingestion ingestion,
  _Decay decay, {
  required bool isCross,
}) {
  final end = ingestion.endAt ?? ingestion.startAt;
  return ToleranceContribution(
    ingestion: ingestion,
    isCross: isCross,
    start: ingestion.startAt,
    recoveryFrom: end,
    halfAt: decay.half == null ? null : end.add(decay.half!),
    zeroAt: end.add(decay.zero),
    buildUp: catalog._tolerances[ingestion.substanceRef]?.full,
  );
}

/// The ingestions that count: not planned, and taken by [consumer] (null is
/// the user).
Iterable<Ingestion> _counted(
  Iterable<Ingestion> ingestions,
  String? consumer,
) => ingestions.where((i) => !i.isPlanned && i.consumerName == consumer);

/// Counts each ingestion of [members] with its own substance's times, or as
/// uncounted when it has none; [isCross] tells which are cross.
ToleranceTimeline _timeline(
  ToleranceCatalog catalog,
  Iterable<Ingestion> ingestions,
  Set<String> members, {
  required bool Function(String substance) isCross,
  String? buildUp,
}) {
  final contributions = <ToleranceContribution>[];
  final uncounted = <Ingestion>[];
  for (final ingestion in ingestions) {
    final substance = ingestion.substanceRef;
    if (!members.contains(substance)) continue;
    final decay = _decayOf(catalog, substance);
    if (decay == null) {
      uncounted.add(ingestion);
    } else {
      contributions.add(
        _contribute(catalog, ingestion, decay, isCross: isCross(substance)),
      );
    }
  }
  contributions.sort((a, b) => a.start.compareTo(b.start));
  return ToleranceTimeline(
    contributions: contributions,
    uncounted: uncounted,
    buildUp: buildUp,
  );
}

/// The estimated tolerance of [substance] (a canonical name or a custom
/// substance id) for [consumer] (null is the user): its own ingestions, and
/// as cross contributions those of the other members of its cross-tolerance
/// groups (docs/adr/0020-tolerance-model.md).
ToleranceEstimate estimateSubstanceTolerance(
  ToleranceCatalog catalog,
  String substance,
  Iterable<Ingestion> ingestions, {
  String? consumer,
}) {
  if (!catalog._tolerances.containsKey(substance)) {
    return const NoToleranceData(NoToleranceDataReason.notInDataset);
  }
  if (_decayOf(catalog, substance) == null) {
    return const NoToleranceData(NoToleranceDataReason.noTimes);
  }
  final members = {
    substance,
    for (final group in catalog._groups.values)
      if (group.members.contains(substance)) ...group.members,
  };
  return _timeline(
    catalog,
    _counted(ingestions, consumer),
    members,
    isCross: (name) => name != substance,
    buildUp: catalog._tolerances[substance]?.full,
  );
}

/// The estimated tolerance of the cross-tolerance group [groupId] for
/// [consumer] (null is the user): the ingestions of every member, each with
/// its own substance's times.
ToleranceEstimate estimateGroupTolerance(
  ToleranceCatalog catalog,
  String groupId,
  Iterable<Ingestion> ingestions, {
  String? consumer,
}) {
  final group = catalog._groups[groupId];
  if (group == null) {
    return const NoToleranceData(NoToleranceDataReason.notInDataset);
  }
  if (group.members.every((m) => _decayOf(catalog, m) == null)) {
    return const NoToleranceData(NoToleranceDataReason.noTimes);
  }
  return _timeline(
    catalog,
    _counted(ingestions, consumer),
    group.members.toSet(),
    isCross: (_) => false,
  );
}
