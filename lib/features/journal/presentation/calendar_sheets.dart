// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/features/journal/presentation/experience_sections.dart'
    show doseText;
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The detail of one day, in a bottom sheet: each experience active that
/// day, whether it started earlier, and its ingestions with their local time
/// in the zone they were logged in (UC-07).
class CalendarDaySheet extends ConsumerWidget {
  /// Creates the sheet.
  const new({
    required this.day,
    required this.filter,
    required this.onOpenExperience,
    super.key,
  });

  /// The day.
  final CalendarDay day;

  /// The filter of the calendar.
  final CalendarFilter filter;

  /// Opens the experience with this identifier, once the sheet is closed.
  final ValueChanged<String> onOpenExperience;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sourceState = ref.watch(calendarSourceProvider);
    final experiencesState = ref.watch(calendarExperiencesProvider);
    final experiences = experiencesState.value?.byId ?? const {};
    final titlesIncomplete =
        experiencesState.hasError ||
        experiencesState.value?.isComplete == false;
    final customNames =
        ref.watch(calendarCustomNamesProvider).value?.byId ?? const {};
    final colors = ref.watch(substanceColorsProvider).value ?? {};
    final unitsState = ref.watch(customUnitsProvider);
    final unitNames = {
      for (final u in unitsState.value?.items ?? const <CustomUnit>[])
        u.id: u.name,
    };
    final isFiltered = filter != CalendarFilter();
    final note = theme.textTheme.bodyMedium!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Semantics(
          header: true,
          child: Text(
            fullDate(context, day.date),
            style: theme.textTheme.titleLarge!.copyWith(
              color: scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (day.hasUnresolvedZone) ...[
          Text(l10n.calendarDayZoneUnknown, style: note),
          const SizedBox(height: 8),
        ],
        ...switch (sourceState) {
          // A failed read is never "nothing logged".
          _ when sourceState.hasError => [
            Text(
              l10n.calendarReadErrorDay,
              style: theme.textTheme.bodyLarge!.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                onPressed: () => retryCalendarReads(ref),
                child: Text(l10n.calendarRetry),
              ),
            ),
          ],
          // Until the units are read, no dose in one can be named.
          AsyncValue(value: final source?)
              when unitsState.hasValue || unitsState.hasError =>
            [
              if (titlesIncomplete) ...[
                Text(l10n.calendarTitlesUnavailable, style: note),
                const SizedBox(height: 8),
              ],
              if (day.experiences.isEmpty)
                Text(
                  isFiltered
                      ? l10n.calendarSheetNothingFiltered
                      : l10n.calendarSheetNothing,
                  style: theme.textTheme.bodyLarge!.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              for (final entry in day.experiences)
                _ExperienceCard(
                  day: day.date,
                  title: switch (experiences[entry.experienceId]) {
                    final e? when e.title.trim().isNotEmpty => e.title.trim(),
                    _? => l10n.calendarUntitledExperience,
                    null => l10n.calendarTitleUnavailable,
                  },
                  // Nothing to open when its row cannot be read.
                  onOpen: experiences.containsKey(entry.experienceId)
                      ? () {
                          Navigator.of(context).pop();
                          onOpenExperience(entry.experienceId);
                        }
                      : null,
                  isContinuation: entry.isContinuation,
                  isFiltered: isFiltered,
                  ingestions: [
                    for (final i in source.ingestions)
                      if (i.experienceId == entry.experienceId &&
                          !i.isPlanned &&
                          filter.shows(i))
                        i,
                  ],
                  zoneUnreadable: source.zoneUnreadable,
                  companions: source.companions,
                  name: (ref) => substanceName(l10n, customNames, ref),
                  unitNames: unitNames,
                  colors: colors,
                ),
            ],
          _ => [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: l10n.calendarLoading,
                ),
              ),
            ),
          ],
        },
      ],
    );
  }
}

class _ExperienceCard extends StatelessWidget {
  const new({
    required this.day,
    required this.title,
    required this.onOpen,
    required this.isContinuation,
    required this.isFiltered,
    required this.ingestions,
    required this.zoneUnreadable,
    required this.companions,
    required this.name,
    required this.unitNames,
    required this.colors,
  });

  /// The journal's companions, whose spelling each consumer is shown with
  /// (docs/adr/0038-consumer-names.md).
  final List<String> companions;

