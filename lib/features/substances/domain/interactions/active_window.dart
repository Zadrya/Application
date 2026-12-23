// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// How long effects are assumed to last when nobody knows when they end: the
/// 24 h the spec falls back to (docs/SPEC.md, Confirmed defaults).
const unknownEffectsDuration = Duration(hours: 24);

/// The longest that effects and after effects can last, in minutes after the
/// last moment taken, or null when [durations] has nothing
/// (docs/adr/0019-interaction-engine.md).
///
/// It is the length of the effects ([EffectDuration]) plus the afterglow, at
/// the larger of its bounds. When the end of the effects is not known (some
/// phases without the others or a total, or only an afterglow), the known
/// phases are a lower bound: the effects count as lasting
/// [unknownEffectsDuration], or the known phases when they are longer. So a
/// route with some data is never over before one with none.
double? longestActiveMinutes(PhaseDurations? durations) {
  final effects = EffectDuration.of(durations);
  final afterglow = longestOf(durations?.afterglow);
  if (effects == null && afterglow == null) return null;
  final known = effects?.minutes ?? 0;
  final length = effects != null && effects.isEndKnown
      ? known
      : math.max(known, unknownEffectsDuration.inMinutes.toDouble());
  return length + (afterglow ?? 0);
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
