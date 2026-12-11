// SPDX-License-Identifier: GPL-3.0-or-later

/// The calendar screen's rules on top of the aggregation: how long an
/// ingestion is active, and which dots a day draws
/// (docs/adr/0021-calendar-aggregation.md, docs/adr/0032-calendar-screen.md).
library;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The most dots a day cell draws before "+N" (docs/SPEC.md, Calendar).
const maxCalendarDots = 3;

/// The end of activity of [ingestion] for `calendarMonth`: the curve model's
/// `effectsEndAt` when its route has a curve, from [roas], the dataset's
/// routes of its substance (null when the substance is not in the dataset,
/// or the dataset could not be read); otherwise the end of a time range, or
/// the start of a single instant.
DateTime calendarActiveUntil(Ingestion ingestion, List<Roa>? roas) {
  final fallback = ingestion.endAt ?? ingestion.startAt;
  final route = ingestion.route;
  if (roas == null || route is! DatasetRoute) return fallback;
  final roa = roas.where((r) => r.route == route.route).firstOrNull;
  if (roa == null) return fallback;
  final timeline = SubstanceTimeline.build(ingestions: [ingestion], roa: roa);
  return timeline is IntensityCurve && timeline.effectsEndAt.isAfter(fallback)
      ? timeline.effectsEndAt
      : fallback;
}

/// The dots a day cell draws from [substances], in order: at most
/// [maxCalendarDots] shown, and how many more the "+N" counts.
({List<String> shown, int more}) calendarDots(List<String> substances) {
  final shown = List<String>.unmodifiable(substances.take(maxCalendarDots));
  return (shown: shown, more: substances.length - shown.length);
}
