// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/calendar_screen_rules.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/logging_rules.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';
import 'package:zadrya/features/substances/domain/curve/piecewise_linear.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// What the surfaces outside the app show at [now]
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
///
/// Of [ingestions] only the user's own count, neither planned nor in the
/// future. A dose is active until its longest effects end
/// ([calendarActiveUntil], from [roasOf], the dataset's routes of a
/// substance). When its route has neither all four phases nor a total, that
/// end is not known, and the dose is active for the later of the phases it
/// has and [window], the grouping window. An experience is active until its
/// last dose to end is. Of several active experiences the one with the
/// latest dose is shown.
///
/// [customNames] names the custom substances by identifier. Without
/// [namesVisible], or when the last dose's substance has no name to show,
/// the content is [ActiveWithoutNames].
SurfaceContent surfaceContentAt(
  DateTime now, {
  required Iterable<Ingestion> ingestions,
  required List<Roa>? Function(String substanceRef) roasOf,
  required Map<String, String> customNames,
  required Duration window,
  required bool namesVisible,
}) {
  final experiences = <String, _Doses>{};
  for (final ingestion in ingestions) {
    if (ingestion.isPlanned ||
        !sameConsumer(ingestion.consumerName, null) ||
        isUnplannedFuture(ingestion, now)) {
      continue;
    }
    final roas = roasOf(ingestion.substanceRef);
    final isKnown = _isEndKnown(_roaOf(roas, ingestion.route)?.duration);
    final effectsEnd = calendarActiveUntil(ingestion, roas);
    final windowEnd = _lastTaken(ingestion).add(window);
    experiences
        .putIfAbsent(ingestion.experienceId, () => _Doses(ingestion))
        .add(
          ingestion,
          until: isKnown || effectsEnd.isAfter(windowEnd)
              ? effectsEnd
              : windowEnd,
          isKnown: isKnown,
        );
  }
  _Doses? shown;
  for (final doses in experiences.values) {
    final until = namesVisible ? doses.until : doses.coarseUntil;
    if (!now.isBefore(until)) continue;
    if (shown == null || _compareTaken(doses.last, shown.last) > 0) {
      shown = doses;
    }
  }
  if (shown == null) return const NothingActive();
  final name = namesVisible ? _nameOf(shown.last, customNames) : null;
  if (name == null) {
    return ActiveWithoutNames(
      lastTakenAt: _lastTaken(shown.last),
      showUntil: shown.coarseUntil,
    );
  }
  return ActiveWithNames(
    lastTakenAt: _lastTaken(shown.last),
    showUntil: shown.until,
    substance: name,
    isEndKnown: shown.isEndKnown,
    curve: _curveOf(shown, roasOf),
  );
}

/// How long before now a dose can have been taken and still be active: the
/// longest that any route of [roas] lasts, or [window] when that is longer.
/// An older dose matters only as part of an experience with a later one.
Duration surfaceReach(Iterable<Roa> roas, Duration window) => roas
    .map((roa) => longestEffectMinutes(roa.duration) ?? 0)
    .map((minutes) => Duration(milliseconds: (minutes * 60000).ceil()))
    .fold(window, (a, b) => a > b ? a : b);

/// Whether [durations] give an end of the effects: all four phases, or the
/// total. The sum of only some phases is a lower bound, not an end.
bool _isEndKnown(PhaseDurations? durations) {
  if (durations == null) return false;
  bool has(DurationRange? range) => (range?.min ?? range?.max) != null;
  return has(durations.total) ||
      [
        durations.onset,
        durations.comeup,
        durations.peak,
        durations.offset,
      ].every(has);
}

/// The user's doses of one experience that happened.
final class _Doses {
  new(this.last) : until = _lastTaken(last);

  final List<Ingestion> all = [];

  /// The latest dose.
  Ingestion last;

  /// When the last of them to end is no longer active.
  DateTime until;

  /// Whether every end comes from the dataset.
  bool isEndKnown = true;

  void add(
    Ingestion ingestion, {
    required DateTime until,
    required bool isKnown,
  }) {
    all.add(ingestion);
    if (_compareTaken(ingestion, last) > 0) last = ingestion;
    if (until.isAfter(this.until)) this.until = until;
    isEndKnown = isEndKnown && isKnown;
  }

  /// [until] in whole hours after the last dose, rounded up: an exact
  /// length would tell many substances.
  DateTime get coarseUntil {
    final from = _lastTaken(last);
    final hours =
        until.difference(from).inMilliseconds / Duration.millisecondsPerHour;
    return from.add(Duration(hours: hours.ceil()));
  }
}

