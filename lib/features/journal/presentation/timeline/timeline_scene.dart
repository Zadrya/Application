// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';
import 'package:zadrya/features/substances/domain/curve/piecewise_linear.dart';

/// The colors and text styles of the timeline: those of the substances, and
/// the rest from the color scheme (docs/adr/0031-timeline-painter.md, Drawing).
@immutable
class TimelineStyle {
  /// Creates the style.
  const new({
    required this.seriesColors,
    required this.onSeriesColors,
    required this.baseline,
    required this.grid,
    required this.now,
    required this.note,
    required this.cursor,
    required this.label,
    required this.badge,
  });

  /// The style of [context]'s theme, for series with the stored colors
  /// [seriesArgbs] (null for a substance that has none yet).
  factory of(BuildContext context, {List<int?> seriesArgbs = const []}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final colors = [
      for (final argb in seriesArgbs)
        if (argb == null)
          scheme.onSurfaceVariant
        else
          substanceStrokeOn(scheme, argb),
    ];
    return TimelineStyle(
      seriesColors: colors,
      onSeriesColors: [for (final color in colors) textOnSubstanceColor(color)],
      baseline: scheme.outline,
      grid: scheme.outlineVariant,
      now: scheme.onSurface,
      note: scheme.onSurfaceVariant,
      cursor: scheme.outline,
      label: FigureStyles.tabular(text.labelSmall)
          .copyWith(color: scheme.onSurfaceVariant),
      badge: FigureStyles.tabular(text.labelSmall)
          .copyWith(fontWeight: FontWeight.w700),
    );
  }

  /// The stroke of each series.
  final List<Color> seriesColors;

  /// The number on each series' badge, on [seriesColors].
  final List<Color> onSeriesColors;

  /// The baseline.
  final Color baseline;

  /// The tick lines.
  final Color grid;

  /// The now line and its label: the text color, never a series color.
  final Color now;

  /// The marker of a timed note without a color.
  final Color note;

  /// The drag cursor.
  final Color cursor;

  /// Tick and now labels.
  final TextStyle label;

  /// The number on a badge (its color comes from [onSeriesColors]).
  final TextStyle badge;

  /// The color of series [index].
  Color colorOf(int index) => seriesColors[index];

  /// The color on the badge of series [index].
  Color onColorOf(int index) => onSeriesColors[index];

  @override
  bool operator ==(Object other) =>
      other is TimelineStyle &&
      _listEquals(other.seriesColors, seriesColors) &&
      _listEquals(other.onSeriesColors, onSeriesColors) &&
      other.baseline == baseline &&
      other.grid == grid &&
      other.now == now &&
      other.note == note &&
      other.cursor == cursor &&
      other.label == label &&
      other.badge == badge;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(seriesColors),
    Object.hashAll(onSeriesColors),
    baseline,
    grid,
    now,
    note,
    cursor,
    label,
    badge,
  );

  static bool _listEquals(List<Color> a, List<Color> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);
}

/// A marker of one ingestion on the baseline.
@immutable
class TimelineMarker {
  /// Creates the marker.
  const new({
    required this.x,
    required this.endX,
    required this.color,
    required this.hollow,
    required this.missing,
  });

  /// Where the ingestion starts.
  final double x;

  /// Where a time range ends; null for a single instant.
  final double? endX;

  /// The series color.
  final Color color;

  /// A planned ingestion: drawn hollow.
  final bool hollow;

  /// A series without a curve: a diamond and a dotted line.
  final bool missing;
}

/// Where an ingestion's effects can last past its drawn curve: a dotted
/// segment on the baseline up to a bracket at its end, dashed instead for a
/// planned ingestion.
@immutable
class UndrawnMark {
  /// Creates the mark.
  const new({
    required this.fromX,
    required this.toX,
    required this.color,
    this.planned = false,
    this.isEndKnown = true,
  });

  /// Where the drawn shape ends.
  final double fromX;

  /// Where the effects can last until, at least.
  final double toX;

  /// The series color.
  final Color color;

  /// Whether the ingestion is planned, not taken.
  final bool planned;

  /// Whether the effects end at [toX], or nobody knows when they do.
  final bool isEndKnown;
}

/// One series' curve paths, in pixels.
@immutable
class SeriesPaths {
  /// Creates the paths.
  const new({
    required this.color,
    required this.band,
    required this.solid,
    required this.dotted,
    required this.dashed,
  });

  /// The series color.
  final Color color;

  /// The uncertainty shading, filled.
  final Path? band;

  /// The real curve, solid.
  final Path? solid;

  /// The real curve when it is approximate, already cut into dots.
  final Path? dotted;

  /// The curve with the planned ingestions, already cut into dashes.
  final Path? dashed;
}

/// A label painted at a position.
@immutable
class PlacedLabel {
  /// Creates the label.
  const new(this.painter, this.offset);

  /// The laid-out text.
  final TextPainter painter;

  /// Its top-left corner.
  final Offset offset;
}

/// A numbered badge of a series.
@immutable
class SeriesBadge {
  /// Creates the badge.
  const new({
    required this.center,
    required this.radius,
    required this.color,
    required this.label,
  });

