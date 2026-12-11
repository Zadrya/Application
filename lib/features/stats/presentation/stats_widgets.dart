// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';
import 'package:zadrya/features/substances/presentation/substance_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Builds [builder] once every stats source is read; shows progress while
/// they load, and a read error, never a part of the stats, when one fails.
class StatsLoader extends ConsumerWidget {
  /// Creates the loader.
  const new({required this.builder, super.key});

  /// The content, built from the loaded sources.
  final Widget Function(BuildContext context, StatsSources sources) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return switch (ref.watch(statsSourcesProvider)) {
      AsyncData(:final value) => builder(context, value),
      AsyncError() => MessageBody(
        icon: Icons.error_outline,
        text: l10n.statsReadError,
      ),
      _ => Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.statsLoading),
      ),
    };
  }
}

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

/// [instant] as a date and time in [zoneId] (UTC when it is not known).
String dateTimeText(BuildContext context, DateTime instant, String zoneId) {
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
  return DateFormat.yMMMd(localeTag(context)).add_Hm().format(naive);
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

/// The frequency bars of one substance over a period, with a screen reader
/// summary and a table of every bar (doses and totals) instead of the chart
/// on demand. The bar holding today is outlined, not filled, and says so in
/// text (docs/adr/0022-stats.md, "Periods").
class FrequencyChart extends StatefulWidget {
  /// Creates the chart.
  const new({
    required this.sources,
    required this.period,
    required this.stats,
    required this.partialBar,
    super.key,
  });

  /// The sources, to name custom units.
  final StatsSources sources;

  /// The period and its bars.
  final StatsPeriod period;

  /// The substance's stats.
  final SubstanceStats stats;

  /// The bar still in progress, or null.
  final int? partialBar;

  @override
  State<FrequencyChart> createState() => _FrequencyChartState();
}

class _FrequencyChartState extends State<FrequencyChart> {
  var _asTable = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final bars = widget.stats.buckets;
    final last = bars.length - 1;
    var highest = 0;
    for (final bar in bars) {
      if (bar.ingestionCount > highest) highest = bar.ingestionCount;
    }
    final number = NumberFormat.decimalPattern(localeTag(context));
    String label(int index) {
      final text = barLabel(context, widget.period, index);
      return index == widget.partialBar ? l10n.statsInProgress(text) : text;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.statsChartTitle(widget.period.bucketSize.name),
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: 8),
        if (_asTable)
          _BarTable(sources: widget.sources, stats: widget.stats, label: label)
        else ...[
          Semantics(
            label: l10n.statsChartSummary(
              number.format(bars.length),
              label(0),
              label(last),
              number.format(highest),
            ),
            image: true,
            child: ExcludeSemantics(
              child: SizedBox(height: 140, child: _bars(context, highest)),
            ),
          ),
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(label(0), style: FigureStyles.of(context).time),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label(last),
                      textAlign: TextAlign.end,
                      style: FigureStyles.of(context).time,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (widget.partialBar != null)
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

  Widget _bars(BuildContext context, int highest) {
    final colors = Theme.of(context).colorScheme;
    final figures = FigureStyles.of(context).time
        .copyWith(color: colors.onSurfaceVariant);
    final scaler = MediaQuery.textScalerOf(context);
    final number = NumberFormat.decimalPattern(localeTag(context));
    final top = highest < 1 ? 1.0 : highest.toDouble();
    final width = widget.stats.buckets.length > 13 ? 6.0 : 14.0;
    return BarChart(
      BarChartData(
        maxY: top,
        minY: 0,
        alignment: BarChartAlignment.spaceBetween,
        barTouchData: const BarTouchData(enabled: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: top,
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
          bottomTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: top,
              reservedSize: scaler.scale(32),
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(number.format(value.round()), style: figures),
              ),
            ),
          ),
        ),
        barGroups: [
          for (final (index, bar) in widget.stats.buckets.indexed)
            BarChartGroupData(
              x: index,
              barRods: [
                if (index == widget.partialBar)
                  BarChartRodData(
                    toY: bar.ingestionCount.toDouble(),
                    width: width,
                    color: colors.surface,
                    borderSide: BorderSide(color: colors.primary, width: 2),
                    borderDashArray: const [3, 2],
                    borderRadius: BorderRadius.zero,
                  )
                else
                  BarChartRodData(
                    toY: bar.ingestionCount.toDouble(),
                    width: width,
                    color: colors.primary,
                    borderRadius: BorderRadius.zero,
                  ),
              ],
            ),
        ],
      ),
      duration: Duration.zero,
    );
  }
}

class _BarTable extends StatelessWidget {
  const new({required this.sources, required this.stats, required this.label});

  final StatsSources sources;
  final SubstanceStats stats;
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
        for (final (index, bar) in stats.buckets.indexed)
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
