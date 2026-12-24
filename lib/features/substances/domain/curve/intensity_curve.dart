// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/effect_shape.dart';
import 'package:zadrya/features/substances/domain/curve/piecewise_linear.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// The highest an ingestion is drawn, in common doses: a typo such as
/// 1000 mg for 100 mg must not flatten every other curve.
const maxRelativeHeight = 3.0;

/// Why a substance and route have no curve.
enum MissingDurationReason {
  /// The dataset has no entry for the route: a custom route or substance,
  /// or a route the substance's page does not list.
  noRouteData,

  /// The route has no durations.
  noDurationData,

  /// The durations shape no curve: neither the onset, come-up, peak and
  /// offset, nor the total, are all known, or the onset lasts as long as the
  /// total.
  incompleteDurationData,
}

/// The curve of the ingestions of one substance by one route, or why there
/// is none (docs/adr/0017-curve-model.md).
@immutable
sealed class SubstanceTimeline {
  const new(this.ingestions);

  /// Builds the timeline of [ingestions], which must share their substance
  /// and route, from [roa], the dataset entry of that route (null when there
  /// is none). Planned ingestions are included; build again from the real
  /// ones to show the curve without them. Throws an [ArgumentError] when
  /// [ingestions] is empty or mixes substances or routes, or when [roa] is
  /// for another route.
  ///
  /// Build once when the ingestions or the dataset change, never per frame:
  /// painting and the drag gesture only read the result.
  factory build({required List<Ingestion> ingestions, required Roa? roa}) {
    if (ingestions.isEmpty) {
      throw ArgumentError.value(ingestions, 'ingestions', 'empty');
    }
    final first = ingestions.first;
    if (ingestions.any(
      (i) => i.substanceRef != first.substanceRef || i.route != first.route,
    )) {
      throw ArgumentError.value(ingestions, 'ingestions', 'mixed');
    }
    if (roa != null && first.route != DatasetRoute(roa.route)) {
      throw ArgumentError.value(roa, 'roa', 'another route');
    }
    final durations = roa?.duration;
    if (durations == null) {
      return MissingDurationData(
        ingestions: ingestions,
        reason: roa == null
            ? MissingDurationReason.noRouteData
            : MissingDurationReason.noDurationData,
      );
    }
    final effects = <IngestionEffect>[];
    for (final ingestion in ingestions) {
      final shapes = ShapeSet.of(durations, _doseWeight(roa!.dose, ingestion));
      if (shapes == null) {
        return MissingDurationData(
          ingestions: ingestions,
          reason: MissingDurationReason.incompleteDurationData,
        );
      }
      effects.add(IngestionEffect._(ingestion, shapes, roa.dose));
    }
    return IntensityCurve._(ingestions, effects, roa!.dose);
  }

  /// The ingestions, each drawn at least as a marker.
  final List<Ingestion> ingestions;
}

/// No curve: only the ingestion markers are drawn, and the user is told
/// [reason] (docs/SPEC.md, Timeline).
final class MissingDurationData extends SubstanceTimeline {
  /// Creates the result.
  const new({required List<Ingestion> ingestions, required this.reason})
    : super(ingestions);

  /// Why there is no curve.
  final MissingDurationReason reason;
}

/// One ingestion's part of an [IntensityCurve].
@immutable
final class IngestionEffect {
  new _(this.ingestion, ShapeSet shapes, Dose? ranges)
    : isApproximate = shapes.isApproximate,
      isEndKnown = shapes.isEndKnown {
    final start = ingestion.startAt;
    final spreadMinutes = _minutes(ingestion.endAt ?? start, start);
    PiecewiseLinear unit(EffectShape shape) =>
        shape.unitCurve.spread(spreadMinutes);
    expected = unit(shapes.expected);
    shortest = unit(shapes.shortest);
    longest = unit(shapes.longest);
    final last = ingestion.endAt ?? start;
    final longestEnd = [
      shapes.longest.length,
      shapes.total ?? 0,
      shapes.knownPhases,
    ].reduce(math.max);
    effectsEndAt = _after(last, longestEnd);
    offsetStartAt = isApproximate
        ? null
        : _after(last, shapes.longest.offsetStart);
    redoseAt = isEndKnown ? offsetStartAt ?? effectsEndAt : null;
    afterglowEndAt = shapes.afterglow == null
        ? null
        : _after(last, longestEnd + shapes.afterglow!);
    final reference = _commonReference(ranges);
    final inDatasetUnits = ranges == null
        ? null
        : _convertedDose(ingestion, ranges.units);
    relativeDose = reference == null || inDatasetUnits == null
        ? null
        : inDatasetUnits / reference;
    height = math.min(relativeDose ?? 1, maxRelativeHeight);
  }

