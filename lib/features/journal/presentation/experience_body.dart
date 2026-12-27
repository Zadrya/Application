// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/logging_inputs.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_series.dart';
import 'package:zadrya/features/journal/domain/timeline/timeline_ticks.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';
import 'package:zadrya/features/journal/presentation/experience_actions.dart';
import 'package:zadrya/features/journal/presentation/experience_dialogs.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/experience_sections.dart';
import 'package:zadrya/features/journal/presentation/timeline/experience_timeline.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart'
    hide TimelineTimeMode;
import 'package:zadrya/features/settings/application/settings_providers.dart'
    as settings
    show TimelineTimeMode;
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Where the zone of the clock times comes from.
enum ZoneSource {
  /// An ingestion of the experience.
  experience,

  /// The device, because no ingestion has a zone that can be read.
  device,

  /// The system's local time at its current offset, because neither the
  /// experience nor the device has a known zone.
  system,
}

/// The experience once read: header, timeline, ingestions, dose totals,
/// ratings and timed notes, each editable with a 5 s undo.
class ExperienceBody extends ConsumerStatefulWidget {
  /// Creates the body.
  const new({
    required this.experience,
    required this.ingestions,
    required this.ratings,
    required this.notes,
    required this.problemCount,
    required this.unknownZones,
    required this.uneditable,
    required this.zone,
    required this.zoneSource,
    required this.dataset,
    required this.datasetFailed,
    required this.onLeave,
    super.key,
  });

  /// The experience.
  final Experience experience;

  /// Its readable ingestions, oldest first.
  final List<Ingestion> ingestions;

  /// Its readable ratings, in time order.
  final List<ShulginRating> ratings;

  /// Its readable timed notes, in time order.
  final List<TimedNote> notes;

  /// How many rows were skipped or changed while reading.
  final int problemCount;

  /// The ingestions whose stored zone could not be read.
  final Set<String> unknownZones;

  /// The ingestions that were not read exactly as stored: editing them
  /// would write the changed value, so they can only be deleted.
  final Set<String> uneditable;

  /// The zone of the clock times.
  final tz.Location zone;

  /// Where [zone] comes from.
  final ZoneSource zoneSource;

  /// The catalog, null until read or when it failed.
  final SubstanceDataset? dataset;

  /// Whether reading the catalog failed.
  final bool datasetFailed;

  /// Leaves the screen.
  final VoidCallback onLeave;

  @override
  ConsumerState<ExperienceBody> createState() => _ExperienceBodyState();
}

