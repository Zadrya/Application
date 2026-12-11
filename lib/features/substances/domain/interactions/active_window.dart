// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The longest that effects and after effects can last, in minutes after the
/// last moment taken, read from whatever [durations] has, or null when it
/// has nothing (docs/adr/0019-interaction-engine.md).
///
/// It is the larger of the sum of the known phases (onset, come-up, peak,
/// offset) and the total, plus the afterglow, each at the larger of its
/// bounds. It works where the curve model draws no curve, such as a route
/// with only an onset, a peak and an afterglow, or an onset as long as the
/// total.
double? longestActiveMinutes(PhaseDurations? durations) {
  if (durations == null) return null;
  double? longest(DurationRange? range) {
    final bounds = [range?.min, range?.max].nonNulls;
    return bounds.isEmpty
        ? null
        : bounds.map((b) => b.toDouble()).reduce(math.max);
  }

  final phases = [
    durations.onset,
    durations.comeup,
    durations.peak,
    durations.offset,
  ].map(longest).nonNulls;
  final total = longest(durations.total);
  final afterglow = longest(durations.afterglow);
  if (phases.isEmpty && total == null && afterglow == null) return null;
  final sum = phases.fold<double>(0, (a, b) => a + b);
  final effects = total != null && total > sum ? total : sum;
  return effects + (afterglow ?? 0);
}

/// When the effects and after effects of [ingestion] end at the latest,
/// from [roas], the dataset's routes of its substance: [longestActiveMinutes]
/// after the last moment taken, or the curve model's `afterglowEndAt` when
/// its route has a curve and that is later. Null when its route has no
/// duration data (or is a custom route), so that only the 24 h rule applies.
DateTime? activeEndOf(Ingestion ingestion, List<Roa> roas) {
  final route = ingestion.route;
  final roa = route is DatasetRoute
      ? roas.where((r) => r.route == route.route).firstOrNull
      : null;
  final minutes = longestActiveMinutes(roa?.duration);
  if (minutes == null) return null;
  final fallback = (ingestion.endAt ?? ingestion.startAt).add(
    Duration(milliseconds: (minutes * 60000).ceil()),
  );
  final timeline = SubstanceTimeline.build(ingestions: [ingestion], roa: roa);
  return timeline is IntensityCurve && timeline.afterglowEndAt.isAfter(fallback)
      ? timeline.afterglowEndAt
      : fallback;
}
