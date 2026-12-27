// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/presentation/calendar_grid.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/features/journal/presentation/calendar_sheets.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The calendar (docs/SPEC.md, Calendar; UC-07): a month grid with a dot
/// per substance or the intensity of each day, swiped between months, with
/// filters, a "Today" button and the detail of a day in a bottom sheet
/// (docs/adr/0032-calendar-screen.md).
class CalendarScreen extends ConsumerStatefulWidget {
  /// Creates the screen; [onLog] opens the logging form, from the same "+"
  /// button as the journal list (docs/SPEC.md, Journal: "+" from any
  /// Journal view).
  const new({required this.onLog, required this.onOpenExperience, super.key});

  /// Opens the form that logs an ingestion.
  final VoidCallback onLog;

  /// Opens the experience with this identifier.
  final ValueChanged<String> onOpenExperience;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

/// A month as one number, so that pages are months.
int _indexOf(DateTime date) => date.year * 12 + date.month - 1;

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late int _index = _indexOf(ref.read(calendarTodayProvider));
  late final PageController _pages = PageController(initialPage: _index);
  bool _intensity = false;
  CalendarFilter _filter = CalendarFilter();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    final pages = _pages;
    if (!pages.hasClients) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion || (index - _index).abs() > 1) {
      pages.jumpToPage(index);
    } else {
      pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _openFilter(CalendarSource source) {
    final l10n = AppLocalizations.of(context);
    final customNames =
        ref.read(calendarCustomNamesProvider).value?.byId ?? const {};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => CalendarFilterSheet(
        substances: source.substances,
        companions: source.companions,
        filter: _filter,
        name: (s) => substanceName(l10n, customNames, s),
        onChanged: (filter) => setState(() => _filter = filter),
      ),
    );
  }

  void _openDay(CalendarDay day) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => CalendarDaySheet(
      day: day,
      filter: _filter,
      onOpenExperience: widget.onOpenExperience,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(calendarTodayProvider);
    final source = ref.watch(calendarSourceProvider).value;
    final isFiltered = _filter != CalendarFilter();
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.calendarTitle)),
        actions: [
          IconButton(
            tooltip: l10n.calendarGoToToday,
            icon: const Icon(Icons.today_outlined),
            onPressed: () => _goTo(_indexOf(today)),
          ),
          IconButton(
            tooltip: _intensity
                ? l10n.calendarShowSubstances
                : l10n.calendarShowIntensity,
            icon: Icon(
              _intensity ? Icons.scatter_plot_outlined : Icons.grid_on,
            ),
            onPressed: () => setState(() => _intensity = !_intensity),
          ),
          IconButton(
            tooltip: isFiltered ? l10n.calendarFilterOn : l10n.calendarFilter,
            icon: Icon(
              isFiltered ? Icons.filter_alt : Icons.filter_alt_outlined,
            ),
            onPressed: source == null ? null : () => _openFilter(source),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.logIngestionTitle,
        onPressed: widget.onLog,
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _MonthHeader(
              index: _index,
              onPrevious: () => _goTo(_index - 1),
              onNext: () => _goTo(_index + 1),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                // Keeps the months on each side built, so a swipe finds them
                // computed (120 Hz).
                allowImplicitScrolling: true,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) => _MonthPage(
                  year: index ~/ 12,
                  month: index % 12 + 1,
                  today: today,
                  intensity: _intensity,
                  filter: _filter,
                  onClearFilter: () =>
                      setState(() => _filter = CalendarFilter()),
                  onOpenDay: _openDay,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const new({
    required this.index,
    required this.onPrevious,
    required this.onNext,
  });

  final int index;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final title = MaterialLocalizations.of(context)
        .formatMonthYear(DateTime(index ~/ 12, index % 12 + 1));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.calendarPreviousMonth,
            icon: const Icon(Icons.chevron_left),
            onPressed: onPrevious,
          ),
          Expanded(
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium!.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.calendarNextMonth,
            icon: const Icon(Icons.chevron_right),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// One month: what could not be read, the grid and its legend. A month
/// whose journal read failed shows the failure, never an empty grid.
class _MonthPage extends ConsumerWidget {
  const new({
    required this.year,
    required this.month,
    required this.today,
    required this.intensity,
    required this.filter,
    required this.onClearFilter,
    required this.onOpenDay,
  });

  final int year;
  final int month;
  final DateTime today;
  final bool intensity;
  final CalendarFilter filter;
  final VoidCallback onClearFilter;
  final void Function(CalendarDay day) onOpenDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firstWeekday = firstWeekdayOf(context, ref);
    final source = ref.watch(calendarSourceProvider);
    Widget failure() => _ReadFailure(
      timeZonesMissing: !tz.timeZoneDatabase.isInitialized,
      onRetry: () => retryCalendarReads(ref),
    );
    if (source.hasError) return failure();
    final data = source.value;
    if (data == null) {
      return Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.calendarLoading),
      );
    }
    final CalendarMonth monthData;
    try {
      monthData = ref.watch(
        calendarMonthGridProvider(
          year: year,
          month: month,
          firstWeekday: firstWeekday,
          filter: filter,
        ),
      );
    } on Object {
      // The time zone database missing, for example.
      return failure();
    }
    final customNames = ref.watch(calendarCustomNamesProvider);
    final colors = ref.watch(substanceColorsProvider).value ?? const {};
    final names = customNames.value?.byId ?? const <String, String>{};
    final namesIncomplete =
        customNames.hasError || customNames.value?.isComplete == false;
    String name(String s) => substanceName(l10n, names, s);
    final skipped = data.problems.whereType<SkippedRow>().length;
    final readAsUtc = data.problems.whereType<ZoneReadAsUtc>().length;
    final isFiltered = filter != CalendarFilter();
    final isEmpty = !monthData.days.any(
      (d) => d.isInMonth && d.experiences.isNotEmpty,
    );
    return ListView(
      // A narrow side padding leaves each of the seven columns 50 dp on a
      // 360 dp phone (docs/adr/0032-calendar-screen.md, Tap targets).
      // Room for the "+" button under the last week and the notes.
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 88),
      children: [
        if (skipped > 0) _Notice(l10n.calendarSkippedRows(skipped)),
        if (readAsUtc > 0) _Notice(l10n.calendarZonesReadAsUtc(readAsUtc)),
        if (monthData.unresolvedZones.isNotEmpty)
          _Notice(l10n.calendarUnknownZones),
        if (data.durationsUnavailable)
          _Notice(l10n.calendarDurationsUnavailable),
        if (namesIncomplete) _Notice(l10n.calendarNamesUnavailable),
        if (isFiltered)
          _Notice(
            l10n.calendarFilterActive,
            action: TextButton(
              onPressed: onClearFilter,
              child: Text(l10n.calendarClearFilter),
            ),
          ),
        const SizedBox(height: 8),
        CalendarWeekdays(firstWeekday: firstWeekday),
        const SizedBox(height: 4),
        CalendarGrid(
          month: monthData,
          today: today,
          intensity: intensity,
          names: name,
          colors: colors,
          onOpenDay: onOpenDay,
        ),
        if (isEmpty)
          _Legend(
            isFiltered
                ? l10n.calendarEmptyMonthFiltered
                : skipped > 0
                ? l10n.calendarEmptyMonthWithProblems
                : l10n.calendarEmptyMonth,
          ),
        _Legend(
          intensity ? l10n.calendarLegendIntensity : l10n.calendarLegendDots,
        ),
        if (!intensity)
          _FamilyLegend(
            substances: {
              for (final day in monthData.days)
                if (day.isInMonth) ...day.substances,
            },
            colors: colors,
          ),
        _Legend(
          l10n.calendarLegendContinuation,
          icon: Icons.subdirectory_arrow_right,
        ),
        _Legend(l10n.calendarLegendUnknownZone, icon: Icons.help_outline),
      ],
    );
  }
}

