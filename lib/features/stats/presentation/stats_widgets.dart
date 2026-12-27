// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Builds [builder] once every stats source is read; shows progress while
/// they load, and a read error, never a part of the stats, when one fails,
/// also after data was shown. When the app resumes it reads the clock and
/// the device zone again.
class StatsLoader extends ConsumerStatefulWidget {
  /// Creates the loader.
  const new({required this.builder, super.key});

  /// The content, built from the loaded sources.
  final Widget Function(BuildContext context, StatsSources sources) builder;

  @override
  ConsumerState<StatsLoader> createState() => _StatsLoaderState();
}

class _StatsLoaderState extends ConsumerState<StatsLoader> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref
        ..invalidate(currentTimeProvider)
        ..invalidate(currentDeviceZoneProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sources = ref.watch(statsSourcesProvider);
    if (sources.hasError) {
      return MessageBody(icon: Icons.error_outline, text: l10n.statsReadError);
    }
    if (sources.value case final value?) return widget.builder(context, value);
    return Center(
      child: CircularProgressIndicator(semanticsLabel: l10n.statsLoading),
    );
  }
}

/// The notice every stats screen shows when the device zone could not be
/// read or is not known, so dates and times are taken in UTC.
List<Widget> zoneNotices(BuildContext context, StatsSources sources) => [
  if (!sources.deviceZoneResolved())
    StatsNotice(
      AppLocalizations.of(context).statsDeviceZoneFallback,
      icon: Icons.public_off,
    ),
];