  /// The ingestion.
  final Ingestion ingestion;

  /// Whether the ingestion is a planned one, drawn dashed (UC-04).
  bool get isPlanned => ingestion.isPlanned;

  /// The dose in common doses, uncapped; null when it is unknown, the route
  /// has no common dose, or the units do not convert.
  late final double? relativeDose;

  /// The height of the curve at its peak, in common doses: [relativeDose]
  /// up to [maxRelativeHeight], or one when [relativeDose] is null.
  late final double height;

  /// Whether the shape comes from the total duration only.
  final bool isApproximate;

  /// Whether the effects end at [effectsEndAt]. When false (a phase is
  /// missing and the known ones outlast the total), that is only as far as
  /// they are known to last: never show or use it as the end
  /// (docs/adr/0017-curve-model.md, Amendment 2026-12-24).
  final bool isEndKnown;

  /// When the offset starts at the latest, with every phase at its maximum;
  /// null for an approximate shape.
  late final DateTime? offsetStartAt;

  /// When the redose alert fires: [offsetStartAt], or for an approximate
  /// shape, which has none, [effectsEndAt], later than any real offset start
  /// so never early. Flagged by [isApproximate]. Null when the end is not
  /// known ([isEndKnown]): any time could be early.
  late final DateTime? redoseAt;

  /// When the effects end at the latest: the end of the offset with every
  /// phase at its maximum, of the longest total, or of the known phases at
  /// their maximum (ShapeSet.knownPhases), whichever is latest. Only a lower
  /// bound without [isEndKnown].
  late final DateTime effectsEndAt;

  /// When the afterglow ends at the latest, if the dataset gives one.
  late final DateTime? afterglowEndAt;

  /// The expected curve for a height of one, in minutes from the start: a
  /// dose taken at once peaks at one, a time range lower.
  late final PiecewiseLinear expected;

  /// The curve with every phase at its minimum.
  late final PiecewiseLinear shortest;

  /// The curve with every phase at its maximum.
  late final PiecewiseLinear longest;
}

/// The sum of the curves of several ingestions of one substance by one
/// route, in common doses, with its uncertainty envelope.
final class IntensityCurve extends SubstanceTimeline {
  new _(super.ingestions, this.effects, Dose? ranges)
    : origin = ingestions.map((i) => i.startAt).reduce(_earlier),
      units = ranges?.units ?? ingestions.first.units {
    PiecewiseLinear total(PiecewiseLinear Function(IngestionEffect) of) =>
        PiecewiseLinear.sum([
          for (final e in effects)
            of(e)
                .scaled(e.height)
                .shifted(_minutes(e.ingestion.startAt, origin)),
        ]);
    curve = total((e) => e.expected);
    final edges = [curve, total((e) => e.shortest), total((e) => e.longest)];
    lowest = PiecewiseLinear.envelope(edges, upper: false);
    highest = PiecewiseLinear.envelope(edges, upper: true);
    final doses = [for (final e in effects) _convertedDose(e.ingestion, units)];
    _doseCurve = doses.contains(null)
        ? null
        : PiecewiseLinear.sum([
            for (final (i, e) in effects.indexed)
              e.expected
                  .scaled(doses[i]!)
                  .shifted(_minutes(e.ingestion.startAt, origin)),
          ]);
  }

  /// The earliest start, minute zero of every curve.
  final DateTime origin;

  /// Each ingestion's part.
  final List<IngestionEffect> effects;

  /// The unit of [CurveReading.equivalentDose]: the dataset's, or the
  /// ingestions' when the route has no doses.
  final String units;

  /// The expected curve, in minutes from [origin] and common doses.
  late final PiecewiseLinear curve;

  /// The lower edge of the uncertainty shading.
  late final PiecewiseLinear lowest;

  /// The upper edge of the uncertainty shading.
  late final PiecewiseLinear highest;

  /// The expected curve in [units] of dose, when every dose converts.
  late final PiecewiseLinear? _doseCurve;

  /// Whether any part is approximate, to be drawn as such.
  bool get isApproximate => effects.any((e) => e.isApproximate);

  /// Whether the effects end at [effectsEndAt], or only last at least until
  /// then ([IngestionEffect.isEndKnown]).
  bool get isEndKnown => effects.every((e) => e.isEndKnown);

  /// Whether any ingestion is planned.
  bool get hasPlanned => effects.any((e) => e.isPlanned);

  /// The height of the expected curve at its highest.
  double get peak => curve.max;

  /// When the last effects end, at the latest; only a lower bound without
  /// [isEndKnown].
  ///
  /// The interaction window and the redose alert must use a timeline built
  /// from the real ingestions only: a planned one has not happened.
  DateTime get effectsEndAt => _latest(effects.map((e) => e.effectsEndAt))!;

