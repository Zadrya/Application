// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/stats/presentation/stats_widgets.dart';
import 'package:zadrya/features/substances/domain/tolerance/tolerance_model.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The estimated tolerance of a substance or a class, with every caveat the
/// model's ADR asks for (docs/adr/0020-tolerance-model.md, Consequences):
/// an estimate of recovery, the build-up wording, dose and repeated use
/// ignored, cross-tolerance labelled, "may be lower than shown", no dose
/// suggestion, and "no data" never shown as zero.
class ToleranceSection extends StatelessWidget {
  /// Creates the section for [estimate]; [isClass] when it is a
  /// cross-tolerance class's estimate.
  const new({
    required this.sources,
    required this.estimate,
    required this.isClass,
    super.key,
  });

  /// The sources, for the current time and the zone.
  final StatsSources sources;

  /// The estimate.
  final ToleranceEstimate estimate;

  /// Whether it is a class's estimate (one line, no cross line).
  final bool isClass;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final estimate = this.estimate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsNotice(l10n.statsToleranceIntro),
        StatsNotice(l10n.statsToleranceLowerWarning, icon: Icons.warning_amber),
        if (estimate is NoToleranceData)
          StatsNotice(
            l10n.statsToleranceNoData(estimate.reason.name),
            icon: Icons.block,
          )
        else if (estimate is ToleranceTimeline)
          ..._timeline(context, estimate),
      ],
    );
  }

  List<Widget> _timeline(BuildContext context, ToleranceTimeline timeline) {
    final l10n = AppLocalizations.of(context);
    final now = sources.now;
    final hasCross = !isClass && timeline.contributions.any((c) => c.isCross);
    final level = timeline.unrecoveredAt(now);
    final percent = NumberFormat.percentPattern(localeTag(context));
    final buildUp = timeline.buildUp;
    return [
      if (buildUp != null) StatsNotice(l10n.statsToleranceBuildUp(buildUp)),
      if (hasCross || isClass) StatsNotice(l10n.statsToleranceCrossNote),
      if (timeline.uncounted.isNotEmpty)
        StatsNotice(
          l10n.statsToleranceUncounted(timeline.uncounted.length),
          icon: Icons.warning_amber,
        ),
      const SizedBox(height: 8),
      Text(
        level > 0
            ? l10n.statsToleranceNow(percent.format(level))
            : l10n.statsToleranceNowNone,
        style: FigureStyles.of(context).dose,
      ),
      const SizedBox(height: 8),
      _ToleranceChart(
        sources: sources,
        timeline: timeline,
        isClass: isClass,
        hasCross: hasCross,
      ),
      SectionHeading(l10n.statsToleranceWindowsHeading),
      if (isClass)
        ..._windows(context, timeline.windows())
      else ...[
        Text(
          l10n.statsToleranceLegendDirect,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        ..._windows(context, timeline.windows(includeCross: false)),
        if (hasCross) ...[
          const SizedBox(height: 8),
          Text(
            l10n.statsToleranceLegendCross,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          ..._windows(context, timeline.windows()),
        ],
      ],
    ];
  }

  List<Widget> _windows(BuildContext context, List<ToleranceWindow> windows) {
    final l10n = AppLocalizations.of(context);
    final shown = windows
        .where((w) => w.end.isAfter(sources.now.subtract(toleranceChartPast)))
        .toList();
    if (shown.isEmpty) return [NoteText(l10n.statsToleranceNoWindows)];
    String at(DateTime instant) =>
        dateTimeText(context, instant, sources.deviceZoneId);
    return [
      for (final window in shown)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            l10n.statsToleranceWindow(
              window.kind.name,
              at(window.start),
              at(window.end),
            ),
            style: FigureStyles.of(context).time,
          ),
        ),
    ];
  }
}

class _ToleranceChart extends StatelessWidget {
  const new({
    required this.sources,
    required this.timeline,
    required this.isClass,
    required this.hasCross,
  });