/// The locale's tag, for number and date formats.
String localeTag(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

/// Formats a dose or a total: grouped, up to six decimals, never rounded to
/// zero.
String formatAmount(BuildContext context, double value) =>
    (NumberFormat.decimalPattern(
      localeTag(context),
    )..maximumFractionDigits = 6).format(value);

/// The display name of [ref]: the dataset's name, a custom substance's
/// name, or "unknown substance".
String substanceName(BuildContext context, StatsSources sources, String ref) {
  if (sources.catalog.substance(ref) != null) return ref;
  return sources.customSubstance(ref)?.name ??
      AppLocalizations.of(context).statsUnknownSubstance;
}

/// One total, with its unknown doses and estimate flag, never summed with
/// another unit (docs/adr/0022-stats.md, "Totals").
String totalText(BuildContext context, StatsSources sources, DoseTotal total) {
  final l10n = AppLocalizations.of(context);
  final customId = total.customUnitId;
  final customName = customId == null
      ? null
      : sources.customUnit(customId)?.name ?? l10n.statsCustomUnitMissing;
  final amount = total.amount;
  final main = switch ((amount, customName)) {
    // An unknown dose can have no unit at all (docs/adr/0027).
    (null, null) when total.units.trim().isEmpty => l10n.statsDoseUnknown,
    (null, null) => l10n.statsTotalNoKnownDose(total.units),
    (null, final name?) => l10n.statsTotalNoKnownDose(name),
    (final value?, null) => l10n.statsTotalAmount(
      formatAmount(context, value),
      total.units,
    ),
    (final value?, final name?) => l10n.statsTotalCustomAmount(
      formatAmount(context, value),
      name,
    ),
  };
  return [
    main,
    if (total.includesEstimate) l10n.statsIncludesEstimate,
    if (total.unknownCount > 0) l10n.statsUnknownDoses(total.unknownCount),
  ].join(', ');
}

/// The totals of a bar or a period, one per line; an empty bar has none.
String totalsText(
  BuildContext context,
  StatsSources sources,
  List<DoseTotal> totals,
) => totals.map((t) => totalText(context, sources, t)).join('\n');

/// A duration in days and hours, hours and minutes, or minutes.
String durationText(BuildContext context, Duration duration) {
  final l10n = AppLocalizations.of(context);
  final number = NumberFormat.decimalPattern(localeTag(context));
  final minutes = duration.inMinutes;
  if (minutes >= Duration.minutesPerDay) {
    return l10n.statsDurationDays(
      number.format(duration.inDays),
      number.format(duration.inHours % Duration.hoursPerDay),
    );
  }
  if (minutes >= Duration.minutesPerHour) {
    return l10n.statsDurationHours(
      number.format(duration.inHours),
      number.format(minutes % Duration.minutesPerHour),
    );
  }
  return l10n.statsDurationMinutes(number.format(minutes));
}

/// [instant] as a date and time in [zoneId], marked "(UTC)" when the zone
/// is not known or [markUtc] is set (the device zone could not be read).
String dateTimeText(
  BuildContext context,
  DateTime instant,
  String zoneId, {
  bool markUtc = false,
}) {
  final zone = tz.timeZoneDatabase.isInitialized
      ? tz.timeZoneDatabase.locations[zoneId]
      : null;
  final local = zone == null
      ? instant.toUtc()
      : tz.TZDateTime.from(instant, zone);
  final naive = DateTime(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
  final text = DateFormat.yMMMd(localeTag(context)).add_Hm().format(naive);
  return zone == null || markUtc
      ? AppLocalizations.of(context).statsTimeUtc(text)
      : text;
}

/// The label of bar [index] of [period].
String barLabel(BuildContext context, StatsPeriod period, int index) {
  final l10n = AppLocalizations.of(context);
  final tag = localeTag(context);
  final start = period.bucketStarts[index];
  final date = DateTime(start.year, start.month, start.day);
  return switch (period.bucketSize) {
    StatsBucketSize.day => DateFormat.MMMd(tag).format(date),
    StatsBucketSize.week => l10n.statsWeekOf(DateFormat.MMMd(tag).format(date)),
    StatsBucketSize.month => DateFormat.yMMM(tag).format(date),
  };
}

/// A short note with an icon, for warnings that must stay next to the
/// figures; the icon is decorative, the text carries the meaning.
class StatsNotice extends StatelessWidget {
  /// Creates the notice.
  const new(this.text, {this.icon = Icons.info_outline, super.key});

  /// The localized text.
  final String text;

  /// The icon before it.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The marker under a bar with doses of unknown amount.
const unknownMarker = '?';

/// The marker under a bar that includes estimated doses.
const estimateMarker = '≈';

/// The charts of one substance over a period: the frequency bars, then one
/// total-dose chart per total unit (never two units on one axis), each with
/// a screen reader summary; a toggle shows a table of every bar (doses and
/// totals) instead. The bar holding today is outlined, not filled, and
/// named "(in progress)" (docs/adr/0022-stats.md, "Periods";
/// docs/adr/0033-stats-and-tolerance-screens.md).
class SubstanceCharts extends StatefulWidget {
  /// Creates the charts.
  const new({
    required this.sources,
    required this.overview,
    required this.stats,
    super.key,
  });

  /// The sources, to name custom units.
  final StatsSources sources;

  /// The period, its shown bars and the bar in progress.
  final StatsOverview overview;

  /// The substance's stats.
  final SubstanceStats stats;

  @override
  State<SubstanceCharts> createState() => _SubstanceChartsState();
}

class _SubstanceChartsState extends State<SubstanceCharts> {
  var _asTable = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final overview = widget.overview;
    String label(int index) {
      final text = barLabel(context, overview.period, index);
      return index == overview.partialBar ? l10n.statsInProgress(text) : text;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_asTable)
          _BarTable(
            sources: widget.sources,
            stats: widget.stats,
            barCount: overview.barCount,
            label: label,
          )
        else ...[
          _FrequencyBars(overview: overview, stats: widget.stats, label: label),
          for (final total in widget.stats.totals)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: _TotalBars(
                sources: widget.sources,
                overview: overview,
                stats: widget.stats,
                total: total,
                label: label,
              ),
            ),
        ],
        if (overview.partialBar != null)
          StatsNotice(l10n.statsPartialBarNote, icon: Icons.timelapse),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _asTable = !_asTable),
            icon: Icon(_asTable ? Icons.bar_chart : Icons.table_rows_outlined),
            label: Text(_asTable ? l10n.statsShowChart : l10n.statsShowTable),
          ),
        ),
      ],
    );
  }
}