  /// Its center.
  final Offset center;

  /// Its radius.
  final double radius;

  /// Its fill.
  final Color color;

  /// The number, centered.
  final TextPainter label;
}

/// Everything the timeline paints, in pixels, built once per input, size,
/// style and text scale; the painters only draw it
/// (docs/adr/0031-timeline-painter.md, Performance).
class TimelineScene {
  /// Builds the scene of [series] in [window] at [size].
  ///
  /// [ticks] are the x positions (as instants) and labels of the axis;
  /// [now] is drawn when inside the window; [notes] are the instants and
  /// colors of the timed notes shown.
  factory build({
    required Size size,
    required List<TimelineSeries> series,
    required TimelineWindow window,
    required double top,
    required List<(DateTime, String)> ticks,
    required DateTime? now,
    required String nowLabel,
    required List<(DateTime, Color)> notes,
    required TimelineStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) {
    TextPainter layout(String text, TextStyle style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();

    assert(() {
      debugBuildCount++;
      return true;
    }(), 'counts builds in debug builds only');
    final strips = stripHeights(style: style, textScaler: textScaler);
    final badgeRadius = badgeRadiusFor(style: style, textScaler: textScaler);
    final plot = plotRectFor(size: size, style: style, textScaler: textScaler);
    double x(DateTime at) => plot.left + window.fractionOf(at) * plot.width;
    double y(double height) => plot.bottom - height / top * plot.height;

    final paths = <SeriesPaths>[];
    final markers = <TimelineMarker>[];
    final undrawn = <UndrawnMark>[];
    final badges = <SeriesBadge>[];
    for (final (index, s) in series.indexed) {
      final color = style.colorOf(index);
      Path polyline(IntensityCurve curve, PiecewiseLinear f) {
        final offset = minutesBetween(window.start, curve.origin);
        final path = Path();
        for (final (i, minutes) in f.xs.indexed) {
          final px =
              plot.left + (offset + minutes) / window.minutes * plot.width;
          final py = y(f.ys[i]);
          i == 0 ? path.moveTo(px, py) : path.lineTo(px, py);
        }
        return path;
      }

      final actual = s.actual;
      final planned = s.withPlanned;
      Path? band;
      Path? solid;
      Path? dotted;
      if (actual is IntensityCurve) {
        band = _band(actual, window, plot, y);
        final line = polyline(actual, actual.curve);
        actual.isApproximate ? dotted = _dash(line, 2, 4) : solid = line;
      } else if (planned is IntensityCurve && actual == null) {
        band = _band(planned, window, plot, y);
      }
      paths.add(
        SeriesPaths(
          color: color,
          band: band,
          solid: solid,
          dotted: dotted,
          dashed: planned is IntensityCurve
              ? _dash(polyline(planned, planned.curve), 8, 5)
              : null,
        ),
      );
      if (planned ?? actual case final IntensityCurve curve) {
        for (final span in undrawnSpans(curve)) {
          undrawn.add(
            UndrawnMark(
              fromX: x(span.from),
              toX: x(span.to),
              color: color,
              planned: span.planned,
              isEndKnown: curve.isEndKnown,
            ),
          );
        }
      }
      for (final ingestion in s.ingestions) {
        markers.add(
          TimelineMarker(
            x: x(ingestion.startAt),
            endX: ingestion.endAt == null ? null : x(ingestion.endAt!),
            color: color,
            hollow: ingestion.isPlanned,
            missing: s.missingReason != null,
          ),
        );
      }
      final drawn = actual is IntensityCurve
          ? actual
          : planned is IntensityCurve
          ? planned
          : null;
      var center = drawn == null
          ? Offset(x(s.firstStart), plot.top + badgeRadius + 2)
          : Offset(x(curvePeak(drawn).from), y(drawn.peak) - badgeRadius - 4);
      // Keep badges apart and inside the plot.
      for (final other in badges) {
        if ((other.center - center).distance < badgeRadius * 2 + 2) {
          center = center.translate(badgeRadius * 2 + 2, 0);
        }
      }
      center = Offset(
        center.dx.clamp(badgeRadius, size.width - badgeRadius),
        center.dy.clamp(strips.top + badgeRadius, plot.bottom - badgeRadius),
      );
      badges.add(
        SeriesBadge(
          center: center,
          radius: badgeRadius,
          color: color,
          label: layout(
            '${index + 1}',
            style.badge.copyWith(color: style.onColorOf(index)),
          ),
        ),
      );
    }

    final tickLabels = <PlacedLabel>[];
    final tickXs = <double>[];
    for (final (at, text) in ticks) {
      final px = x(at);
      final painter = layout(text, style.label);
      tickXs.add(px);
      tickLabels.add(
        PlacedLabel(
          painter,
          Offset(
            (px - painter.width / 2).clamp(
              0,
              math.max(0, size.width - painter.width),
            ),
            plot.bottom + 4,
          ),
        ),
      );
    }

    PlacedLabel? nowText;
    double? nowX;
    if (now != null && window.contains(now)) {
      nowX = x(now);
      final painter = layout(nowLabel, style.label.copyWith(color: style.now));
      nowText = PlacedLabel(
        painter,
        Offset(
          (nowX - painter.width / 2).clamp(
            0,
            math.max(0, size.width - painter.width),
          ),
          0,
        ),
      );
    }

    return TimelineScene._(
      size: size,
      plot: plot,
      window: window,
      top: top,
      series: series,
      style: style,
      paths: paths,
      markers: markers,
      undrawn: undrawn,
      badges: badges,
      tickXs: tickXs,
      tickLabels: tickLabels,
      nowX: nowX,
      nowLabel: nowText,
      notes: [
        for (final (at, color) in notes)
          if (window.contains(at)) (x(at), color),
      ],
    );
  }

  new _({
    required this.size,
    required this.plot,
    required this.window,
    required this.top,
    required this.series,
    required this.style,
    required this.paths,
    required this.markers,
    required this.undrawn,
    required this.badges,
    required this.tickXs,
    required this.tickLabels,
    required this.nowX,
    required this.nowLabel,
    required this.notes,
  });

  /// How many scenes were built, for the performance test.
  @visibleForTesting
  static int debugBuildCount = 0;

  /// The plot area of a scene of [size]: inside the badge row and the now
  /// label above, the tick labels below, and an inset on each side for the
  /// markers and badges at the edges.
  static Rect plotRectFor({
    required Size size,
    required TimelineStyle style,
    required TextScaler textScaler,
  }) {
    final strips = stripHeights(style: style, textScaler: textScaler);
    final badgeRadius = badgeRadiusFor(style: style, textScaler: textScaler);
    final inset = math.max(12, badgeRadius + 4).toDouble();
    return Rect.fromLTRB(
      inset,
      strips.top + badgeRadius * 2 + 4,
      size.width - inset,
      size.height - strips.bottom,
    );
  }

  /// The heights above the plot (the now label) and below it (the tick
  /// labels) at [textScaler].
  static ({double top, double bottom}) stripHeights({
    required TimelineStyle style,
    required TextScaler textScaler,
  }) {
    final line =
        textScaler.scale(style.label.fontSize ?? 11) *
        (style.label.height ?? 1.4);
    return (top: line + 4, bottom: line + 8);
  }

  /// The radius of a series badge at [textScaler].
  static double badgeRadiusFor({
    required TimelineStyle style,
    required TextScaler textScaler,
  }) => textScaler.scale(style.badge.fontSize ?? 11) * 0.75 + 3;

  /// The size the scene was built for.
  final Size size;

  /// The plot area, inside the labels.
  final Rect plot;

  /// The time span shown.
  final TimelineWindow window;

  /// The height of [plot]'s top edge, in common doses.
  final double top;

  /// The series, for the cursor.
  final List<TimelineSeries> series;

  /// The colors and text styles.
  final TimelineStyle style;

  /// Each series' paths.
  final List<SeriesPaths> paths;

  /// The ingestion markers.
  final List<TimelineMarker> markers;

  /// Where effects can last past the drawn curves.
  final List<UndrawnMark> undrawn;

  /// The numbered badges.
  final List<SeriesBadge> badges;

  /// Where the ticks are.
  final List<double> tickXs;

  /// The tick labels.
  final List<PlacedLabel> tickLabels;

  /// Where now is, or null when outside the window.
  final double? nowX;

  /// The now label.
  final PlacedLabel? nowLabel;

  /// Where the timed notes are, and their colors.
  final List<(double, Color)> notes;

  /// The x of [at].
  double xOf(DateTime at) => plot.left + window.fractionOf(at) * plot.width;

  /// The y of [height] common doses.
  double yOf(double height) => plot.bottom - height / top * plot.height;

  /// The instant under [dx], kept inside the window.
  DateTime instantAt(double dx) =>
      window.instantAt(((dx - plot.left) / plot.width).clamp(0, 1));

  static Path _band(
    IntensityCurve curve,
    TimelineWindow window,
    Rect plot,
    double Function(double) y,
  ) {
    final offset = minutesBetween(window.start, curve.origin);
    double px(double minutes) =>
        plot.left + (offset + minutes) / window.minutes * plot.width;
    final xs = {...curve.lowest.xs, ...curve.highest.xs}.toList()..sort();
    final path = Path();
    if (xs.isEmpty) return path;
    path.moveTo(px(xs.first), plot.bottom);
    for (final m in xs) {
      path.lineTo(px(m), y(curve.highest.valueAt(m)));
    }
    for (final m in xs.reversed) {
      path.lineTo(px(m), y(curve.lowest.valueAt(m)));
    }
    return path..close();
  }

  /// [source] cut into dashes of [on] pixels with gaps of [off].
  static Path _dash(Path source, double on, double off) {
    final result = Path();
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        result.addPath(
          metric.extractPath(distance, math.min(distance + on, metric.length)),
          Offset.zero,
        );
        distance += on + off;
      }
    }
    return result;
  }
}
