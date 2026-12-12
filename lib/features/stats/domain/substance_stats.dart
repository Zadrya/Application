// SPDX-License-Identifier: GPL-3.0-or-later

/// Frequency and total doses per substance over a period, with one bar per
/// day, week or month (docs/SPEC.md, "Stats"; docs/adr/0022-stats.md).
/// Descriptive only: no count or total is ever a limit or a target.
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// The civil date of an ingestion, as midnight UTC of that date. The caller
/// passes the calendar's rule (the date in the zone it was logged in,
/// docs/adr/0021-calendar-aggregation.md), so this domain needs no time
/// zone database.
typedef LocalDateOf = DateTime Function(Ingestion ingestion);

/// Which ingestions count. Planned ingestions never do.
@immutable
final class StatsFilter {
  /// Creates a filter for one consumer and, optionally, one substance.
  const new({this.consumerName, this.substanceRef});

  /// The consumer: null for the user, or one companion's name, compared by
  /// [sameConsumer] (docs/adr/0038-consumer-names.md).
  final String? consumerName;

  /// The one substance to keep, or null for every substance.
  final String? substanceRef;

  /// Whether [ingestion] counts.
  bool keeps(Ingestion ingestion) =>
      !ingestion.isPlanned &&
      sameConsumer(ingestion.consumerName, consumerName) &&
      (substanceRef == null || ingestion.substanceRef == substanceRef);
}

/// The doses of one unit added up.
@immutable
final class DoseTotal {
  /// Creates a total.
  const new({
    required this.units,
    required this.isMass,
    required this.amount,
    required this.knownCount,
    required this.unknownCount,
    required this.includesEstimate,
    this.customUnitId,
  });

  /// The unit of [amount]; for a mass, the smallest mass unit the
  /// substance's ingestions use in the period.
  final String units;

  /// The custom unit, or null.
  final String? customUnitId;

  /// Whether this total adds every mass unit, converted.
  final bool isMass;

  /// The sum of the known doses, or null when no dose is known.
  final double? amount;

  /// How many ingestions with a known dose are in [amount].
  final int knownCount;

  /// How many ingestions with an unknown dose are left out of [amount].
  final int unknownCount;

  /// Whether a dose in [amount] is an estimate.
  final bool includesEstimate;

  @override
  bool operator ==(Object other) =>
      other is DoseTotal &&
      other.units == units &&
      other.customUnitId == customUnitId &&
      other.isMass == isMass &&
      other.amount == amount &&
      other.knownCount == knownCount &&
      other.unknownCount == unknownCount &&
      other.includesEstimate == includesEstimate;

  @override
  int get hashCode => Object.hash(
    units,
    customUnitId,
    isMass,
    amount,
    knownCount,
    unknownCount,
    includesEstimate,
  );

  @override
  String toString() =>
      'DoseTotal($amount $units${isMass ? ' (mass)' : ''}, '
      'custom $customUnitId, known $knownCount, unknown $unknownCount, '
      'estimate $includesEstimate)';
}

/// One bar of a substance.
@immutable
final class StatsBucket {
  /// Creates a bar.
  const new({required this.ingestionCount, required this.totals});

  /// How many ingestions are in the bar.
  final int ingestionCount;

  /// Their totals, the mass total first, then by unit and custom unit.
  final List<DoseTotal> totals;
}

/// The stats of one substance over a period.
@immutable
final class SubstanceStats {
  /// Creates the stats.
  const new({
    required this.substanceRef,
    required this.ingestionCount,
    required this.dayCount,
    required this.experienceCount,
    required this.totals,
    required this.buckets,
  });

  /// The substance.
  final String substanceRef;

  /// The frequency: every ingestion, a redose in the same experience too.
  final int ingestionCount;

  /// On how many distinct local dates.
  final int dayCount;

  /// In how many distinct experiences.
  final int experienceCount;

  /// The totals of the period, as in [StatsBucket.totals].
  final List<DoseTotal> totals;

  /// One bar per [StatsPeriod.bucketStarts], empty bars included.
  final List<StatsBucket> buckets;
}