/// Whether [a] and [b] are totals of the same unit.
bool sameTotalUnit(DoseTotal a, DoseTotal b) =>
    a.isMass == b.isMass &&
    a.units == b.units &&
    a.customUnitId == b.customUnitId;

/// The name of [total]'s unit: its unit, or its custom unit's name. Unknown
/// doses can have been stored without one.
String totalUnitName(
  BuildContext context,
  StatsSources sources,
  DoseTotal total,
) {
  final customId = total.customUnitId;
  final l10n = AppLocalizations.of(context);
  if (customId == null) {
    return total.units.trim().isEmpty ? l10n.statsUnitMissing : total.units;
  }
  return sources.customUnit(customId)?.name ?? l10n.statsCustomUnitMissing;
}

class _FrequencyBars extends StatelessWidget {
  const new({required this.overview, required this.stats, required this.label});

  final StatsOverview overview;
  final SubstanceStats stats;
  final String Function(int index) label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = NumberFormat.decimalPattern(localeTag(context));
    final values = [
      for (final bar in stats.buckets.take(overview.barCount))
        bar.ingestionCount.toDouble(),
    ];
    final highest = values.fold<double>(0, (a, v) => v > a ? v : a);
    return _ChartBlock(
      title: l10n.statsChartTitle(overview.period.bucketSize.name),
      summary: l10n.statsChartSummary(
        number.format(values.length),
        label(0),
        label(values.length - 1),
        number.format(highest),
      ),
      first: label(0),
      last: label(values.length - 1),
      chart: StatsBarChart(
        values: values,
        partialBar: overview.partialBar,
        axisLabel: (value) => number.format(value.round()),
      ),
    );
  }
}

class _TotalBars extends StatelessWidget {
  const new({
    required this.sources,
    required this.overview,
    required this.stats,
    required this.total,
    required this.label,
  });

  final StatsSources sources;
  final StatsOverview overview;
  final SubstanceStats stats;
  final DoseTotal total;
  final String Function(int index) label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = NumberFormat.decimalPattern(localeTag(context));
    final unit = totalUnitName(context, sources, total);
    final bars = [
      for (final bar in stats.buckets.take(overview.barCount))
        bar.totals.where((t) => sameTotalUnit(t, total)).firstOrNull,
    ];
    final values = [for (final t in bars) t?.amount ?? 0.0];
    final highest = values.fold<double>(0, (a, v) => v > a ? v : a);
    // A bar whose every dose has an unknown amount has an unknown total,
    // never a zero one: it is drawn apart from an empty bar.
    final unknownOnly = {
      for (final (index, t) in bars.indexed)
        if (t != null && t.knownCount == 0 && t.unknownCount > 0) index,
    };
    final unknownBars = [
      for (final (index, t) in bars.indexed)
        if ((t?.unknownCount ?? 0) > 0 && !unknownOnly.contains(index)) index,
    ].length;
    final estimateBars = bars.where((t) => t?.includesEstimate ?? false).length;
    // No dose of a known amount in any bar: there is no highest bar to name,
    // and "0" would read as an amount. A known dose of 0 is an amount, so
    // this counts known doses rather than comparing the highest value.
    final noKnownAmount = !bars.any((t) => (t?.knownCount ?? 0) > 0);
    final summary = [
      if (noKnownAmount)
        l10n.statsTotalChartSummaryUnknownOnly(
          unit,
          number.format(values.length),
          label(0),
          label(values.length - 1),
        )
      else
        l10n.statsTotalChartSummary(
          unit,
          number.format(values.length),
          label(0),
          label(values.length - 1),
          formatAmount(context, highest),
        ),
      if (unknownOnly.isNotEmpty)
        l10n.statsChartUnknownOnlyBars(unknownOnly.length),
      if (unknownBars > 0) l10n.statsChartUnknownBars(unknownBars),
      if (estimateBars > 0) l10n.statsChartEstimateBars(estimateBars),
    ].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChartBlock(
          title: l10n.statsTotalChartTitle(
            overview.period.bucketSize.name,
            unit,
          ),
          summary: summary,
          first: label(0),
          last: label(values.length - 1),
          chart: StatsBarChart(
            values: values,
            partialBar: overview.partialBar,
            unknownOnly: unknownOnly,
            noKnownAmount: noKnownAmount,
            axisLabel: (value) => formatAmount(context, value),
            markers: [
              for (final t in bars)
                [
                  if ((t?.unknownCount ?? 0) > 0) unknownMarker,
                  if (t?.includesEstimate ?? false) estimateMarker,
                ],
            ],
          ),
        ),
        if (unknownOnly.isNotEmpty) StatsNotice(l10n.statsMarkerUnknownOnly),
        if (unknownBars > 0) StatsNotice(l10n.statsMarkerUnknown),
        if (estimateBars > 0) StatsNotice(l10n.statsMarkerEstimate),
      ],
    );
  }
}

