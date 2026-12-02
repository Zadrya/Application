// SPDX-License-Identifier: GPL-3.0-or-later

/// The summary of total doses per substance within an experience
/// (docs/adr/0018-experience-grouping.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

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

  /// The unit of [total].
  final String units;

  /// The custom unit the doses were counted in, if any.
  final String? customUnitId;

  /// The sum of the known doses in [units], null when none is known.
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
List<DoseTotal> doseTotals(Iterable<Ingestion> ingestions) {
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
        _microgramsPer.containsKey(ingestion.units);
    final unit = (
      customUnitId: ingestion.customUnitId,
      exactUnits: isMass ? null : ingestion.units,
    );
    final key = (ingestion.consumerName, ingestion.substanceRef, unit);
    (groups[key] ??= []).add(ingestion);
  }
  final consumers = groups.keys.map((key) => key.$1).toSet().toList()
    ..sort((a, b) => a == null ? -1 : (b == null ? 1 : a.compareTo(b)));
  return [
    for (final consumer in consumers)
      for (final MapEntry(:key, :value) in groups.entries)
        if (key.$1 == consumer) _total(value),
  ];
}

/// What the doses of one group are counted in: a custom unit, units
/// matched exactly, or (both null) any mass unit.
typedef _UnitKey = ({String? customUnitId, String? exactUnits});

DoseTotal _total(List<Ingestion> group) {
  final known = group.where((ingestion) => ingestion.dose != null).toList();
  final first = known.isEmpty ? group.first : known.first;
  final isMass =
      first.customUnitId == null && _microgramsPer.containsKey(first.units);
  double inFirstUnit(Ingestion ingestion) => _roundDose(
    isMass
        ? ingestion.dose! *
              _microgramsPer[ingestion.units]! /
              _microgramsPer[first.units]!
        : ingestion.dose!,
  );
  return DoseTotal(
    consumerName: first.consumerName,
    substanceRef: first.substanceRef,
    units: first.units,
    customUnitId: first.customUnitId,
    total: known.isEmpty
        ? null
        : _roundDose(known.map(inFirstUnit).reduce((sum, dose) => sum + dose)),
    knownDoses: known.length,
    unknownDoses: group.length - known.length,
    includesEstimate: known.any((ingestion) => ingestion.isEstimate),
  );
}

/// The mass units of the dataset and their size in micrograms, µg written
/// with the micro sign (U+00B5) or the Greek mu (U+03BC). A private seam:
/// the dose classification slice adds the shared mass unit conversion in
/// lib/features/substances/domain/ (docs/adr/0016), which should replace
/// this table and [_roundDose] once both are merged
/// (docs/adr/0018-experience-grouping.md).
const _microgramsPer = {'\u00b5g': 1.0, '\u03bcg': 1.0, 'mg': 1e3, 'g': 1e6};

/// [amount] rounded to 15 significant digits, as `roundDose` of ADR 0016
/// does, so that 0.1 g + 50 mg is exactly 0.15 g.
double _roundDose(double amount) =>
    double.parse(amount.toStringAsPrecision(15));
