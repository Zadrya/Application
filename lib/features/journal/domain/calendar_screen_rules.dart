// SPDX-License-Identifier: GPL-3.0-or-later

/// The calendar screen's rules on top of the aggregation: how long an
/// ingestion is active, and which dots a day draws
/// (docs/adr/0021-calendar-aggregation.md, docs/adr/0032-calendar-screen.md).
library;

import 'dart:math' as math;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// The most dots a day cell draws before "+N" (docs/SPEC.md, Calendar).
const maxCalendarDots = 3;

/// The end of activity of [ingestion] for `calendarMonth`, from [roas], the
/// dataset's routes of its substance (null when the substance is not in the
/// dataset, or the dataset could not be read): the last moment taken (the
/// end of a time range, or the start) plus [longestEffectMinutes] of its
/// route. That is the curve model's `effectsEndAt` when the route has a
/// curve, and still ends late when the known phases shape none. Without any
/// duration (a custom route, a route the substance does not list, or no
/// data), it is the last moment taken.
DateTime calendarActiveUntil(Ingestion ingestion, List<Roa>? roas) {
  final last = ingestion.endAt ?? ingestion.startAt;
  final route = ingestion.route;
  if (roas == null || route is! DatasetRoute) return last;
  final roa = roas.where((r) => r.route == route.route).firstOrNull;
  final minutes = longestEffectMinutes(roa?.duration);
  if (minutes == null) return last;
  return last.add(Duration(milliseconds: (minutes * 60000).ceil()));
}

/// The longest the effects last, in minutes after the last moment taken:
/// the larger of the sum of the known phases (onset, come-up, peak, offset)
/// and the total, each at the larger of its bounds; null when none of them
/// is known. The afterglow is left out (ADR 0021, Active interval).
///
/// It needs no curve, so the calendar reads it for thousands of ingestions
/// cheaply, and it equals the curve model's `effectsEndAt` minus the last
/// moment taken whenever a curve exists (ADR 0017).
double? longestEffectMinutes(PhaseDurations? durations) {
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
  ].map(longest).nonNulls.toList();
  final total = longest(durations.total);
  if (phases.isEmpty && total == null) return null;
  final sum = phases.fold<double>(0, (a, b) => a + b);
  return math.max(sum, total ?? 0);
}

/// The dots a day cell draws from [substances], in order: at most
/// [maxCalendarDots] shown, and how many more the "+N" counts.
({List<String> shown, int more}) calendarDots(List<String> substances) {
  final shown = List<String>.unmodifiable(substances.take(maxCalendarDots));
  return (shown: shown, more: substances.length - shown.length);
}
