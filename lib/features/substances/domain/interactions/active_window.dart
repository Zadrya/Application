// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The longest that effects and after effects can last, in minutes after the
/// last moment taken, or null when [durations] has nothing
/// (docs/adr/0019-interaction-engine.md).
///
/// It is the length of the effects ([EffectDuration.assumedMinutes]) plus the
/// afterglow, at the larger of its bounds. With only an afterglow, the
/// effects count as lasting [unknownEffectsDuration]. So a route with some
/// data is never over before one with none.
double? longestActiveMinutes(PhaseDurations? durations) {
  final effects = EffectDuration.of(durations);
  final afterglow = longestOf(durations?.afterglow);
  if (effects == null && afterglow == null) return null;
  return (effects?.assumedMinutes ?? unknownEffectsDuration.inMinutes) +
      (afterglow ?? 0);
}

/// The longest [longestActiveMinutes] of any route of [roas], or null when
/// none has duration data: how long a substance can stay active when nothing
/// is known about the route itself.
double? longestActiveMinutesOfAny(Iterable<Roa> roas) {
  double? longest;
  for (final roa in roas) {
    final minutes = longestActiveMinutes(roa.duration);
    if (minutes != null && minutes > (longest ?? -1)) longest = minutes;
  }
  return longest;
}

/// When [ingestion] leaves the interaction window at the latest:
/// [activeEndOf], or, when its route has no duration data, as long after the
/// last moment taken as the substance can last by any of its other routes
/// ([longestActiveMinutesOfAny]). A route the dataset does not list is no
/// reason to warn for less time. Null when no route has duration data, so
/// that only the 24 h rule applies.
DateTime? interactionEndOf(Ingestion ingestion, List<Roa> roas) {
  final end = activeEndOf(ingestion, roas);
  if (end != null) return end;
  final minutes = longestActiveMinutesOfAny(roas);
  return minutes == null ? null : _after(ingestion, minutes);
}

/// When the effects and after effects of [ingestion] end at the latest,
/// from [roas], the dataset's routes of its substance: [longestActiveMinutes]
/// after the last moment taken, or the curve model's `afterglowEndAt` when
/// its route has a curve and that is later. Null when its route has no
/// duration data (or is a custom route).
DateTime? activeEndOf(Ingestion ingestion, List<Roa> roas) {
  final route = ingestion.route;
  final roa = route is DatasetRoute
      ? roas.where((r) => r.route == route.route).firstOrNull
      : null;
  final minutes = longestActiveMinutes(roa?.duration);
  if (minutes == null) return null;
  final fallback = _after(ingestion, minutes);
  final timeline = SubstanceTimeline.build(ingestions: [ingestion], roa: roa);
  return timeline is IntensityCurve && timeline.afterglowEndAt.isAfter(fallback)
      ? timeline.afterglowEndAt
      : fallback;
}

/// [minutes] after the last moment [ingestion] was taken.
DateTime _after(Ingestion ingestion, double minutes) =>
    (ingestion.endAt ?? ingestion.startAt).add(
      Duration(milliseconds: (minutes * 60000).ceil()),
    );