/// The stats of every substance with an ingestion in [period] that [filter]
/// keeps, by frequency (highest first), then by substance.
///
/// Each ingestion is placed by its start on the date [localDateOf] gives.
/// Throws an [ArgumentError] when [localDateOf] returns a date that is not
/// midnight UTC.
List<SubstanceStats> substanceStats(
  Iterable<Ingestion> ingestions, {
  required StatsPeriod period,
  required LocalDateOf localDateOf,
  StatsFilter filter = const StatsFilter(),
}) {
  final bySubstance = <String, List<_Placed>>{};
  for (final ingestion in ingestions) {
    if (!filter.keeps(ingestion)) continue;
    final date = localDateOf(ingestion);
    checkCivilDate(date, 'localDateOf');
    final index = period.bucketOf(date);
    if (index == null) continue;
    bySubstance.putIfAbsent(ingestion.substanceRef, () => []).add((
      ingestion: ingestion,
      date: date,
      index: index,
    ));
  }
  final stats = [
    for (final MapEntry(:key, :value) in bySubstance.entries)
      _statsOf(key, value, period.bucketStarts.length),
  ];
  return stats..sort((a, b) {
    final byCount = b.ingestionCount.compareTo(a.ingestionCount);
    return byCount != 0 ? byCount : a.substanceRef.compareTo(b.substanceRef);
  });
}

typedef _Placed = ({Ingestion ingestion, DateTime date, int index});

typedef _UnitKey = ({String units, String? customUnitId, bool isMass});

SubstanceStats _statsOf(String substance, List<_Placed> placed, int bars) {
  MassUnit? smallest;
  for (final (:ingestion, date: _, index: _) in placed) {
    final mass = _massUnitOf(ingestion);
    if (mass == null) continue;
    if (smallest == null || mass.micrograms < smallest.micrograms) {
      smallest = mass;
    }
  }
  final massUnits = switch (smallest) {
    MassUnit.microgram => 'µg',
    MassUnit.milligram => 'mg',
    MassUnit.gram => 'g',
    null => '',
  };
  final perBar = List.generate(bars, (_) => <Ingestion>[]);
  for (final (:ingestion, date: _, :index) in placed) {
    perBar[index].add(ingestion);
  }
  return SubstanceStats(
    substanceRef: substance,
    ingestionCount: placed.length,
    dayCount: {for (final entry in placed) entry.date}.length,
    experienceCount: {for (final entry in placed) entry.ingestion.experienceId}
        .length,
    totals: _totalsOf([for (final entry in placed) entry.ingestion], massUnits),
    buckets: List.unmodifiable([
      for (final bar in perBar)
        StatsBucket(
          ingestionCount: bar.length,
          totals: _totalsOf(bar, massUnits),
        ),
    ]),
  );
}

MassUnit? _massUnitOf(Ingestion ingestion) =>
    ingestion.customUnitId == null ? MassUnit.parse(ingestion.units) : null;

List<DoseTotal> _totalsOf(List<Ingestion> ingestions, String massUnits) {
  final sums = <_UnitKey, _Sum>{};
  for (final ingestion in ingestions) {
    final isMass = _massUnitOf(ingestion) != null;
    final key = (
      units: isMass ? massUnits : ingestion.units,
      customUnitId: ingestion.customUnitId,
      isMass: isMass,
    );
    final sum = sums.putIfAbsent(key, _Sum.new);
    final dose = ingestion.dose;
    if (dose == null) {
      sum.unknown++;
      continue;
    }
    sum
      ..known += 1
      ..estimate |= ingestion.isEstimate
      ..amount += isMass
          ? convertDose(dose, from: ingestion.units, to: massUnits)!
          : dose;
  }
  final keys = sums.keys.toList()..sort(_compareKeys);
  return List.unmodifiable([
    for (final key in keys)
      DoseTotal(
        units: key.units,
        customUnitId: key.customUnitId,
        isMass: key.isMass,
        amount: sums[key]!.known == 0 ? null : roundDose(sums[key]!.amount),
        knownCount: sums[key]!.known,
        unknownCount: sums[key]!.unknown,
        includesEstimate: sums[key]!.estimate,
      ),
  ]);
}

int _compareKeys(_UnitKey a, _UnitKey b) {
  if (a.isMass != b.isMass) return a.isMass ? -1 : 1;
  final byUnits = a.units.compareTo(b.units);
  if (byUnits != 0) return byUnits;
  return (a.customUnitId ?? '').compareTo(b.customUnitId ?? '');
}

final class _Sum {
  double amount = 0;
  int known = 0;
  int unknown = 0;
  bool estimate = false;
}