  final DateTime day;
  final String title;
  final VoidCallback? onOpen;
  final bool isContinuation;
  final bool isFiltered;
  final List<Ingestion> ingestions;
  final Set<String> zoneUnreadable;
  final String Function(String) name;

  /// The names of the custom units, by id.
  final Map<String, String> unitNames;
  final Map<String, int> colors;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final secondary = theme.textTheme.bodyMedium!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                title.isEmpty ? l10n.calendarUntitledExperience : title,
                style: theme.textTheme.titleMedium!.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (isContinuation)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.subdirectory_arrow_right,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        isFiltered
                            ? l10n.calendarContinuesFiltered
                            : l10n.calendarContinues,
                        style: secondary,
                      ),
                    ),
                  ],
                ),
              ),
            for (final ingestion in ingestions)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5, right: 8),
                      child: SubstanceDot(colors[ingestion.substanceRef]),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name(ingestion.substanceRef),
                            style: theme.textTheme.bodyLarge!.copyWith(
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            doseText(
                              l10n,
                              ingestion,
                              unitNames[ingestion.customUnitId],
                            ),
                            style: FigureStyles.tabular(secondary),
                          ),
                          Text(
                            loggedTime(
                              context,
                              ingestion,
                              ingestion.startAt,
                              day,
                              zoneUnreadable: zoneUnreadable.contains(
                                ingestion.id,
                              ),
                            ),
                            style: FigureStyles.tabular(secondary),
                          ),
                          if (journalSpelling(
                                companions,
                                ingestion.consumerName,
                              )
                              case final consumer?)
                            Text(
                              l10n.calendarTakenBy(consumer),
                              style: secondary,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (onOpen != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: onOpen,
                  child: Text(
                    l10n.calendarOpenExperience,
                    semanticsLabel: l10n.calendarOpenExperienceHint(title),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The substance and consumer filters, in a bottom sheet. Each change is
/// applied at once through [onChanged]; a group with nothing selected shows
/// everything in it.
class CalendarFilterSheet extends StatefulWidget {
  /// Creates the sheet.
  const new({
    required this.substances,
    required this.companions,
    required this.filter,
    required this.name,
    required this.onChanged,
    super.key,
  });

  /// The substances in the journal, by reference.
  final List<String> substances;

  /// The companions in the journal.
  final List<String> companions;

  /// The current filter.
  final CalendarFilter filter;

  /// The shown name of a substance reference.
  final String Function(String substanceRef) name;

  /// Applies a new filter.
  final ValueChanged<CalendarFilter> onChanged;

  @override
  State<CalendarFilterSheet> createState() => _CalendarFilterSheetState();
}

class _CalendarFilterSheetState extends State<CalendarFilterSheet> {
  late Set<String> _substances = {...?widget.filter.substances};
  late Set<String?> _consumers = {...?widget.filter.consumers};

  void _apply() => widget.onChanged(
    CalendarFilter(
      substances: _substances.isEmpty ? null : _substances,
      consumers: _consumers.isEmpty ? null : _consumers,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleMedium!.copyWith(color: scheme.onSurface),
        ),
      ),
    );
    final named = [
      for (final s in widget.substances) (ref: s, name: widget.name(s)),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.calendarFilterTitle,
            style: theme.textTheme.titleLarge!.copyWith(
              color: scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.calendarFilterHint,
          style: theme.textTheme.bodyMedium!.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        heading(l10n.calendarFilterSubstances),
        if (named.isEmpty)
          Text(
            l10n.calendarFilterNothing,
            style: theme.textTheme.bodyMedium!.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in named)
              FilterChip(
                label: Text(s.name),
                selected: _substances.contains(s.ref),
                onSelected: (on) {
                  setState(() {
                    on ? _substances.add(s.ref) : _substances.remove(s.ref);
                  });
                  _apply();
                },
              ),
          ],
        ),
        heading(l10n.calendarFilterConsumers),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final String? c in [null, ...widget.companions])
              FilterChip(
                label: Text(c ?? l10n.calendarFilterMe),
                selected: _consumers.contains(c),
                onSelected: (on) {
                  setState(() {
                    on ? _consumers.add(c) : _consumers.remove(c);
                  });
                  _apply();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(
              onPressed: () {
                setState(() {
                  _substances = {};
                  _consumers = {};
                });
                _apply();
              },
              child: Text(l10n.calendarClearFilter),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.calendarFilterDone),
            ),
          ],
        ),
      ],
    );
  }
}
