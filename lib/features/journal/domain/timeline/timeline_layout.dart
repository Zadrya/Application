// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// How far from the ingestions "now" can be and still be shown: the window
/// stretches to reach it (docs/adr/0031-timeline-painter.md, Window).
const nowReach = Duration(hours: 12);

/// The shortest window, so that markers alone have room.
const minimumWindow = Duration(hours: 2);

/// The span of time the timeline shows.
@immutable
final class TimelineWindow {
  /// Creates the window; [end] is after [start].
  new(this.start, this.end) {
    if (!end.isAfter(start)) {
      throw ArgumentError.value(end, 'end', 'not after start');
    }
  }

  /// The left edge.
  final DateTime start;

  /// The right edge.
  final DateTime end;

  /// The length in minutes.
  double get minutes => minutesBetween(start, end);

  /// Where [at] falls, from 0 at [start] to 1 at [end] (outside for
  /// instants outside the window).
  double fractionOf(DateTime at) => minutesBetween(start, at) / minutes;

  /// The instant at [fraction] of the window, to the millisecond.
  DateTime instantAt(double fraction) => start.add(
    Duration(
      milliseconds: (fraction * minutes * Duration.millisecondsPerMinute)
          .round(),
    ),
  );

  /// Whether [at] is inside the window, edges included.
  bool contains(DateTime at) => !at.isBefore(start) && !at.isAfter(end);

  @override
  bool operator ==(Object other) =>
      other is TimelineWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// The window of [series] and the timed notes at [notes]: from the earliest
/// ingestion or note to the latest of every ingestion's start and end, every
/// curve's latest effects end ([IntensityCurve.effectsEndAt], never the
/// expected end) and drawn end, and every note. It stretches to [now] when
/// [now] is within [nowReach] of that span, and lasts at least
/// [minimumWindow]. Null when there is no ingestion and no note.
TimelineWindow? timelineWindow(
  List<TimelineSeries> series, {
  required DateTime now,
  Iterable<DateTime> notes = const [],
}) {
  final instants = <DateTime>[...notes];
  for (final s in series) {
    for (final ingestion in s.ingestions) {
      instants
        ..add(ingestion.startAt)
        ..addAll([?ingestion.endAt]);
    }
    for (final curve in s.curves) {
      instants
        ..add(curve.effectsEndAt)
        ..add(drawnEnd(curve));
    }
  }
  if (instants.isEmpty) return null;
  var start = instants.reduce(_earlier);
  var end = instants.reduce(_later);
  if (!now.isBefore(start.subtract(nowReach)) &&
      !now.isAfter(end.add(nowReach))) {
    start = _earlier(start, now);
    end = _later(end, now);
  }
  if (end.difference(start) < minimumWindow) end = start.add(minimumWindow);
  return TimelineWindow(start, end);
}

/// The height of the top of the timeline, in common doses: the highest
/// upper shading edge of every curve, at least one common dose so that a
/// light dose looks light.
double timelineTop(List<TimelineSeries> series) => [
  1.0,
  for (final s in series)
    for (final curve in s.curves) curve.highest.max,
].reduce(math.max);

/// Where the expected curve of [curve] is drawn to: its last point.
DateTime drawnEnd(IntensityCurve curve) =>
    _after(curve.origin, curve.highest.xs.isEmpty ? 0 : curve.highest.xs.last);

/// The spans where an ingestion of [curve] can still have effects although
/// its curve is not drawn: from the end of its drawn (longest) shape to its
/// [IngestionEffect.effectsEndAt], for each ingestion whose effects end
/// later (docs/adr/0017-curve-model.md, Amendment 2026-12-11), in the order
/// of the ingestions. `planned` tells a planned ingestion's span apart,
/// so that its end is never presented like a real one's.
List<({DateTime from, DateTime to, bool planned})> undrawnSpans(
  IntensityCurve curve,
) => [
  for (final effect in curve.effects)
    if (_effectDrawnEnd(effect).isBefore(effect.effectsEndAt))
      (
        from: _effectDrawnEnd(effect),
        to: effect.effectsEndAt,
        planned: effect.isPlanned,
      ),
];

DateTime _effectDrawnEnd(IngestionEffect effect) => _after(
  effect.ingestion.startAt,
  effect.longest.xs.isEmpty ? 0 : effect.longest.xs.last,
);

/// When [curve] first reaches its highest point, from the start to the end
/// of that first plateau (the same instant when the peak is a point). A
/// point is on the plateau when it is within [peakTolerance] of the peak,
/// relative to it, so that sums one binary rounding apart are not split.
({DateTime from, DateTime to, double height}) curvePeak(IntensityCurve curve) {
  final ys = curve.curve.ys;
  final xs = curve.curve.xs;
  final top = curve.peak;
  bool atTop(double y) => (y - top).abs() <= peakTolerance * top;
  var first = 0;
  while (first < ys.length - 1 && !atTop(ys[first])) {
    first++;
  }
  var last = first;
  while (last + 1 < ys.length && atTop(ys[last + 1])) {
    last++;
  }
  return (
    from: _after(curve.origin, xs.isEmpty ? 0 : xs[first]),
    to: _after(curve.origin, xs.isEmpty ? 0 : xs[last]),
    height: curve.peak,
  );
}

/// How close to the peak, relative to it, a point of the curve counts as
/// the peak: far above the rounding of a sum of a few curves, far below any
/// difference a dose makes.
const peakTolerance = 1e-12;

/// One curve read at one instant, as percentages of its peak.
@immutable
final class CurveValue {
  /// Creates the value.
  const new({
    required this.percentOfPeak,
    required this.lowestPercent,
    required this.highestPercent,
    required this.equivalentDose,
    required this.units,
    required this.undrawnUntil,
    required this.isEndKnown,
  });

