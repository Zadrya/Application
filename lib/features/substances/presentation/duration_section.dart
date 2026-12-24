// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The durations of one route: the curve drawn by the curve model for one
/// ingestion of an unknown dose (a common dose, at height one), or why there
/// is none, and the phases the dataset gives
/// (docs/adr/0025-catalog-search-and-substance-screens.md, Durations drawn).
class DurationSection extends StatelessWidget {
  /// Creates the section for [roa] of the substance [substanceName].
  const new({required this.substanceName, required this.roa, super.key});

  /// The substance.
  final String substanceName;

  /// The route.
  final Roa roa;

  /// The instant the drawn ingestion is taken at; only differences count.
  static final DateTime _origin = DateTime.utc(2026);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final timeline = SubstanceTimeline.build(
      ingestions: [
        Ingestion(
          id: '019ad2a0-0000-7000-8000-000000000001',
          experienceId: '019ad2a0-0000-7000-8000-000000000002',
          substanceRef: substanceName,
          route: DatasetRoute(roa.route),
          units: roa.dose?.units ?? 'mg',
          startAt: _origin,
          zoneId: 'Etc/UTC',
        ),
      ],
      roa: roa,
    );
    final phases = _phases(context, roa.duration);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(l10n.durationHeading),
        ...switch (timeline) {
          IntensityCurve() => _curve(context, timeline),
          MissingDurationData(:final reason) => [
            NoteText(switch (reason) {
              MissingDurationReason.incompleteDurationData =>
                l10n.durationIncomplete,
              _ => l10n.durationNoData,
            }),
          ],
        },
        if (phases.isNotEmpty) ...[const SizedBox(height: 8), ...phases],
      ],
    );
  }

  List<Widget> _curve(BuildContext context, IntensityCurve curve) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final figures = FigureStyles.of(context);
    final shownMinutes = math.max(
      curve.effectsEndAt.difference(_origin).inSeconds / 60,
      curve.highest.xs.isEmpty ? 0.0 : curve.highest.xs.last,
    );
    final effectsEnd = curve.effectsEndAt.difference(_origin).inSeconds / 60;
    final length = _formatDuration(context, effectsEnd);
    return [
      Semantics(
        image: true,
        label: curve.isEndKnown
            ? l10n.durationCurveSemantics(length)
            : l10n.durationCurveSemanticsAtLeast(length),
        excludeSemantics: true,
        child: SizedBox(
          height: 140,
          child: CustomPaint(
            painter: _CurvePainter(
              curve: curve,
              shownMinutes: shownMinutes,
              line: colors.primary,
              band: colors.primary.withValues(alpha: 0.25),
              axis: colors.outline,
              dashed: curve.isApproximate,
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      ExcludeSemantics(
        child: Row(
          children: [
            Text(l10n.durationHours('0'), style: figures.time),
            const Spacer(),
            Text(_formatDuration(context, shownMinutes), style: figures.time),
          ],
        ),
      ),
      const SizedBox(height: 8),
      NoteText(
        curve.isApproximate ? l10n.durationApproximate : l10n.durationCurveNote,
      ),
      if (!curve.isEndKnown) NoteText(l10n.durationEndNotKnown(length)),
    ];
  }

  List<Widget> _phases(BuildContext context, PhaseDurations? durations) {
    if (durations == null) return const [];
    final l10n = AppLocalizations.of(context);
    final figures = FigureStyles.of(context);
    final rows = <Widget>[];
    for (final (name, range) in [
      ('onset', durations.onset),
      ('comeup', durations.comeup),
      ('peak', durations.peak),
      ('offset', durations.offset),
      ('total', durations.total),
      ('afterglow', durations.afterglow),
    ]) {
      if (range == null) continue;
      rows.add(
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(l10n.durationPhase(name))),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    _formatRange(context, range),
                    textAlign: TextAlign.end,
                    style: figures.time,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return rows;
  }
}

/// [range], in minutes, as minutes below two hours and as hours above.
String _formatRange(BuildContext context, DurationRange range) {
  final l10n = AppLocalizations.of(context);
  final low = range.min ?? range.max!;
  final high = range.max ?? range.min!;
  final hours = high >= 120;
  final number = NumberFormat.decimalPattern(
    Localizations.localeOf(context).toLanguageTag(),
  )..maximumFractionDigits = 1;
  String format(num minutes) => number.format(hours ? minutes / 60 : minutes);
  final value = low == high
      ? format(low)
      : l10n.numberRange(format(low), format(high));
  return hours ? l10n.durationHours(value) : l10n.durationMinutes(value);
}

/// [minutes] as minutes below two hours and as hours above.
String _formatDuration(BuildContext context, double minutes) =>
    _formatRange(context, DurationRange(min: minutes, max: minutes));

class _CurvePainter extends CustomPainter {
  new({
    required this.curve,
    required this.shownMinutes,
    required this.line,
    required this.band,
    required this.axis,
    required this.dashed,
  });

  final IntensityCurve curve;
  final double shownMinutes;
  final Color line;
  final Color band;
  final Color axis;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(curve.highest.max, 1);
    Offset at(double minutes, double height) => Offset(
      shownMinutes == 0 ? 0 : minutes / shownMinutes * size.width,
      size.height - height / top * (size.height - 4),
    );
    final xs = {...curve.lowest.xs, ...curve.highest.xs}.toList()..sort();
    if (xs.isNotEmpty) {
      final bandPath = Path()..moveTo(at(xs.first, 0).dx, size.height);
      for (final x in xs) {
        final p = at(x, curve.highest.valueAt(x));
        bandPath.lineTo(p.dx, p.dy);
      }
      for (final x in xs.reversed) {
        final p = at(x, curve.lowest.valueAt(x));
        bandPath.lineTo(p.dx, p.dy);
      }
      bandPath.close();
      canvas.drawPath(bandPath, Paint()..color = band);
    }
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      Paint()
        ..color = axis
        ..strokeWidth = 1,
    );
    if (!curve.isEndKnown && xs.isNotEmpty) {
      _openEnd(canvas, size, at(xs.last, 0).dx);
    }
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final points = [
      for (final (i, x) in curve.curve.xs.indexed) at(x, curve.curve.ys[i]),
    ];
    if (dashed) {
      _dashed(canvas, points, stroke);
    } else if (points.isNotEmpty) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, stroke);
    }
  }

  /// A dotted arrow above the axis from [from], where the drawn curve ends,
  /// to the right edge: effects last at least until there.
  void _openEnd(Canvas canvas, Size size, double from) {
    final y = size.height - 5;
    final paint = Paint()
      ..color = line
      ..strokeWidth = 2;
    for (var x = from; x < size.width - 7; x += 6) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, size.width - 7), y),
        paint,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(size.width - 7, y - 4)
        ..lineTo(size.width, y)
        ..lineTo(size.width - 7, y + 4)
        ..close(),
      paint,
    );
  }

  /// Draws the polyline through [points] in 6-pixel dashes.
  static void _dashed(Canvas canvas, List<Offset> points, Paint paint) {
    const dash = 6.0;
    var drawing = true;
    var left = dash;
    for (var i = 1; i < points.length; i++) {
      var from = points[i - 1];
      final to = points[i];
      var length = (to - from).distance;
      while (length > 0) {
        final step = math.min(left, length);
        final next = Offset.lerp(from, to, step / length)!;
        if (drawing) canvas.drawLine(from, next, paint);
        length -= step;
        left -= step;
        from = next;
        if (left <= 0) {
          drawing = !drawing;
          left = dash;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.curve != curve ||
      old.line != line ||
      old.band != band ||
      old.axis != axis ||
      old.dashed != dashed ||
      old.shownMinutes != shownMinutes;
}
