// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';
import 'package:zadrya/features/journal/presentation/timeline/timeline_scene.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// Paints the static part of the timeline from a prebuilt [TimelineScene]:
/// it only draws cached paths and labels, and repaints only for another
/// scene (docs/adr/0031-timeline-painter.md, Performance).
class TimelinePainter extends CustomPainter {
  /// Creates the painter.
  new(this.scene);

  /// What to paint.
  final TimelineScene scene;

  /// How many times any timeline painted, for the performance test.
  @visibleForTesting
  static int debugPaintCount = 0;

  @override
  void paint(Canvas canvas, Size size) {
    assert(() {
      debugPaintCount++;
      return true;
    }(), 'counts paints in debug builds only');
    final style = scene.style;
    final plot = scene.plot;
    final grid = Paint()
      ..color = style.grid
      ..strokeWidth = 1;
    for (final x in scene.tickXs) {
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), grid);
    }
    for (final label in scene.tickLabels) {
      label.painter.paint(canvas, label.offset);
    }

    canvas
      ..save()
      ..clipRect(plot.inflate(2));
    // From the last series to the first, so that the user's own, which come
    // first, are on top of a companion's.
    for (final paths in scene.paths.reversed) {
      if (paths.band case final band?) {
        canvas.drawPath(
          band,
          Paint()..color = paths.color.withValues(alpha: substanceBandOpacity),
        );
      }
    }
    for (final paths in scene.paths.reversed) {
      final stroke = Paint()
        ..color = paths.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round;
      for (final path in [paths.dashed, paths.dotted, paths.solid].nonNulls) {
        canvas.drawPath(path, stroke);
      }
    }
    canvas
      ..restore()
      ..drawLine(
        Offset(plot.left, plot.bottom),
        Offset(plot.right, plot.bottom),
        Paint()
          ..color = style.baseline
          ..strokeWidth = 1.5,
      );

    for (final (x, color) in scene.notes) {
      final noteStroke = Paint()
        ..color = color
        ..strokeWidth = 1.5;
      _dottedVertical(canvas, x, plot.top, plot.bottom, noteStroke);
      canvas.drawPath(
        Path()
          ..moveTo(x, plot.top)
          ..lineTo(x + 8, plot.top + 4)
          ..lineTo(x, plot.top + 8)
          ..close(),
        Paint()..color = color,
      );
    }

    for (final mark in scene.undrawn.reversed) {
      _undrawn(canvas, mark, plot);
    }
    for (final marker in scene.markers.reversed) {
      _marker(canvas, marker, plot);
    }

    if (scene.nowX case final x?) {
      canvas.drawLine(
        Offset(x, plot.top - 4),
        Offset(x, plot.bottom),
        Paint()
          ..color = style.now
          ..strokeWidth = 1.5,
      );
      scene.nowLabel?.painter.paint(canvas, scene.nowLabel!.offset);
    }

    for (final badge in scene.badges.reversed) {
      canvas.drawCircle(
        badge.center,
        badge.radius,
        Paint()..color = badge.color,
      );
      badge.label.paint(
        canvas,
        badge.center - Offset(badge.label.width / 2, badge.label.height / 2),
      );
    }
  }

  /// A segment just above the baseline from where the shape ends to where
  /// effects can last until, closed by a bracket: dotted for a real
  /// ingestion, dashed like the planned curve for a planned one, whose
  /// bracket is open (a tick each way) rather than a single bar. When nobody
  /// knows the end, an arrowhead takes the place of the bracket: filled for a
  /// real ingestion, open for a planned one.
  static void _undrawn(Canvas canvas, UndrawnMark mark, Rect plot) {
    final paint = Paint()
      ..color = mark.color
      ..strokeWidth = 2;
    final y = plot.bottom - 4;
    final (on, off) = mark.planned ? (8.0, 5.0) : (3.0, 3.0);
    for (var x = mark.fromX; x < mark.toX; x += on + off) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + on, mark.toX), y),
        paint,
      );
    }
    if (!mark.isEndKnown) {
      final head = Path()
        ..moveTo(mark.toX - 7, y - 5)
        ..lineTo(mark.toX, y)
        ..lineTo(mark.toX - 7, y + 4);
      canvas.drawPath(
        mark.planned ? head : (head..close()),
        Paint()
          ..color = mark.color
          ..strokeWidth = 2
          ..style = mark.planned ? PaintingStyle.stroke : PaintingStyle.fill,
      );
      return;
    }
    canvas.drawLine(Offset(mark.toX, y - 6), Offset(mark.toX, y + 3), paint);
    if (mark.planned) {
      canvas
        ..drawLine(Offset(mark.toX, y - 6), Offset(mark.toX - 4, y - 6), paint)
        ..drawLine(Offset(mark.toX, y + 3), Offset(mark.toX - 4, y + 3), paint);
    }
  }

  static void _marker(Canvas canvas, TimelineMarker marker, Rect plot) {
    final fill = Paint()..color = marker.color;
    final outline = Paint()
      ..color = marker.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final y = plot.bottom;
    if (marker.endX case final end?) {
      canvas.drawRect(
        Rect.fromLTRB(marker.x, y - 5, math.max(end, marker.x + 1), y - 1),
        marker.hollow ? outline : fill,
      );
    }
    if (marker.missing) {
      _dottedVertical(canvas, marker.x, plot.top, y - 8, outline);
      canvas.drawPath(
        Path()
          ..moveTo(marker.x, y - 14)
          ..lineTo(marker.x + 6, y - 7)
          ..lineTo(marker.x, y)
          ..lineTo(marker.x - 6, y - 7)
          ..close(),
        outline,
      );
      return;
    }
    canvas.drawPath(
      Path()
        ..moveTo(marker.x, y - 10)
        ..lineTo(marker.x + 6, y)
        ..lineTo(marker.x - 6, y)
        ..close(),
      marker.hollow ? outline : fill,
    );
  }

  static void _dottedVertical(
    Canvas canvas,
    double x,
    double top,
    double bottom,
    Paint paint,
  ) {
    for (var y = top; y < bottom; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, math.min(y + 3, bottom)), paint);
    }
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) =>
      !identical(oldDelegate.scene, scene);
}

