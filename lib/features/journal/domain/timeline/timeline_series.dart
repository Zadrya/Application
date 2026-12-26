// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/logging_inputs.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The curves of one person's doses of one substance by one route on the
/// timeline: the real ingestions, drawn solid, and with the planned ones,
/// drawn dashed (docs/adr/0031-timeline-painter.md, Series;
/// docs/adr/0017-curve-model.md, Planned ingestions).
@immutable
final class TimelineSeries {
  /// Creates the series; at least one of [actual] and [withPlanned] is
  /// given.
  new({
    required this.substanceRef,
    required this.route,
    required this.actual,
    required this.withPlanned,
    this.consumerName,
  }) {
    if (actual == null && withPlanned == null) {
      throw ArgumentError.value(actual, 'actual', 'no timeline');
    }
  }

  /// The companion who took the doses, null for the user: the spelling most
  /// of them carry (docs/adr/0038-consumer-names.md).
  final String? consumerName;

  /// The substance, as in [Ingestion.substanceRef].
  final String substanceRef;

  /// The route.
  final IngestionRoute route;

  /// The timeline of the real ingestions; null when every one is planned.
  final SubstanceTimeline? actual;

  /// The timeline of every ingestion, planned ones included; null when none
  /// is planned.
  final SubstanceTimeline? withPlanned;

  /// Every ingestion of the series, by start.
  List<Ingestion> get ingestions => (withPlanned ?? actual)!.ingestions;

  /// The earliest start of the series.
  DateTime get firstStart => ingestions.first.startAt;

  /// The first planned start, or null when none is planned.
  DateTime? get firstPlannedStart {
    for (final ingestion in ingestions) {
      if (ingestion.isPlanned) return ingestion.startAt;
    }
    return null;
  }

  /// Why there is no curve, or null when there is one.
  MissingDurationReason? get missingReason => switch (withPlanned ?? actual) {
    MissingDurationData(:final reason) => reason,
    _ => null,
  };

  /// The curves the series draws: the actual one first.
  Iterable<IntensityCurve> get curves =>
      [actual, withPlanned].whereType<IntensityCurve>();
}

/// [ingestion] with its dose as the timeline reads it
/// (docs/adr/0031-timeline-painter.md, Custom units).
///
/// A dose counted in a custom unit becomes the amount in the base unit
/// ([resolveCustomUnitDose]), with its estimate and deviation, and no
/// longer names the unit, when [unit] is that custom unit, belongs to the
/// ingestion's substance and has a dose per unit, and [baseUnit], the
/// substance's custom unit base unit ([customUnitBaseUnit]), is the unit
/// the ingestion was stored in. Otherwise the ingestion is returned as it
/// is: the curve reads a dose in a custom unit as unknown, never the count
/// as the dose. Any other ingestion is returned as it is.
Ingestion timelineDose(
  Ingestion ingestion, {
  required CustomUnit? unit,
  required String? baseUnit,
}) {
  final count = ingestion.dose;
  if (ingestion.customUnitId == null ||
      count == null ||
      unit == null ||
      unit.id != ingestion.customUnitId ||
      unit.substanceRef != ingestion.substanceRef ||
      baseUnit == null ||
      baseUnit != ingestion.units) {
    return ingestion;
  }
  final resolved = resolveCustomUnitDose(
    count: count,
    unit: unit,
    countIsEstimate: ingestion.isEstimate,
    countDeviation: ingestion.estimateDeviation,
  );
  final amount = resolved.amount;
  if (amount == null) return ingestion;
  return Ingestion(
    id: ingestion.id,
    experienceId: ingestion.experienceId,
    substanceRef: ingestion.substanceRef,
    route: ingestion.route,
    units: ingestion.units,
    startAt: ingestion.startAt,
    zoneId: ingestion.zoneId,
    dose: amount,
    isEstimate: resolved.isEstimate,
    estimateDeviation: resolved.deviation,
    endAt: ingestion.endAt,
    stomach: ingestion.stomach,
    consumerName: ingestion.consumerName,
    notes: ingestion.notes,
    isPlanned: ingestion.isPlanned,
  );
}

/// The series of [ingestions], one per person ([consumerKey]), substance and
/// route: the doses of two people never add up. The user's own come first,
/// then those of each companion by name; the series of a person in the order
/// of their earliest start, then by substance and route; the ingestions of
/// each by start, then by id. [roaOf] gives the dataset entry of a substance
/// and route, or null when the dataset has none.
///
/// A dose counted in a custom unit is read with [timelineDose], from the
/// unit of [customUnits] (by identifier) and the base unit [baseUnitOf]
/// gives for the substance; without them it stays unknown. The series hold
/// the ingestions as read.
///
/// Build once when the ingestions, the custom units or the dataset change,
/// never per frame.
List<TimelineSeries> buildTimelineSeries(
  Iterable<Ingestion> ingestions,
  Roa? Function(String substanceRef, IngestionRoute route) roaOf, {
  Map<String, CustomUnit> customUnits = const {},
  String? Function(String substanceRef)? baseUnitOf,
}) {
  final groups = <(String?, String, IngestionRoute), List<Ingestion>>{};
  for (final stored in ingestions) {
    final ingestion = stored.customUnitId == null
        ? stored
        : timelineDose(
            stored,
            unit: customUnits[stored.customUnitId],
            baseUnit: baseUnitOf?.call(stored.substanceRef),
          );
    groups
        .putIfAbsent((
          consumerKey(ingestion.consumerName),
          ingestion.substanceRef,
          ingestion.route,
        ), () => [])
        .add(ingestion);
  }
  // One spelling per person, whatever the substance.
  final spellings = canonicalSpellings([
    for (final group in groups.values)
      for (final ingestion in group) ingestion.consumerName,
  ]);
  final series = <TimelineSeries>[];
  for (final MapEntry(key: (consumer, substance, route), value: group)
      in groups.entries) {
    group.sort((a, b) {
      final byStart = a.startAt.compareTo(b.startAt);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });
    final roa = roaOf(substance, route);
    final real = [
      for (final i in group)
        if (!i.isPlanned) i,
    ];
    final hasPlanned = real.length != group.length;
    series.add(
      TimelineSeries(
        consumerName: consumer == null ? null : spellings[consumer],
        substanceRef: substance,
        route: route,
        actual: real.isEmpty
            ? null
            : SubstanceTimeline.build(ingestions: real, roa: roa),
        withPlanned: hasPlanned
            ? SubstanceTimeline.build(ingestions: group, roa: roa)
            : null,
      ),
    );
  }
  series.sort((a, b) {
    final byPerson = (consumerKey(a.consumerName) ?? '').compareTo(
      consumerKey(b.consumerName) ?? '',
    );
    if (byPerson != 0) return byPerson;
    final byStart = a.firstStart.compareTo(b.firstStart);
    if (byStart != 0) return byStart;
    final bySubstance = a.substanceRef.compareTo(b.substanceRef);
    return bySubstance != 0
        ? bySubstance
        : a.route.name.compareTo(b.route.name);
  });
  return series;
}
