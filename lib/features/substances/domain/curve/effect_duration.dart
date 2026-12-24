// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';

/// How long effects are assumed to last when nobody knows when they end: the
/// 24 h the spec falls back to (docs/SPEC.md, Confirmed defaults).
const unknownEffectsDuration = Duration(hours: 24);

/// How long the effects of a route last at the longest, and whether the
/// dataset says when they end (docs/adr/0017-curve-model.md, Amendment
/// 2026-12-23 and Amendment 2026-12-24).
@immutable
final class EffectDuration {
  /// Creates the result.
  const new({required this.minutes, required this.isEndKnown});

  /// The longest [durations] says the effects last, or null when it has
  /// neither a phase nor a total (an afterglow alone says nothing about the
  /// effects).
  static EffectDuration? of(PhaseDurations? durations) {
    if (durations == null) return null;
    final phases = [
      longestOf(durations.onset),
      longestOf(durations.comeup),
      longestOf(durations.peak),
      longestOf(durations.offset),
    ];
    final known = phases.nonNulls;
    final total = longestOf(durations.total);
    if (known.isEmpty && total == null) return null;
    final sum = known.fold<double>(0, (a, b) => a + b);
    return EffectDuration(
      minutes: math.max(sum, total ?? 0),
      isEndKnown:
          known.length == phases.length || (total != null && total >= sum),
    );
  }

  /// The larger of the sum of the known phases (onset, come-up, peak,
  /// offset) and the total, each at the larger of its bounds, in minutes
  /// after the last moment taken, without the afterglow. It equals the curve
  /// model's `effectsEndAt` whenever a curve exists.
  final double minutes;

  /// Whether the effects end after [minutes]: all four phases are known, or
  /// a total that the known ones do not outlast. A total shorter than phases
  /// it should contain cannot be right. Otherwise [minutes] is only a lower
  /// bound, since nobody knows how long the missing phases last: never read
  /// it as the end.
  final bool isEndKnown;

  /// How long to count the effects as lasting where ending early would be
  /// the harm: [minutes] when the end is known, otherwise
  /// [unknownEffectsDuration], or [minutes] when that is longer.
  double get assumedMinutes => isEndKnown
      ? minutes
      : math.max(minutes, unknownEffectsDuration.inMinutes.toDouble());
}

/// The larger known bound of [range], or null when it has none.
double? longestOf(DurationRange? range) {
  final bounds = [range?.min, range?.max].nonNulls;
  return bounds.isEmpty
      ? null
      : bounds.map((b) => b.toDouble()).reduce(math.max);
}