  /// The expected curve, in percent of its peak.
  final double percentOfPeak;

  /// The lower shading edge, in percent of the expected peak.
  final double lowestPercent;

  /// The upper shading edge, in percent of the expected peak.
  final double highestPercent;

  /// The equivalent dose in [units], null when a dose is unknown or does not
  /// convert.
  final double? equivalentDose;

  /// The unit of [equivalentDose].
  final String units;

  /// The latest end of the effects that can still last at this instant
  /// although their ingestion's curve is no longer drawn: the instant is
  /// after that ingestion's drawn (longest) shape and not after its
  /// [IngestionEffect.effectsEndAt] (docs/adr/0017-curve-model.md,
  /// Amendment 2026-12-11). Null when no ingestion is in that span. The
  /// curve can read zero there, yet effects can still last. Without
  /// [isEndKnown] it is only a lower bound, and an instant after it has it
  /// too: nobody knows that the effects are over.
  final DateTime? undrawnUntil;

  /// Whether the effects end at their latest end, or only last at least
  /// until then ([IntensityCurve.isEndKnown]).
  final bool isEndKnown;

  /// Whether [undrawnUntil] is set.
  bool get beyondDrawnCurve => undrawnUntil != null;
}

/// A series read at one instant, for the drag gesture.
@immutable
final class SeriesReading {
  /// Creates the reading.
  const new({
    required this.series,
    required this.actual,
    required this.planned,
  });

  /// The series.
  final TimelineSeries series;

  /// The real ingestions' curve; null without one.
  final CurveValue? actual;

  /// The curve with the planned ingestions, from the first planned start on;
  /// null before it or without one.
  final CurveValue? planned;

  /// Why there is no reading, or null when there is a curve.
  MissingDurationReason? get missing => series.missingReason;
}

/// [series] read at [at].
SeriesReading readSeries(TimelineSeries series, DateTime at) {
  final plannedStart = series.firstPlannedStart;
  return SeriesReading(
    series: series,
    actual: _value(series.actual, at),
    planned: plannedStart == null || at.isBefore(plannedStart)
        ? null
        : _value(series.withPlanned, at),
  );
}

CurveValue? _value(SubstanceTimeline? timeline, DateTime at) {
  if (timeline is! IntensityCurve) return null;
  final reading = timeline.readingAt(at);
  final peak = timeline.peak;
  double percent(double height) => peak == 0 ? 0 : height / peak * 100;
  return CurveValue(
    percentOfPeak: reading.percentOfPeak,
    lowestPercent: percent(reading.lowest),
    highestPercent: percent(reading.highest),
    equivalentDose: reading.equivalentDose,
    units: timeline.units,
    undrawnUntil: _latestOrNull([
      for (final span in undrawnSpans(timeline))
        if (!at.isBefore(span.from) &&
            (!timeline.isEndKnown || !at.isAfter(span.to)))
          span.to,
    ]),
    isEndKnown: timeline.isEndKnown,
  );
}

/// Minutes from [from] to [to].
double minutesBetween(DateTime from, DateTime to) =>
    to.difference(from).inMicroseconds / Duration.microsecondsPerMinute;

DateTime _after(DateTime start, double minutes) => start.add(
  Duration(milliseconds: (minutes * Duration.millisecondsPerMinute).round()),
);

DateTime? _latestOrNull(List<DateTime> instants) =>
    instants.isEmpty ? null : instants.reduce(_later);

DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