  /// When the last offset starts, at the latest; null when every shape is
  /// approximate. Build from the real ingestions only, as for
  /// [effectsEndAt].
  DateTime? get offsetStartAt =>
      _latest(effects.map((e) => e.offsetStartAt).nonNulls);

  /// When the redose alert fires for the last ingestion: the latest
  /// [IngestionEffect.redoseAt], approximate when [isApproximate]; null
  /// without [isEndKnown]. Build from the real ingestions only, as for
  /// [effectsEndAt].
  DateTime? get redoseAt =>
      isEndKnown ? _latest(effects.map((e) => e.redoseAt).nonNulls) : null;

  /// The end of the interaction window, the effects or after effects of
  /// docs/SPEC.md (Interactions): the latest afterglow end, or
  /// [effectsEndAt] when that is later or no afterglow is known. Without
  /// [isEndKnown] the window is longer (`activeEndOf`). Build from the real
  /// ingestions only, as for [effectsEndAt].
  DateTime get afterglowEndAt => _latest([
    effectsEndAt,
    ...effects.map((e) => e.afterglowEndAt).nonNulls,
  ])!;

  /// The curve at [at], for the drag gesture.
  CurveReading readingAt(DateTime at) {
    final minutes = _minutes(at, origin);
    final height = curve.valueAt(minutes);
    return CurveReading(
      height: height,
      lowest: lowest.valueAt(minutes),
      highest: highest.valueAt(minutes),
      percentOfPeak: peak == 0 ? 0 : height / peak * 100,
      equivalentDose: _doseCurve?.valueAt(minutes),
    );
  }
}

/// The value of an [IntensityCurve] at one instant.
@immutable
final class CurveReading {
  /// Creates the reading.
  const new({
    required this.height,
    required this.lowest,
    required this.highest,
    required this.percentOfPeak,
    required this.equivalentDose,
  });

  /// The expected curve, in common doses.
  final double height;

  /// The lower edge of the shading.
  final double lowest;

  /// The upper edge of the shading.
  final double highest;

  /// [height] as a percentage of the curve's peak.
  final double percentOfPeak;

  /// The dose, in [IntensityCurve.units], that taken at once would be at
  /// this point of its curve now: the sum of each dose times its curve's
  /// value as a fraction of the peak the same dose reaches taken at once.
  /// Null when a dose is unknown or does not convert.
  final double? equivalentDose;
}

/// The dose a curve's height is relative to: the middle of the common range
/// (from commonMin to strongMin), or commonMin when strongMin is unknown.
double? _commonReference(Dose? ranges) {
  final common = ranges?.commonMin;
  if (common == null || common <= 0) return null;
  final strong = ranges!.strongMin;
  return strong == null ? common.toDouble() : (common + strong) / 2;
}

/// How far toward their maximum the peak and offset last, from the dose
/// class: 0 for threshold and below, 1/4 light, 1/2 common, 3/4 strong, 1
/// heavy; the mean of both ends for a range, 1/2 when unclassified.
double _doseWeight(Dose? ranges, Ingestion ingestion) {
  final result = classifyDose(
    ranges: ranges,
    amount: _knownDose(ingestion),
    units: ingestion.units,
  );
  double weight(DoseClass c) => math.max(0, c.index - 1) / 4;
  return switch (result) {
    ClassifiedDose(:final lowest, :final highest) =>
      (weight(lowest) + weight(highest)) / 2,
    UnclassifiedDose() => 0.5,
  };
}

/// The ingestion's dose in [units], or null when unknown or not convertible.
double? _convertedDose(Ingestion ingestion, String units) {
  final dose = _knownDose(ingestion);
  return dose == null
      ? null
      : convertDose(dose, from: ingestion.units, to: units);
}

/// The ingestion's dose in its units, or null when unknown. A dose counted
/// in a custom unit is a count, not an amount, and the curve cannot read the
/// unit's dose, so it is unknown: never the count read as the dose
/// (docs/adr/0027-logging-an-ingestion.md).
double? _knownDose(Ingestion ingestion) =>
    ingestion.customUnitId == null ? ingestion.dose : null;

/// The latest of [instants], or null when there is none.
DateTime? _latest(Iterable<DateTime> instants) =>
    instants.isEmpty ? null : instants.reduce((a, b) => a.isAfter(b) ? a : b);

DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

double _minutes(DateTime to, DateTime from) =>
    to.difference(from).inMicroseconds / Duration.microsecondsPerMinute;

DateTime _after(DateTime start, double minutes) => start.add(
  Duration(milliseconds: (minutes * Duration.millisecondsPerMinute).round()),
);
