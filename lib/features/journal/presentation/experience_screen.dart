// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/widgets/leave_own_route.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/experience_zone.dart';
import 'package:zadrya/features/journal/presentation/experience_body.dart';
import 'package:zadrya/features/journal/presentation/system_clock_zone.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// The experience screen (UC-03, docs/adr/0034-experience-screen.md): reads
/// the experience, its ingestions, ratings and timed notes, and shows them,
/// or why it cannot. It closes after its last ingestion deleted the
/// experience.
class ExperienceScreen extends ConsumerStatefulWidget {
  /// Creates the screen of the experience [experienceId].
  const new({required this.experienceId, super.key});

  /// The experience shown.
  final String experienceId;

  @override
  ConsumerState<ExperienceScreen> createState() => _ExperienceScreenState();
}

// It leaves here and not in ExperienceBody, which goes as soon as the
// experience is gone from the journal.
class _ExperienceScreenState extends ConsumerState<ExperienceScreen>
    with LeaveOwnRoute<ExperienceScreen> {
  @override
  Widget build(BuildContext context) {
    final experienceId = widget.experienceId;
    final l10n = AppLocalizations.of(context);
    final experience = ref.watch(experienceProvider(experienceId));
    final ingestions = ref.watch(experienceIngestionsProvider(experienceId));
    final ratings = ref.watch(experienceRatingsProvider(experienceId));
    final notes = ref.watch(experienceTimedNotesProvider(experienceId));
    final device = ref.watch(currentDeviceZoneProvider);
    final dataset = ref.watch(activeDatasetProvider);
    // Waited for, so that a dose never says that its custom unit was not
    // found before the units are read; the body says when they cannot be.
    final customUnits = ref.watch(customUnitsProvider);
    final reads = [experience, ingestions, ratings, notes];

    Widget message(String text, {bool isError = false}) => Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.experienceTitle)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [ExperienceNotice(text: text, isError: isError)],
        ),
      ),
    );

    // Nothing is shown rather than part of the experience.
    if (reads.any((read) => read.hasError)) {
      return message(l10n.experienceReadFailed, isError: true);
    }
    final experienceRead = experience.value;
    final ingestionsRead = ingestions.value;
    final ratingsRead = ratings.value;
    final notesRead = notes.value;
    if (experienceRead == null ||
        ingestionsRead == null ||
        ratingsRead == null ||
        notesRead == null ||
        (customUnits.value == null && !customUnits.hasError) ||
        (device.value == null && !device.hasError)) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.experienceTitle)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final problems = [
      ...experienceRead.problems,
      ...ingestionsRead.problems,
      ...ratingsRead.problems,
      ...notesRead.problems,
    ];
    final found = experienceRead.items.firstOrNull;
    if (found == null) {
      return Scaffold(
        appBar: AppBar(
          title: Semantics(header: true, child: Text(l10n.experienceTitle)),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ExperienceNotice(text: l10n.experienceNotFound),
              if (problems.isNotEmpty)
                ExperienceNotice(
                  text: l10n.experienceReadProblems(problems.length),
                ),
            ],
          ),
        ),
      );
    }

    final unknownZones = {
      for (final problem in ingestionsRead.problems)
        if (problem is ZoneReadAsUtc) problem.rowId,
    };
    // A zone read before an error is stale, and a fallback zone is not the
    // device's: neither is used.
    final deviceZone = device.hasError ? null : device.value;
    final now = ref.watch(clockProvider).now();
    final zone = _displayZone(
      experienceZoneId(ingestionsRead.items, unknownZones: unknownZones),
      deviceZone == null || deviceZone.isFallback ? null : deviceZone.id,
      [
        now,
        for (final ingestion in ingestionsRead.items) ...[
          ingestion.startAt,
          ?ingestion.endAt,
        ],
        for (final rating in ratingsRead.items) rating.at,
        for (final note in notesRead.items) note.at,
      ],
      now,
    );
    return ExperienceBody(
      experience: found,
      ingestions: ingestionsRead.items,
      ratings: ratingsRead.items,
      notes: notesRead.items,
      problemCount: problems.length,
      unknownZones: unknownZones,
      uneditable: {
        for (final problem in ingestionsRead.problems)
          if (problem is ZoneReadAsUtc || problem is DeviationDropped)
            problem.rowId,
      },
      zone: zone.location,
      zoneSource: zone.source,
      dataset: dataset.value,
      datasetFailed: dataset.hasError,
      onLeave: leaveOwnRoute,
    );
  }
}

/// The zone of the experience's clock times, or the device's, or the
/// system's local time over [instants], said so: a fallback device zone is
/// not the device's zone, and UTC is never shown as a fact
/// (docs/adr/0034-experience-screen.md, Zones).
({tz.Location location, ZoneSource source}) _displayZone(
  String? experienceZone,
  String? deviceZone,
  List<DateTime> instants,
  DateTime now,
) {
  if (experienceZone != null) {
    return (
      location: tz.getLocation(experienceZone),
      source: ZoneSource.experience,
    );
  }
  if (deviceZone != null &&
      tz.timeZoneDatabase.locations.containsKey(deviceZone)) {
    return (location: tz.getLocation(deviceZone), source: ZoneSource.device);
  }
  return (
    location: cachedSystemClockZone(
      instants,
      name: now.toLocal().timeZoneName,
      now: now,
    ),
    source: ZoneSource.system,
  );
}

/// A notice: information, or an error, with an icon so that it never
/// depends on color alone.
class ExperienceNotice extends StatelessWidget {
  /// Creates the notice.
  const new({required this.text, this.isError = false, super.key});

  /// What it says.
  final String text;

  /// Whether it reports a failure.
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.info_outline,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium!.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
