// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';
import 'package:zadrya/features/substances/domain/curve/piecewise_linear.dart';

/// The shortest duration, in minutes, of the come-up and the offset: a
/// phase of zero minutes would make the curve jump straight up or down.
const minimumSlopeMinutes = 0.1;

/// The durations, in minutes, that shape the curve of one ingestion taken
/// at once: flat at zero during [onset], up to its height over [comeup],
/// flat over [peak], down to zero over [offset]
/// (docs/adr/0017-curve-model.md).
@immutable
final class EffectShape {
  /// Creates the shape; the come-up and offset last at least
  /// [minimumSlopeMinutes].
  const new({
    required this.onset,
    required double comeup,
    required this.peak,
    required double offset,
  }) : comeup = comeup < minimumSlopeMinutes ? minimumSlopeMinutes : comeup,
       offset = offset < minimumSlopeMinutes ? minimumSlopeMinutes : offset;

  /// Minutes before any effect.
  final double onset;

  /// Minutes from the end of the onset to the peak.
  final double comeup;

  /// Minutes at the peak.
  final double peak;

  /// Minutes from the end of the peak to no effect.
  final double offset;

  /// Minutes from the ingestion to the start of the offset.
  double get offsetStart => onset + comeup + peak;

  /// Minutes from the ingestion to the end of the effects.
  double get length => offsetStart + offset;

  /// The curve of a dose taken at minute zero whose peak is one.
  PiecewiseLinear get unitCurve => PiecewiseLinear(
    [0, onset, onset + comeup, offsetStart, length],
    const [0, 0, 1, 1, 0],
  );
}

/// The three shapes a route's durations give, or null when they do not
/// shape a curve.
@immutable
final class ShapeSet {
  /// Creates the set.
  const new({
    required this.expected,
    required this.shortest,
    required this.longest,
    required this.isApproximate,
    required this.isEndKnown,
    required this.knownPhases,
    this.total,
    this.afterglow,
  });

  /// The shape for a dose whose weight is [doseWeight], from 0 (threshold)
  /// to 1 (heavy): onset and come-up at the middle of their ranges, peak
  /// and offset at [doseWeight] between their minimum and maximum. Built
  /// from the onset, come-up, peak and offset when all four are known, or
  /// else, approximately, from the total and the onset (zero when unknown).
  /// Null when neither is possible, or when the onset (at its middle or its
  /// maximum) lasts as long as the total (at its minimum or its maximum).
  /// [knownPhases] adds up the maxima of whichever of the four are known.
  static ShapeSet? of(PhaseDurations durations, double doseWeight) {
    final onset = _Range.of(durations.onset);
    final comeup = _Range.of(durations.comeup);
    final peak = _Range.of(durations.peak);
    final offset = _Range.of(durations.offset);
    final total = _Range.of(durations.total);
    final afterglow = _Range.of(durations.afterglow)?.max;
    final knownPhases = [
      onset,
      comeup,
      peak,
      offset,
    ].nonNulls.fold<double>(0, (sum, range) => sum + range.max);
    if (onset != null && comeup != null && peak != null && offset != null) {
      EffectShape at(double fast, double slow) => EffectShape(
        onset: onset.at(fast),
        comeup: comeup.at(fast),
        peak: peak.at(slow),
        offset: offset.at(slow),
      );
      return ShapeSet(
        expected: at(0.5, doseWeight),
        shortest: at(0, 0),
        longest: at(1, 1),
        isApproximate: false,
        isEndKnown: true,
        knownPhases: knownPhases,
        total: total?.max,
        afterglow: afterglow,
      );
    }
    if (total == null) return null;
    // An onset that lasts as long as the total leaves no time for effects:
    // no curve rather than a spike.
    if (onset != null &&
        (onset.at(0.5) >= total.min || onset.max >= total.max)) {
      return null;
    }
    EffectShape at(double fast, double slow) {
      final start = onset?.at(fast) ?? 0;
      final rest = total.at(slow) - start;
      return EffectShape(
        onset: start,
        comeup: rest / 2,
        peak: 0,
        offset: rest / 2,
      );
    }

    return ShapeSet(
      expected: at(0.5, doseWeight),
      shortest: at(0, 0),
      longest: at(1, 1),
      isApproximate: true,
      isEndKnown: EffectDuration.of(durations)!.isEndKnown,
      knownPhases: knownPhases,
      total: total.max,
      afterglow: afterglow,
    );
  }

  /// The shape drawn as the curve.
  final EffectShape expected;

  /// Every phase at its minimum: one edge of the uncertainty shading.
  final EffectShape shortest;

  /// Every phase at its maximum: the other edge, and the latest end.
  final EffectShape longest;

  /// Whether the shape comes from the total rather than the four phases.
  final bool isApproximate;

  /// Whether the durations say when the effects end
  /// ([EffectDuration.isEndKnown]).
  final bool isEndKnown;

  /// The sum of the maxima of the known onset, come-up, peak and offset, in
  /// minutes (zero when none is known): the effects last at least this long
  /// even when an approximate shape, drawn from the total, ends earlier.
  final double knownPhases;

  /// The longest total in minutes, if known.
  final double? total;

  /// The longest afterglow in minutes, if known.
  final double? afterglow;
}

/// A duration range with both bounds; a missing bound takes the other's
/// value, and reversed bounds are read in order, so that a range the
/// dataset validation should have refused never ends the effects early.
final class _Range {
  const new(this.min, this.max);

  static _Range? of(DurationRange? range) {
    final a = range?.min ?? range?.max;
    final b = range?.max ?? range?.min;
    if (a == null || b == null) return null;
    return _Range(math.min(a, b).toDouble(), math.max(a, b).toDouble());
  }

  final double min;
  final double max;

  double at(double weight) => min + (max - min) * weight;
}