/// A chart with its heading, its summary for screen readers (the painted
/// chart is hidden from them) and the labels of its first and last bars.
class _ChartBlock extends StatelessWidget {
  const new({
    required this.title,
    required this.summary,
    required this.first,
    required this.last,
    required this.chart,
  });

  final String title;
  final String summary;
  final String first;
  final String last;
  final Widget chart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final figures = FigureStyles.of(context).time;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.titleSmall),
        ),
        const SizedBox(height: 12),
        Semantics(
          label: summary,
          image: true,
          child: ExcludeSemantics(child: chart),
        ),
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(first, style: figures)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(last, textAlign: TextAlign.end, style: figures),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Bars of [values] from 0, the [partialBar] (in progress) outlined and
/// dashed instead of filled, and visible even at 0. The bars in
/// [unknownOnly] (every dose of unknown amount, so an unknown total) are
/// a short outline, never an empty bar that reads as zero: solid, or
/// dashed when it is also the bar in progress. When no bar has a known
/// amount, the axis shows no top value and no top grid line, so a stub
/// never reads as one.
/// [markers] are drawn under each bar, top to bottom.
class StatsBarChart extends StatelessWidget {
  /// Creates the chart.
  const new({
    required this.values,
    required this.partialBar,
    required this.axisLabel,
    this.unknownOnly = const {},
    this.noKnownAmount = false,
    this.markers,
    super.key,
  });

  /// One value per bar.
  final List<double> values;

  /// The bar in progress, or null.
  final int? partialBar;

  /// The text of an axis value.
  final String Function(double value) axisLabel;

  /// The bars whose total is unknown because every dose in them is of
  /// unknown amount.
  final Set<int> unknownOnly;

  /// Whether no bar has a dose of known amount: the axis then shows only
  /// its zero line, with no top value or top grid line.
  final bool noKnownAmount;

  /// The markers under each bar, or null for none.
  final List<List<String>>? markers;

  /// The share of the axis an in-progress bar with a value of 0 is drawn
  /// to, so its outline stays visible.
  static const emptyPartialHeight = 0.03;

  /// The share of the axis a bar in [unknownOnly] is drawn to: a stub
  /// taller than an empty in-progress bar, outlined and not filled, so it
  /// reads neither as zero nor as an amount.
  static const unknownOnlyHeight = 0.08;

