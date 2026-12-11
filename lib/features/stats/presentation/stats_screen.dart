// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/stats/application/stats_providers.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';
import 'package:zadrya/features/stats/presentation/stats_widgets.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Opens the history and tolerance of a substance for a consumer (null is
/// the user).
typedef OpenStatsSubstance = void Function(
  String substanceRef,
  String? consumer,
);

/// The root screen of the Stats tab (UC-08): frequency and total doses per
/// substance over a period, for one consumer, with a bar chart per
/// substance (docs/SPEC.md, "Stats"; docs/adr/0022-stats.md,
/// docs/adr/0033-stats-and-tolerance-screens.md).
class StatsScreen extends StatefulWidget {
  /// Creates the screen; [onOpenSubstance] opens a substance's history and
  /// tolerance.
  const new({this.onOpenSubstance, super.key});

  /// Opens a substance's history and tolerance.
  final OpenStatsSubstance? onOpenSubstance;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsPeriodKind _kind = StatsPeriodKind.last30Days;
  int? _year;
  String? _consumer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.statsTab)),
      ),
      body: SafeArea(child: StatsLoader(builder: _content)),
    );
  }

  Widget _content(BuildContext context, StatsSources sources) {
    final l10n = AppLocalizations.of(context);
    final firstWeekday =
        // DateTime.monday is 1 and Sunday 7; the locale gives 0 for Sunday.
        (MaterialLocalizations.of(context).firstDayOfWeekIndex + 6) % 7 + 1;
    final consumer = sources.companions.contains(_consumer) ? _consumer : null;
    final years = sources.years(consumer);
    final year = years.contains(_year) ? _year! : years.first;
    final overview = statsOverview(
      sources,
      kind: _kind,
      firstWeekday: firstWeekday,
      year: year,
      consumer: consumer,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (sources.companions.isNotEmpty) ...[
          _ConsumerPicker(
            companions: sources.companions,
            value: consumer,
            onChanged: (value) => setState(() => _consumer = value),
          ),
          const SizedBox(height: 16),
        ],
        Semantics(
          header: true,
          child: Text(
            l10n.statsPeriodLabel,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: 8),
        _PeriodPicker(
          value: _kind,
          onChanged: (kind) => setState(() => _kind = kind),
        ),
        if (_kind == StatsPeriodKind.calendarYear)
          _YearPicker(
            year: year,
            years: years,
            onChanged: (value) => setState(() => _year = value),
          ),
        const SizedBox(height: 8),
        StatsNotice(l10n.statsDescriptiveNote),
        if (sources.problemCount > 0)
          StatsNotice(
            l10n.statsReadProblems(sources.problemCount),
            icon: Icons.warning_amber,
          ),
        if (sources.deviceZoneIsFallback)
          StatsNotice(l10n.statsDeviceZoneFallback, icon: Icons.public_off),
        if (overview.unresolvedZoneCount > 0)
          StatsNotice(
            l10n.statsUnresolvedZones(overview.unresolvedZoneCount),
            icon: Icons.public_off,
          ),
        if (overview.substances.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              l10n.statsEmpty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        for (final stats in overview.substances)
          _SubstanceCard(
            sources: sources,
            overview: overview,
            stats: stats,
            onOpen: widget.onOpenSubstance == null
                ? null
                : () => widget.onOpenSubstance!(stats.substanceRef, consumer),
          ),
      ],
    );
  }
}

class _ConsumerPicker extends StatelessWidget {
  const new({
    required this.companions,
    required this.value,
    required this.onChanged,
  });

  final List<String> companions;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DropdownMenu<String?>(
      initialSelection: value,
      label: Text(l10n.statsConsumerLabel),
      expandedInsets: EdgeInsets.zero,
      onSelected: onChanged,
      dropdownMenuEntries: [
        DropdownMenuEntry(value: null, label: l10n.statsConsumerYou),
        for (final name in companions)
          DropdownMenuEntry(value: name, label: name),
      ],
    );
  }
}

class _PeriodPicker extends StatelessWidget {
  const new({required this.value, required this.onChanged});

  final StatsPeriodKind value;
  final ValueChanged<StatsPeriodKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Chips wrap at 200 % text, where a segmented button would not fit.
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final kind in StatsPeriodKind.values)
          ChoiceChip(
            label: Text(l10n.statsPeriod(kind.name)),
            selected: kind == value,
            onSelected: (_) => onChanged(kind),
          ),
      ],
    );
  }
}

class _YearPicker extends StatelessWidget {
  const new({required this.year, required this.years, required this.onChanged});

  final int year;

  /// Newest first.
  final List<int> years;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final index = years.indexOf(year);
    return Row(
      children: [
        IconButton(
          tooltip: l10n.statsPreviousYear,
          onPressed: index + 1 < years.length
              ? () => onChanged(years[index + 1])
              : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            l10n.statsYear('$year'),
            textAlign: TextAlign.center,
            style: FigureStyles.of(context).dose,
          ),
        ),
        IconButton(
          tooltip: l10n.statsNextYear,
          onPressed: index > 0 ? () => onChanged(years[index - 1]) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class _SubstanceCard extends StatelessWidget {
  const new({
    required this.sources,
    required this.overview,
    required this.stats,
    required this.onOpen,
  });

  final StatsSources sources;
  final StatsOverview overview;
  final SubstanceStats stats;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final figures = FigureStyles.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 16),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                substanceName(context, sources, stats.substanceRef),
                style: theme.textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 4),
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.statsDoseCount(stats.ingestionCount),
                    style: figures.dose,
                  ),
                  Text(
                    l10n.statsDayAndExperienceCount(
                      stats.dayCount,
                      stats.experienceCount,
                    ),
                    style: figures.time,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.statsTotalsHeading,
                    style: theme.textTheme.titleSmall,
                  ),
                  for (final total in stats.totals)
                    Text(
                      totalText(context, sources, total),
                      style: figures.time,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FrequencyChart(
              sources: sources,
              period: overview.period,
              stats: stats,
              partialBar: overview.partialBar,
            ),
            if (onOpen != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonalIcon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.history),
                  label: Text(l10n.statsOpenSubstance),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