/// Paints the drag cursor: a line at the instant of [cursor] and a dot on
/// each curve. It repaints with [cursor] alone, never the curves.
class TimelineCursorPainter extends CustomPainter {
  /// Creates the painter.
  new(this.scene, this.cursor) : super(repaint: cursor);

  /// The scene, for its geometry.
  final TimelineScene scene;

  /// The instant read, or null before any drag.
  final ValueNotifier<DateTime?> cursor;

  /// How many times any cursor painted, for the performance test.
  @visibleForTesting
  static int debugPaintCount = 0;

  @override
  void paint(Canvas canvas, Size size) {
    assert(() {
      debugPaintCount++;
      return true;
    }(), 'counts paints in debug builds only');
    final at = cursor.value;
    if (at == null) return;
    final plot = scene.plot;
    final x = scene.xOf(at);
    canvas.drawLine(
      Offset(x, plot.top),
      Offset(x, plot.bottom),
      Paint()
        ..color = scene.style.cursor
        ..strokeWidth = 2,
    );
    for (final (index, series) in scene.series.indexed) {
      final reading = readSeries(series, at);
      final color = scene.style.colorOf(index);
      for (final (curve, value) in [
        (series.actual, reading.actual),
        (series.withPlanned, reading.planned),
      ]) {
        if (curve is! IntensityCurve || value == null) continue;
        final y = scene.yOf(curve.readingAt(at).height);
        canvas
          ..drawCircle(Offset(x, y), 5, Paint()..color = scene.style.cursor)
          ..drawCircle(Offset(x, y), 3.5, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(TimelineCursorPainter oldDelegate) =>
      !identical(oldDelegate.scene, scene) || oldDelegate.cursor != cursor;
}