class _ExperienceBodyState extends ConsumerState<ExperienceBody>
    with ExperienceActions {
  List<TimelineSeries>? _series;
  Object? _seriesOf;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // No clock ticks while the app is in the background.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(currentTimeProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Keeps the time mode of every timeline.
  Future<void> _keepTimeMode(TimelineTimeMode mode) async {
    final messenger = ScaffoldMessenger.of(context);
    final failure = AppLocalizations.of(context).timelineModeNotKept;
    try {
      await ref
          .read(settingsRepositoryProvider)
          .write(
            SettingKey.timelineTimeMode,
            settings.TimelineTimeMode.values.byName(mode.name),
          );
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }

  @override
  Experience get experience => widget.experience;

  @override
  tz.Location get zone => widget.zone;

  @override
  VoidCallback get onLeave => widget.onLeave;

  /// The timeline series, built again only when the ingestions, the
  /// catalog or the custom units and substances change
  /// (docs/adr/0031-timeline-painter.md). A dose in a custom unit is read
  /// through its dose per unit in the substance's base unit, and stays
  /// unknown when either cannot be read.
  List<TimelineSeries> _seriesFor(
    SubstanceDataset dataset,
    List<CustomUnit> units,
    List<CustomSubstance> custom,
  ) {
    final key = (widget.ingestions, dataset, units, custom);
    if (_series == null || _seriesOf != key) {
      _seriesOf = key;
      Substance? catalogEntry(String name) =>
          dataset.substances.where((s) => s.name == name).firstOrNull;
      _series = buildTimelineSeries(
        widget.ingestions,
        (substance, route) {
          if (route is! DatasetRoute) return null;
          for (final roa in catalogEntry(substance)?.roas ?? const <Roa>[]) {
            if (roa.route == route.route) return roa;
          }
          return null;
        },
        customUnits: {for (final unit in units) unit.id: unit},
        baseUnitOf: (substance) => customUnitBaseUnit(
          customSubstanceUnits: custom
              .where((s) => s.id == substance)
              .firstOrNull
              ?.units,
          catalogDoseUnits: [
            for (final roa in catalogEntry(substance)?.roas ?? const <Roa>[])
              ?roa.dose?.units,
          ],
        ),
      );
    }
    return _series!;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final customRead = ref.watch(customSubstancesProvider);
    final unitsRead = ref.watch(customUnitsProvider);
    // Read here so that "Mark as taken" finds the journal for its
    // interaction check.
    ref.watch(allIngestionsProvider);
    // A failed or partial read is said, so that a custom substance's
    // identifier or a dose's base unit is never shown without a reason.
    final customProblems =
        customRead.hasError ||
        unitsRead.hasError ||
        (customRead.value?.problems.isNotEmpty ?? false) ||
        (unitsRead.value?.problems.isNotEmpty ?? false);
    final custom = customRead.hasError
        ? const <CustomSubstance>[]
        : customRead.value?.items ?? const <CustomSubstance>[];
    final units = unitsRead.hasError
        ? const <CustomUnit>[]
        : unitsRead.value?.items ?? const <CustomUnit>[];
    // The journal's spelling of each companion; while it cannot be read,
    // the totals spell each person as most of this experience's rows do.
    final companionsRead = ref.watch(companionNamesProvider);
    final companions = companionsRead.hasError
        ? const <String>[]
        : companionsRead.value ?? const <String>[];
    final names = {for (final s in custom) s.id: s.name};
    // A custom substance that cannot be named is never shown by its raw
    // identifier.
    String nameOf(String ref) => substanceName(l10n, names, ref);
    final unitNames = {for (final u in units) u.id: u.name};
    final colors = ref.watch(substanceColorsProvider).value ?? const {};
    // The tick only builds again. The clock is read at every build, so that a
    // dose just taken is never after now.
    ref.watch(currentTimeProvider);
    final now = ref.watch(clockProvider).now();
    // A choice that cannot be read shows clock times.
    final timeModeRead = ref.watch(timelineTimeModeSettingProvider);
    final dataset = widget.dataset;
    final e = widget.experience;
    final title = e.title.trim().isEmpty ? l10n.experienceUntitled : e.title;

    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.experienceTitle)),
        actions: [
          IconButton(
            tooltip: e.isFavorite
                ? l10n.experienceFavoriteRemove
                : l10n.experienceFavoriteAdd,
            isSelected: e.isFavorite,
            icon: const Icon(Icons.star_border),
            selectedIcon: const Icon(Icons.star),
            onPressed: toggleFavorite,
          ),
          PopupMenuButton<VoidCallback>(
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: deleteWholeExperience,
                child: Text(l10n.experienceDeleteWhole),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.headlineSmall),
            ),
            if (e.isFavorite)
              Row(
                children: [
                  const Icon(Icons.star, size: 18),
                  const SizedBox(width: 4),
                  Text(l10n.experienceFavorite),
                ],
              ),
            if (e.locationText.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.place_outlined,
                      semanticLabel: l10n.experienceLocationLabel,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(e.locationText)),
                  ],
                ),
              ),
            if (e.notes.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(e.notes),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.experienceEditDetails),
                onPressed: editDetails,
              ),
            ),
            if (widget.problemCount > 0)
              ExperienceNotice(
                text: l10n.experienceReadProblems(widget.problemCount),
              ),
            if (customProblems)
              ExperienceNotice(text: l10n.experienceCustomReadProblems),
            switch (widget.zoneSource) {
              ZoneSource.experience => const SizedBox.shrink(),
              ZoneSource.device => ExperienceNotice(
                text: l10n.experienceZoneDevice(widget.zone.name),
              ),
              ZoneSource.system => ExperienceNotice(
                text: l10n.experienceZoneSystem(widget.zone.name),
              ),
            },
            if (widget.datasetFailed)
              ExperienceNotice(text: l10n.logDatasetUnavailable, isError: true)
            else if (dataset == null ||
                !timeModeRead.hasValue && !timeModeRead.hasError)
              const Center(child: CircularProgressIndicator())
            else if (widget.ingestions.isNotEmpty)
              ExperienceTimeline(
                series: _seriesFor(dataset, units, custom),
                now: now,
                zone: widget.zone,
                notes: widget.notes,
                colors: colors,
                nameOf: nameOf,
                consumerNameOf: (name) =>
                    journalSpelling(companions, name) ?? name,
                initialMode: TimelineTimeMode.values.byName(
                  (timeModeRead.value?.value ?? settings.TimelineTimeMode.clock)
                      .name,
                ),
                onModeChanged: _keepTimeMode,
              ),
            ExperienceSection(title: l10n.experienceIngestionsTitle),
            for (final ingestion in widget.ingestions)
              IngestionTile(
                ingestion: ingestion,
                name: nameOf(ingestion.substanceRef),
                customUnitName: unitNames[ingestion.customUnitId],
                zone: widget.zone,
                zoneKnown: !widget.unknownZones.contains(ingestion.id),
                editable: !widget.uneditable.contains(ingestion.id),
                onEdit: () => editIngestion(ingestion),
                onDelete: () => deleteIngestion(ingestion),
                onMarkTaken: () => markIngestionTaken(ingestion),
                companions: companions,
              ),
            if (widget.ingestions.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  icon: const Icon(Icons.more_time),
                  label: Text(l10n.redosePlanAction),
                  onPressed: () =>
                      planRedose(widget.ingestions, nameOf, companions),
                ),
              ),
            ExperienceSection(title: l10n.experienceTotalsTitle),
            DoseTotalsView(
              ingestions: widget.ingestions,
              nameOf: nameOf,
              unitNames: unitNames,
              companions: companions,
            ),
            ExperienceSection(title: l10n.experienceRatingsTitle),
            if (widget.ratings.isEmpty) Text(l10n.experienceNoRatings),
            for (final rating in widget.ratings)
              ItemTile(
                title: ratingLabel(l10n, rating.option),
                time: rating.at,
                zone: widget.zone,
                onEdit: () => editRating(rating),
                onDelete: () => deleteRating(rating),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(l10n.experienceAddRating),
                onPressed: addRating,
              ),
            ),
            ExperienceSection(title: l10n.experienceTimedNotesTitle),
            if (widget.notes.isEmpty) Text(l10n.experienceNoTimedNotes),
            for (final note in widget.notes)
              ItemTile(
                title: note.text,
                time: note.at,
                zone: widget.zone,
                noteColor: noteColorOn(theme.colorScheme, note),
                detail: note.showInTimeline ? null : l10n.experienceNoteHidden,
                onEdit: () => editNote(note),
                onDelete: () => deleteNote(note),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(l10n.experienceAddTimedNote),
                onPressed: addNote,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