/// The highest of the experience's curves, each in percent of its own peak,
/// or null when a dose has none. It takes the longest shape of every dose,
/// all of one height, so it errs late and says nothing of a dose's size.
///
/// Where a dose's shape is over but its effects may last ([undrawnSpans]),
/// a point without any height is null, and one with the height of another
/// dose is partial (docs/adr/0031-timeline-painter.md, Reading): neither may
/// read as the whole.
SurfaceCurve? _curveOf(
  _Doses doses,
  List<Roa>? Function(String substanceRef) roasOf,
) {
  final series = buildTimelineSeries(
    doses.all,
    (substance, route) => _roaOf(roasOf(substance), route),
  );
  final startAt = series.first.firstStart;
  double minutes(DateTime at) =>
      at.difference(startAt).inMilliseconds / Duration.millisecondsPerMinute;
  final curves = <PiecewiseLinear>[];
  final undrawn = <({double from, double to})>[];
  var isApproximate = false;
  for (final one in series) {
    final timeline = one.actual;
    if (timeline is! IntensityCurve) return null;
    isApproximate = isApproximate || timeline.isApproximate;
    final sum = PiecewiseLinear.sum([
      for (final effect in timeline.effects)
        effect.longest.shifted(minutes(effect.ingestion.startAt)),
    ]);
    if (sum.max <= 0) return null;
    curves.add(sum.scaled(100 / sum.max));
    for (final span in undrawnSpans(timeline)) {
      // Durations are minutes: anything shorter is the rounding of instants.
      if (span.to.difference(span.from) < const Duration(seconds: 1)) continue;
      undrawn.add((
        from: minutes(span.from) - _instantRounding,
        to: minutes(span.to) + _instantRounding,
      ));
    }
  }
  final step = minutes(doses.until) / (surfaceCurvePoints - 1);
  final points = <int?>[];
  final partial = <int>[];
  for (var i = 0; i < surfaceCurvePoints; i++) {
    final at = i * step;
    final height = curves
        .map((c) => _highest(c, after: at - step, to: at))
        .reduce(math.max);
    // Up, so that effects that have begun or not ended never read as zero.
    final percent = height < _nothing ? 0 : math.min(height.ceil(), 100);
    final isUndrawn = undrawn.any((span) => at >= span.from && at <= span.to);
    if (isUndrawn && percent > 0) partial.add(i);
    points.add(isUndrawn && percent == 0 ? null : percent);
  }
  // Phases of zero minutes can leave the peak after the end: no curve.
  if (!points.contains(100)) return null;
  return SurfaceCurve(
    startAt: startAt,
    isApproximate: isApproximate,
    points: points,
    partial: partial,
  );
}

/// Heights below it, in percent, are the rounding of a sum, not a height.
const _nothing = 1e-9;

/// One millisecond in minutes: how far apart two ends of the same effects
/// can be, each rounded to an instant.
const double _instantRounding = 1 / Duration.millisecondsPerMinute;

/// The value of [curve] at [to], or a higher corner [after] the point
/// before: a peak between two points is drawn late, never lost.
double _highest(
  PiecewiseLinear curve, {
  required double after,
  required double to,
}) {
  var highest = curve.valueAt(to);
  for (final (i, x) in curve.xs.indexed) {
    if (x > after && x < to) highest = math.max(highest, curve.ys[i]);
  }
  return highest;
}

/// The name a surface shows for the substance of [ingestion], cut to
/// [maxSurfaceNameLength]; null for a custom substance that has none, never
/// its identifier.
String? _nameOf(Ingestion ingestion, Map<String, String> customNames) {
  final ref = ingestion.substanceRef;
  final stored = customNames[ref] ?? (isUuidV7(ref) ? null : ref);
  if (stored == null) return null;
  // Half a surrogate pair is not text: a strict reader refuses the file.
  final name = utf8.decode(utf8.encode(stored.trim()));
  if (name.isEmpty) return null;
  if (name.runes.length <= maxSurfaceNameLength) return name;
  final cut = name.runes.take(maxSurfaceNameLength - 1);
  return '${String.fromCharCodes(cut)}\u2026';
}

Roa? _roaOf(List<Roa>? roas, IngestionRoute route) => route is DatasetRoute
    ? roas?.where((roa) => roa.route == route.route).firstOrNull
    : null;

DateTime _lastTaken(Ingestion ingestion) =>
    ingestion.endAt ?? ingestion.startAt;

/// By the last moment taken, then the start, then the identifier, so the
/// result never depends on the order of the rows.
int _compareTaken(Ingestion a, Ingestion b) {
  final byLast = _lastTaken(a).compareTo(_lastTaken(b));
  if (byLast != 0) return byLast;
  final byStart = a.startAt.compareTo(b.startAt);
  return byStart != 0 ? byStart : a.id.compareTo(b.id);
}