  final StatsSources sources;
  final ToleranceTimeline timeline;
  final bool isClass;
  final bool hasCross;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = sources.now;
    final range = toleranceRange(timeline, now);
    final tag = localeTag(context);
    String day(DateTime instant) =>
        dateTimeText(context, instant, sources.deviceZoneId);
    double x(DateTime instant) =>
        instant.difference(range.from).inMinutes / Duration.minutesPerHour;
    List<FlSpot> spots(bool includeCross) => [
      for (final (instant, value) in tolerancePoints(
        timeline,
        from: range.from,
        to: range.to,
        includeCross: includeCross,
      ))
        FlSpot(x(instant), value),
    ];
    final uncertain = timeline
        .windows()
        .where(
          (w) =>
              w.kind == ToleranceWindowKind.recoveryTimeUncertain &&
              w.end.isAfter(range.from) &&
              w.start.isBefore(range.to),
        )
        .toList();
    final percent = NumberFormat.percentPattern(tag);
    final axisStyle = FigureStyles.of(context).time
        .copyWith(color: colors.onSurfaceVariant);
    final scaler = MediaQuery.textScalerOf(context);
    final chart = LineChart(
      LineChartData(
        minX: 0,
        maxX: x(range.to),
        minY: 0,
        maxY: 1,
        lineTouchData: const LineTouchData(enabled: false),
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: 0.5,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: colors.outlineVariant, strokeWidth: 1),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border(
            bottom: BorderSide(color: colors.outline),
            left: BorderSide(color: colors.outline),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          bottomTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 0.5,
              reservedSize: scaler.scale(56),
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  percent.format(value),
                  style: axisStyle,
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ),
          ),
        ),
        rangeAnnotations: RangeAnnotations(
          verticalRangeAnnotations: [
            for (final w in uncertain)
              VerticalRangeAnnotation(
                x1: x(w.start.isBefore(range.from) ? range.from : w.start),
                x2: x(w.end.isAfter(range.to) ? range.to : w.end),
                color: colors.surfaceContainerHighest,
              ),
          ],
        ),
        extraLinesData: ExtraLinesData(
          verticalLines: [
            VerticalLine(
              x: x(now),
              color: colors.onSurfaceVariant,
              strokeWidth: 1,
              dashArray: const [2, 4],
            ),
          ],
        ),
        lineBarsData: [
          if (hasCross)
            LineChartBarData(
              spots: spots(true),
              color: colors.secondary,
              barWidth: 2,
              dashArray: const [6, 4],
              dotData: const FlDotData(show: false),
            ),
          LineChartBarData(
            spots: spots(false),
            color: colors.primary,
            barWidth: 3,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
      duration: Duration.zero,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.statsToleranceAxis, style: theme.textTheme.titleSmall),
        // Room for the top axis label, centered on the chart's top edge.
        SizedBox(height: scaler.scale(16)),
        Semantics(
          label: l10n.statsToleranceChartSummary(
            day(range.from),
            day(range.to),
          ),
          image: true,
          child: ExcludeSemantics(child: SizedBox(height: 180, child: chart)),
        ),
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(day(range.from), style: axisStyle)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    day(range.to),
                    textAlign: TextAlign.end,
                    style: axisStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        _LegendLine(
          dashed: false,
          color: colors.primary,
          text: isClass
              ? l10n.statsToleranceLegendClass
              : l10n.statsToleranceLegendDirect,
        ),
        if (hasCross)
          _LegendLine(
            dashed: true,
            color: colors.secondary,
            text: l10n.statsToleranceLegendCross,
          ),
        _LegendSwatch(
          color: colors.surfaceContainerHighest,
          border: colors.outline,
          text: l10n.statsToleranceLegendUncertain,
        ),
        _LegendLine(
          dashed: true,
          color: colors.onSurfaceVariant,
          text: l10n.statsToleranceLegendNow,
          thin: true,
        ),
      ],
    );
  }
}

/// A legend entry: a short solid or dashed line, then its text, so the
/// lines differ by pattern as well as color.
class _LegendLine extends StatelessWidget {
  const new({
    required this.dashed,
    required this.color,
    required this.text,
    this.thin = false,
  });

  final bool dashed;
  final Color color;
  final String text;
  final bool thin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          ExcludeSemantics(
            child: CustomPaint(
              size: const Size(28, 12),
              painter: _LinePainter(
                color: color,
                dashed: dashed,
                width: thin ? 1 : 3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const new({required this.color, required this.border, required this.text});

  final Color color;
  final Color border;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 28,
              height: 12,
              decoration: BoxDecoration(
                color: color,
                border: Border.all(color: border),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const new({required this.color, required this.dashed, required this.width});

  final Color color;
  final bool dashed;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width;
    final y = size.height / 2;
    if (!dashed) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), paint);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.color != color || old.dashed != dashed || old.width != width;
}
