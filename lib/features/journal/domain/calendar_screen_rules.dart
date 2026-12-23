// SPDX-License-Identifier: GPL-3.0-or-later

/// The calendar screen's rules on top of the aggregation: how long an
/// ingestion is active, and which dots a day draws
/// (docs/adr/0021-calendar-aggregation.md, docs/adr/0032-calendar-screen.md).
library;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';

/// The most dots a day cell draws before "+N" (docs/SPEC.md, Calendar).
const maxCalendarDots = 3;

/// The end of activity of [ingestion] for `calendarMonth`, from [roas], the
/// dataset's routes of its substance (null when the substance is not in the
/// dataset, or the dataset could not be read): the last moment taken (the
/// end of a time range, or the start) plus [longestEffectMinutes] of its
/// route. That is the curve model's `effectsEndAt` when the route has a
/// curve. When nobody knows when the effects end
/// ([EffectDuration.isEndKnown]), it is only as far as they are known to
/// reach: a record shows no guessed day, so never read it as the time the
/// dose is over (`activeEndOf` is for that). Without any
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

/// The longest the effects last, in minutes after the last moment taken
/// ([EffectDuration.minutes]); null when neither a phase nor the total is
/// known. The afterglow is left out (ADR 0021, Active interval).
///
/// It needs no curve, so the calendar reads it for thousands of ingestions
/// cheaply, and it equals the curve model's `effectsEndAt` minus the last
/// moment taken whenever a curve exists (ADR 0017).
double? longestEffectMinutes(PhaseDurations? durations) =>
    EffectDuration.of(durations)?.minutes;

/// The dots a day cell draws from [substances], in order: at most
/// [maxCalendarDots] shown, and how many more the "+N" counts.
({List<String> shown, int more}) calendarDots(List<String> substances) {
  final shown = List<String>.unmodifiable(substances.take(maxCalendarDots));
  return (shown: shown, more: substances.length - shown.length);
}