class _ReadFailure extends StatelessWidget {
  const new({required this.timeZonesMissing, required this.onRetry});

  /// Whether the time zone database is missing, which no retry fixes.
  final bool timeZonesMissing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.error_outline, color: theme.colorScheme.error),
        const SizedBox(height: 8),
        Text(
          timeZonesMissing
              ? l10n.calendarTimeZonesMissing
              : l10n.calendarReadError,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge!.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        if (!timeZonesMissing) ...[
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: onRetry,
              child: Text(l10n.calendarRetry),
            ),
          ),
        ],
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const new(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: scheme.onSurface),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            if (action case final action?)
              Align(alignment: AlignmentDirectional.centerEnd, child: action),
          ],
        ),
      ),
    );
  }
}

/// The color families of the [substances] of a month, by name. One whose color
/// is not of its own family (the user's choice, or a file's) is not in it: the
/// legend would say another class than the dataset.
class _FamilyLegend extends ConsumerWidget {
  const new({required this.substances, required this.colors});

  final Set<String> substances;
  final Map<String, int> colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(substanceCatalogProvider).value;
    if (catalog == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final shown = {
      for (final substance in substances)
        if (colors[substance] case final argb?)
          if (SubstanceColor.of(argb) case final color?
              when color.family == catalog.familyOf(substance))
            color,
    };
    if (shown.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final family in SubstanceFamily.values)
            if (family.colors.where(shown.contains).toList() case final colors
                when colors.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final color in colors) ...[
                    SubstanceDot(color.argb),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      substanceFamilyName(l10n, family),
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const new(this.text, {this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            ExcludeSemantics(child: Icon(icon, size: 18, color: color)),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium!.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
