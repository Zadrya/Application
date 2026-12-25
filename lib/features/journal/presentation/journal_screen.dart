// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/features/journal/application/journal_list_providers.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The root screen of the Journal tab: the experiences, favorites pinned on
/// top and then newest first, with a search, the "+" button that logs an
/// ingestion (UC-02) and a button that opens the calendar (UC-07)
/// (docs/SPEC.md, Journal; docs/adr/0035-journal-list.md).
class JournalScreen extends ConsumerStatefulWidget {
  /// Creates the screen; [onLog] opens the logging form, [onOpenCalendar]
  /// the calendar and [onOpenExperience] an experience by id. Without
  /// [onOpenExperience] the cards are not tappable.
  const new({
    required this.onLog,
    required this.onOpenCalendar,
    this.onOpenExperience,
    this.notice,
    super.key,
  });

  /// Opens the form that logs an ingestion.
  final VoidCallback onLog;

  /// Opens the calendar.
  final VoidCallback onOpenCalendar;

  /// Opens the experience with this id.
  final ValueChanged<String>? onOpenExperience;

  /// Shown under the first experience, except during a search: above it, it
  /// would hide the dose just logged on a small screen. That is the first one
  /// unless a favorite is pinned above it.
  final Widget? notice;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  final TextEditingController _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final source = ref.watch(journalListSourceProvider);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.journalTab)),
        actions: [
          IconButton(
            tooltip: l10n.calendarOpen,
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: widget.onOpenCalendar,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.logIngestionTitle,
        onPressed: widget.onLog,
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        // The error first: in Riverpod 3 an error after data keeps the old
        // value, and an outdated list must not hide a failed read.
        child: switch (source) {
          AsyncValue(hasError: true) => _ReadFailure(
            onRetry: () => retryJournalListReads(ref),
          ),
          AsyncValue(value: final source?) => _List(
            source: source,
            query: _query,
            onOpenExperience: widget.onOpenExperience,
            notice: widget.notice,
            onRetryNames: () => retryCustomSubstanceNames(ref),
          ),
          _ => Center(
            child: CircularProgressIndicator(
              semanticsLabel: l10n.journalListLoading,
            ),
          ),
        },
      ),
    );
  }
}

class _List extends StatelessWidget {
  const new({
    required this.source,
    required this.query,
    required this.onOpenExperience,
    required this.onRetryNames,
    required this.notice,
  });

  final JournalListSource source;
  final TextEditingController query;
  final ValueChanged<String>? onOpenExperience;

  /// Reads the custom substances again.
  final VoidCallback onRetryNames;
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final index = source.index;
    if (index.entries.isEmpty && source.unreadable == 0) {
      return _Message(l10n.journalListEmpty);
    }
    final results = index.search(query.text);
    final searching = journalSearchTerms(query.text).isNotEmpty;
    final header = <Widget>[
      _SearchField(query: query),
      if (source.unreadable > 0)
        _Notice(l10n.journalListSkippedRows(source.unreadable)),
      if (source.aliasesUnavailable)
        _Notice(l10n.journalListAliasesUnavailable),
      if (source.namesUnavailable)
        _Notice(l10n.journalListNamesUnavailable, onRetry: onRetryNames),
      if (searching)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              results.isEmpty
                  ? (source.unreadable > 0
                        ? l10n.journalListNoResultsWithProblems
                        : l10n.journalListNoResults)
                  : l10n.journalListResults(results.length),
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      if (!searching && results.isEmpty) ...[
        ?notice,
        _Message(l10n.journalListNothingReadable),
      ],
    ];
    Widget card(int i) => _ExperienceCard(
      entry: results[i],
      source: source,
      onOpen: onOpenExperience,
    );
    final top = [
      ...header,
      if (results.isNotEmpty) ...[card(0), if (!searching) ?notice],
    ];
    final rest = results.isEmpty ? 0 : results.length - 1;
    return ListView.builder(
      // Room for the "+" button under the last card.
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
      itemCount: top.length + rest,
      itemBuilder: (context, i) =>
          i < top.length ? top[i] : card(i - top.length + 1),
    );
  }
}

class _SearchField extends StatelessWidget {
  const new({required this.query});

  final TextEditingController query;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextField(
      controller: query,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: l10n.journalListSearch,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: query.text.isEmpty
            ? null
            : IconButton(
                tooltip: l10n.journalListClearSearch,
                icon: const Icon(Icons.clear),
                onPressed: query.clear,
              ),
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class _ExperienceCard extends StatelessWidget {
  const new({required this.entry, required this.source, required this.onOpen});

  final JournalEntry entry;
  final JournalListSource source;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final experience = entry.experience;
    final title = experience.title.trim().isEmpty
        ? l10n.calendarUntitledExperience
        : experience.title;
    final names = [
      for (final ref in entry.substances)
        if (substanceName(l10n, source.customNames, ref) case final name)
          if (entry.plannedOnly.contains(ref))
            l10n.journalListPlannedSubstance(name)
          else
            name,
    ];
    final secondary = theme.textTheme.bodyMedium!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final open = onOpen;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: InkWell(
          onTap: open == null ? null : () => open(experience.id),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleMedium!.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (experience.isFavorite) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.star,
                          color: scheme.primary,
                          semanticLabel: l10n.journalListFavorite,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _when(context, entry, source.zoneUnreadable),
                    style: FigureStyles.tabular(secondary),
                  ),
                  if (names.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      names.join(', '),
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                  if (entry.plannedCount > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            Icons.schedule,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            l10n.journalListPlannedDoses(entry.plannedCount),
                            style: secondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The date and time of [entry]'s first ingestion taken, in the zone it was
/// logged in and with that zone; in UTC marked as such when the zone could
/// not be read or is not known (docs/adr/0035-journal-list.md, Cards).
String _when(
  BuildContext context,
  JournalEntry entry,
  Set<String> zoneUnreadable,
) {
  final l10n = AppLocalizations.of(context);
  final first = entry.first;
  if (first == null) return l10n.journalListNoReadableDoses;
  final location =
      !zoneUnreadable.contains(first.id) && tz.timeZoneDatabase.isInitialized
      ? tz.timeZoneDatabase.locations[first.zoneId]
      : null;
  final local = location == null
      ? first.startAt
      : tz.TZDateTime.from(first.startAt, location);
  final date = DateFormat.yMMMEd(
    Localizations.localeOf(context).toLanguageTag(),
  ).format(local);
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: local.hour, minute: local.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final when = l10n.calendarDateAndTime(date, time);
  return location == null
      ? l10n.calendarTimeZoneUnknown(when)
      : l10n.calendarTimeInZone(when, first.zoneId);
}

class _Message extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge!.copyWith(
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _ReadFailure extends StatelessWidget {
  const new({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ExcludeSemantics(
          child: Icon(Icons.error_outline, color: theme.colorScheme.error),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.journalListReadError,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge!.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton(
            onPressed: onRetry,
            child: Text(l10n.calendarRetry),
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const new(this.text, {this.onRetry});

  final String text;

  /// Tries the read again, from a button under the text; none when null.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.info_outline, color: scheme.onSurface),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  if (onRetry case final retry?)
                    TextButton(
                      onPressed: retry,
                      child: Text(AppLocalizations.of(context).calendarRetry),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
