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
/// an estimate of recovery, the build-up wording of every counted
/// substance, dose and repeated use ignored, cross-tolerance labelled and
/// apart from the substance's own doses, "may be lower than shown", no dose
/// suggestion, and "no data" never shown as zero.
class ToleranceSection extends StatelessWidget {
  /// Creates the section for [view].
  const new({required this.sources, required this.view, super.key});

  /// The sources, for the current time and the zone.
  final StatsSources sources;

  /// The estimate and what it shows, computed once.
  final ToleranceView view;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final estimate = view.estimate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsNotice(l10n.statsToleranceIntro),
        StatsNotice(l10n.statsToleranceLowerWarning, icon: Icons.warning_amber),
        if (estimate is NoToleranceData)
          StatsNotice(
            view.isClass
                ? l10n.statsToleranceClassNoData(estimate.reason.name)
                : l10n.statsToleranceNoData(estimate.reason.name),
            icon: Icons.block,
          )
        else
          ..._timeline(context),
      ],
    );
  }

  List<Widget> _timeline(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final percent = NumberFormat.percentPattern(localeTag(context));
    final dose = FigureStyles.of(context).dose;
    final own = view.ownNow > 0
        ? (view.isClass
              ? l10n.statsToleranceNowClass(percent.format(view.ownNow))
              : l10n.statsToleranceNow(percent.format(view.ownNow)))
        : (view.isClass
              ? l10n.statsToleranceNowNoneClass
              : l10n.statsToleranceNowNone);
    return [
      for (final b in view.buildUps)
        StatsNotice(l10n.statsToleranceBuildUpOf(b.substance, b.text)),
      if (view.hasCross || view.isClass)
        StatsNotice(l10n.statsToleranceCrossNote),
      if (view.uncountedCount > 0)
        StatsNotice(
          l10n.statsToleranceUncounted(view.uncountedCount),
          icon: Icons.warning_amber,
        ),
      const SizedBox(height: 8),
      Text(own, style: dose),
      if (view.hasCross)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            view.crossNow > 0
                ? l10n.statsToleranceNowCross(percent.format(view.crossNow))
                : l10n.statsToleranceNowCrossNone,
            style: dose,
          ),
        ),
      const SizedBox(height: 8),
      _ToleranceChart(sources: sources, view: view),
      SectionHeading(l10n.statsToleranceWindowsHeading),
      if (view.isClass)
        ..._windows(context, view.ownWindows)
      else ...[
        Text(
          l10n.statsToleranceLegendDirect,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        ..._windows(context, view.ownWindows),
        if (view.hasCross) ...[
          const SizedBox(height: 8),
          Text(
            l10n.statsToleranceLegendCross,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          ..._windows(context, view.crossWindows),
        ],
      ],
    ];
  }

  List<Widget> _windows(BuildContext context, List<ToleranceWindow> windows) {
    final l10n = AppLocalizations.of(context);
    if (windows.isEmpty) return [NoteText(l10n.statsToleranceNoWindows)];
    final markUtc = !sources.deviceZoneResolved();
    String at(DateTime instant) =>
        dateTimeText(context, instant, sources.deviceZoneId, markUtc: markUtc);
    return [
      for (final window in windows)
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
  const new({required this.sources, required this.view});

  final StatsSources sources;
  final ToleranceView view;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = sources.now;
    final range = view.range!;
    final markUtc = !sources.deviceZoneResolved();
    String day(DateTime instant) =>
        dateTimeText(context, instant, sources.deviceZoneId, markUtc: markUtc);
    double x(DateTime instant) =>
        instant.difference(range.from).inMinutes / Duration.minutesPerHour;
    List<FlSpot> spots(List<(DateTime, double)> points) => [
      for (final (instant, value) in points) FlSpot(x(instant), value),
    ];
    DateTime clip(DateTime t) => t.isBefore(range.from)
        ? range.from
        : t.isAfter(range.to)
        ? range.to
        : t;
    final bands = [
      for (final span in view.uncertain)
        if (span.end.isAfter(range.from) && span.start.isBefore(range.to))
          (x1: x(clip(span.start)), x2: x(clip(span.end))),
    ];
    final percent = NumberFormat.percentPattern(localeTag(context));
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
        // The fill of an uncertain span is decorative; its edges are drawn
        // in the outline color, which reaches 3:1 on the page.
        rangeAnnotations: RangeAnnotations(
          verticalRangeAnnotations: [
            for (final band in bands)
              VerticalRangeAnnotation(
                x1: band.x1,
                x2: band.x2,
                color: colors.surfaceContainerHighest,
              ),
          ],
        ),
        extraLinesData: ExtraLinesData(
          verticalLines: [
            for (final band in bands) ...[
              VerticalLine(x: band.x1, color: colors.outline, strokeWidth: 1),
              VerticalLine(x: band.x2, color: colors.outline, strokeWidth: 1),
            ],
            VerticalLine(
              x: x(now),
              color: colors.onSurfaceVariant,
              strokeWidth: 1,
              dashArray: const [2, 4],
            ),
          ],
        ),
        lineBarsData: [
          if (view.hasCross)
            LineChartBarData(
              spots: spots(view.crossPoints),
              color: colors.secondary,
              barWidth: 2,
              dashArray: const [6, 4],
              dotData: const FlDotData(show: false),
            ),
          LineChartBarData(
            spots: spots(view.ownPoints),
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
          text: view.isClass
              ? l10n.statsToleranceLegendClass
              : l10n.statsToleranceLegendDirect,
        ),
        if (view.hasCross)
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