  /// The largest text scale of the markers under the bars: they grow with
  /// the text up to this, so they stay under their own bar.
  static const maxMarkerScale = 1.5;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final figures = FigureStyles.of(context).time
        .copyWith(color: colors.onSurfaceVariant);
    final scaler = MediaQuery.textScalerOf(context);
    final highest = values.fold<double>(0, (a, v) => v > a ? v : a);
    final top = highest <= 0 ? 1.0 : highest;
    final width = values.length > 13 ? 6.0 : 14.0;
    final markers = this.markers;
    final markerRows = markers == null
        ? 0
        : markers.fold(0, (a, m) => m.length > a ? m.length : a);
    final markerScaler = scaler.clamp(maxScaleFactor: maxMarkerScale);
    final markerRow = markerScaler.scale(14);
    final markerStyle = figures.copyWith(
      color: colors.onSurface,
      fontSize: 12,
      height: 14 / 12,
    );
    // The axis keeps room for its widest label, so none is cut at large
    // text sizes or with long totals.
    double labelWidth(double value) {
      final painter = TextPainter(
        text: TextSpan(text: axisLabel(value), style: figures),
        textScaler: scaler,
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final axisWidth = [
      labelWidth(0),
      labelWidth(top),
    ].fold<double>(0, (a, w) => w > a ? w : a);
    return SizedBox(
      height: 140 + markerRows * markerRow,
      child: BarChart(
        BarChartData(
          maxY: top,
          minY: 0,
          alignment: BarChartAlignment.spaceBetween,
          barTouchData: const BarTouchData(enabled: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: top,
            // Without a known amount the top line has no label: it would
            // read as a scale.
            checkToShowHorizontalLine: (value) => !noKnownAmount || value <= 0,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: colors.outlineVariant, strokeWidth: 1),
          ),
          borderData: FlBorderData(
            show: true,
            border: Border(bottom: BorderSide(color: colors.outline)),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            bottomTitles: markerRows == 0
                ? const AxisTitles()
                : AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: markerRows * markerRow,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        space: 0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final marker in markers![value.toInt()])
                              Text(
                                marker,
                                style: markerStyle,
                                textScaler: markerScaler,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: top,
                // The label, the gap SideTitleWidget leaves and a margin.
                reservedSize: axisWidth + 12,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    noKnownAmount && value > 0 ? '' : axisLabel(value),
                    style: figures,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                  ),
                ),
              ),
            ),
          ),
          barGroups: [
            for (final (index, value) in values.indexed)
              BarChartGroupData(
                x: index,
                barRods: [
                  if (index == partialBar)
                    BarChartRodData(
                      toY: unknownOnly.contains(index)
                          ? top * unknownOnlyHeight
                          : value > 0
                          ? value
                          : top * emptyPartialHeight,
                      width: width,
                      color: colors.surface,
                      borderSide: BorderSide(color: colors.primary, width: 2),
                      borderDashArray: const [3, 2],
                      borderRadius: BorderRadius.zero,
                    )
                  else if (unknownOnly.contains(index))
                    BarChartRodData(
                      toY: top * unknownOnlyHeight,
                      width: width,
                      color: colors.surface,
                      borderSide: BorderSide(color: colors.onSurface, width: 2),
                      borderRadius: BorderRadius.zero,
                    )
                  else
                    BarChartRodData(
                      toY: value,
                      width: width,
                      color: colors.primary,
                      borderRadius: BorderRadius.zero,
                    ),
                ],
              ),
          ],
        ),
        duration: Duration.zero,
      ),
    );
  }
}

class _BarTable extends StatelessWidget {
  const new({
    required this.sources,
    required this.stats,
    required this.barCount,
    required this.label,
  });

  final StatsSources sources;
  final SubstanceStats stats;
  final int barCount;
  final String Function(int index) label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final figures = FigureStyles.of(context).time;
    final number = NumberFormat.decimalPattern(localeTag(context));
    final header = theme.textTheme.labelLarge;
    Widget cell(String text, {TextStyle? style, bool end = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Text(
        text,
        style: style,
        textAlign: end ? TextAlign.end : TextAlign.start,
      ),
    );
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(4),
      },
      border: TableBorder(
        horizontalInside: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      children: [
        TableRow(
          children: [
            cell(l10n.statsTableBar, style: header),
            cell(l10n.statsTableDoses, style: header, end: true),
            cell(l10n.statsTableTotals, style: header),
          ],
        ),
        for (final (index, bar) in stats.buckets.take(barCount).indexed)
          TableRow(
            children: [
              cell(label(index), style: figures),
              cell(
                number.format(bar.ingestionCount),
                style: figures,
                end: true,
              ),
              cell(totalsText(context, sources, bar.totals), style: figures),
            ],
          ),
      ],
    );
  }
}
