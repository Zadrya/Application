// SPDX-License-Identifier: GPL-3.0-or-later

/// The summary of total doses per substance within an experience
/// (docs/adr/0018-experience-grouping.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// The total dose one consumer took of one substance in one unit.
@immutable
final class DoseTotal {
  /// Creates a total.
  const new({
    required this.consumerName,
    required this.substanceRef,
    required this.units,
    required this.customUnitId,
    required this.total,
    required this.knownDoses,
    required this.unknownDoses,
    required this.includesEstimate,
  });

  /// The companion, or null for the user.
  final String? consumerName;

  /// The substance.
  final String substanceRef;

  /// The unit of [total]. For a custom unit group ([customUnitId] set), the
  /// base unit the custom unit is measured in, while [total] counts custom
  /// units: two pills of a custom unit in mg have a total of 2, not 2 mg.
  final String units;

  /// The custom unit the doses were counted in, if any.
  final String? customUnitId;

  /// The sum of the known doses in [units], or in custom units for a custom
  /// unit group; null when none is known.
  final double? total;

  /// How many doses [total] adds up.
  final int knownDoses;

  /// How many ingestions had an unknown dose; they are not in [total].
  final int unknownDoses;

  /// Whether [total] includes at least one estimate.
  final bool includesEstimate;

  @override
  bool operator ==(Object other) =>
      other is DoseTotal &&
      other.consumerName == consumerName &&
      other.substanceRef == substanceRef &&
      other.units == units &&
      other.customUnitId == customUnitId &&
      other.total == total &&
      other.knownDoses == knownDoses &&
      other.unknownDoses == unknownDoses &&
      other.includesEstimate == includesEstimate;

  @override
  int get hashCode => Object.hash(
    consumerName,
    substanceRef,
    units,
    customUnitId,
    total,
    knownDoses,
    unknownDoses,
    includesEstimate,
  );

  @override
  String toString() =>
      'DoseTotal($consumerName, $substanceRef, $total $units, '
      'custom unit $customUnitId, known $knownDoses, unknown $unknownDoses, '
      'estimate $includesEstimate)';
}

/// The totals of the ingestions of one experience that happened (planned
/// ones are left out): one per consumer, substance and unit, with the user
/// first, then companions by name, each in the order of the first ingestion
/// of every group. Mass units add up after conversion, shown in the unit of
/// the group's first known dose; other units and custom units never mix.
/// Each companion's totals carry the spelling of [companions], the
/// journal's list (one spelling per person, counted over every row); a
/// person the list lacks gets the spelling most of the experience's rows
/// that happened use (docs/adr/0038-consumer-names.md).
List<DoseTotal> doseTotals(
  Iterable<Ingestion> ingestions, {
  Iterable<String> companions = const [],
}) {
  final happened =
      ingestions.where((ingestion) => !ingestion.isPlanned).toList()
        ..sort((a, b) {
          final byStart = a.startAt.compareTo(b.startAt);
          return byStart != 0 ? byStart : a.id.compareTo(b.id);
        });
  final groups = <(String?, String, _UnitKey), List<Ingestion>>{};
  for (final ingestion in happened) {
    final isMass =
        ingestion.customUnitId == null &&
        MassUnit.parse(ingestion.units) != null;
    final unit = (
      customUnitId: ingestion.customUnitId,
      exactUnits: isMass ? null : ingestion.units,
    );
    final key = (
      consumerKey(ingestion.consumerName),
      ingestion.substanceRef,
      unit,
    );
    (groups[key] ??= []).add(ingestion);
  }
  // One spelling per person, so all the totals of a person carry it.
  final spellings = canonicalSpellings([
    for (final ingestion in happened) ingestion.consumerName,
  ])..addAll(canonicalSpellings(companions));
  final consumers = groups.keys.map((key) => key.$1).toSet().toList()
    ..sort((a, b) => a == null ? -1 : (b == null ? 1 : a.compareTo(b)));
  return [
    for (final consumer in consumers)
      for (final MapEntry(:key, :value) in groups.entries)
        if (key.$1 == consumer)
          _total(value, consumer == null ? null : spellings[consumer]),
  ];
}

/// What the doses of one group are counted in: a custom unit, units
/// matched exactly, or (both null) any mass unit.
typedef _UnitKey = ({String? customUnitId, String? exactUnits});

DoseTotal _total(List<Ingestion> group, String? consumerName) {
  final known = group.where((ingestion) => ingestion.dose != null).toList();
  final first = known.isEmpty ? group.first : known.first;
  // Every unit of a group converts to the first one: the same unit, or two
  // mass units (docs/adr/0016-dose-classification-and-units.md).
  double inFirstUnit(Ingestion ingestion) =>
      convertDose(ingestion.dose!, from: ingestion.units, to: first.units)!;
  return DoseTotal(
    consumerName: consumerName,
    substanceRef: first.substanceRef,
    units: first.units,
    customUnitId: first.customUnitId,
    total: known.isEmpty
        ? null
        : roundDose(known.map(inFirstUnit).reduce((sum, dose) => sum + dose)),
    knownDoses: known.length,
    unknownDoses: group.length - known.length,
    includesEstimate: known.any((ingestion) => ingestion.isEstimate),
  );
}
