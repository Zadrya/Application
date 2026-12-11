// SPDX-License-Identifier: GPL-3.0-or-later

/// Mapping between the rows of schema v1 and the journal value types, with
/// the reading rules of ADR 0014 ("Reading rows the types refuse") and the
/// problems of docs/adr/0026-journal-data-layer.md ("Reads").
library;

import 'package:drift/drift.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/domain/time_zone_id.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

/// The instant stored as [millis], UTC milliseconds since the epoch.
DateTime instantOf(int millis) =>
    DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);

/// Builds the value of one row, turning a refusal of the value types (an
/// [ArgumentError], or a [RangeError] for an instant out of range) into a
/// skipped row: a stored row never crashes a read.
MappedRow<T> _build<T>(
  JournalTable table,
  String rowId,
  List<String?> identifiers,
  T Function() build, [
  List<ReadProblem> problems = const [],
]) {
  if (_hasInvalidIdentifier(identifiers)) {
    return MappedRow(null, [
      SkippedRow(table, rowId, SkipReason.invalidIdentifier),
    ]);
  }
  try {
    return MappedRow(build(), problems);
    // The value types refuse with an ArgumentError by contract (ADR 0014);
    // here it means a stored row to skip, not a bug.
    // ignore: avoid_catching_errors
  } on ArgumentError {
    return MappedRow(null, [SkippedRow(table, rowId, SkipReason.invalidValue)]);
  }
}

/// Identifiers are never lowercased on read: a row whose identifier is not
/// canonical is skipped (ADR 0014).
bool _hasInvalidIdentifier(List<String?> identifiers) =>
    identifiers.any((id) => id != null && !UuidV7.pattern.hasMatch(id));

String? _blankAsNull(String? value) =>
    value == null || value.trim().isEmpty ? null : value;

/// The route stored as [stored]: a dataset route when its trimmed and
/// lowercased text names one, otherwise a custom route kept as stored.
IngestionRoute routeOf(String stored) {
  final folded = stored.trim().toLowerCase();
  for (final route in AdministrationRoute.values) {
    if (route.name == folded) return DatasetRoute(route);
  }
  return CustomRoute(stored);
}

/// The experience of [row].
MappedRow<Experience> experienceFromRow(ExperienceRow row) => _build(
  JournalTable.experience,
  row.id,
  [row.id],
  () => Experience(
    id: row.id,
    title: row.title,
    locationText: row.locationText,
    notes: row.notes,
    isFavorite: row.isFavorite,
    createdAt: instantOf(row.createdAt),
    sortAt: instantOf(row.sortAt),
  ),
);

/// The ingestion of [row], read with the rules of ADR 0014.
MappedRow<Ingestion> ingestionFromRow(IngestionRow row) {
  const table = JournalTable.ingestion;
  final ids = [row.id, row.experienceId, row.customUnitId];
  if (_hasInvalidIdentifier(ids)) {
    return MappedRow(null, [
      SkippedRow(table, row.id, SkipReason.invalidIdentifier),
    ]);
  }
  if (row.substanceRef.trim().isEmpty) {
    return MappedRow(null, [
      SkippedRow(table, row.id, SkipReason.blankSubstance),
    ]);
  }
  if (row.route.trim().isEmpty) {
    return MappedRow(null, [SkippedRow(table, row.id, SkipReason.blankRoute)]);
  }
  final problems = <ReadProblem>[];
  var zone = row.tz;
  if (!looksLikeIanaZone(zone)) {
    problems.add(ZoneReadAsUtc(row.id, zone));
    zone = 'UTC';
  }
  var deviation = row.estimateDeviation;
  if (deviation != null && row.dose == null) {
    problems.add(DeviationDropped(row.id));
    deviation = null;
  }
  return _build(
    table,
    row.id,
    ids,
    () => Ingestion(
      id: row.id,
      experienceId: row.experienceId,
      substanceRef: row.substanceRef,
      route: routeOf(row.route),
      dose: row.dose,
      units: row.units,
      // A deviation only describes an estimate.
      isEstimate: row.isEstimate || deviation != null,
      estimateDeviation: deviation,
      startAt: instantOf(row.startAt),
      endAt: row.endAt == null ? null : instantOf(row.endAt!),
      zoneId: zone,
      stomach: _blankAsNull(row.stomach),
      consumerName: _blankAsNull(row.consumerName),
      notes: row.notes,
      isPlanned: row.isPlanned,
      customUnitId: row.customUnitId,
    ),
    problems,
  );
}

/// The rating of [row].
MappedRow<ShulginRating> ratingFromRow(ShulginRatingRow row) =>
    _build(JournalTable.shulginRating, row.id, [row.id, row.experienceId], () {
      final option = ShulginOption.parse(row.option);
      if (option == null) {
        throw ArgumentError.value(row.option, 'option', 'unknown');
      }
      return ShulginRating(
        id: row.id,
        experienceId: row.experienceId,
        at: instantOf(row.at),
        option: option,
      );
    });

/// The timed note of [row].
MappedRow<TimedNote> timedNoteFromRow(TimedNoteRow row) => _build(
  JournalTable.timedNote,
  row.id,
  [row.id, row.experienceId],
  () => TimedNote(
    id: row.id,
    experienceId: row.experienceId,
    at: instantOf(row.at),
    text: row.noteText,
    colorArgb: row.colorArgb,
    showInTimeline: row.showInTimeline,
  ),
);

/// The custom substance of [row].
MappedRow<CustomSubstance> customSubstanceFromRow(CustomSubstanceRow row) =>
    _build(
      JournalTable.customSubstance,
      row.id,
      [row.id],
      () => CustomSubstance(
        id: row.id,
        name: row.name,
        units: row.units,
        description: row.description,
      ),
    );

/// The custom unit of [row].
MappedRow<CustomUnit> customUnitFromRow(CustomUnitRow row) => _build(
  JournalTable.customUnit,
  row.id,
  [row.id],
  () => CustomUnit(
    id: row.id,
    substanceRef: row.substanceRef,
    name: row.name,
    unit: row.unit,
    dosePerUnit: row.dosePerUnit,
    isEstimate: row.isEstimate,
    archived: row.archived,
    createdAt: instantOf(row.createdAt),
  ),
);

/// The row that stores [experience].
ExperiencesCompanion experienceToRow(Experience experience) =>
    ExperiencesCompanion.insert(
      id: experience.id,
      title: Value(experience.title),
      locationText: Value(experience.locationText),
      notes: Value(experience.notes),
      isFavorite: Value(experience.isFavorite),
      createdAt: experience.createdAt.millisecondsSinceEpoch,
      sortAt: experience.sortAt.millisecondsSinceEpoch,
    );

/// The row that stores [ingestion].
IngestionsCompanion ingestionToRow(Ingestion ingestion) =>
    IngestionsCompanion.insert(
      id: ingestion.id,
      experienceId: ingestion.experienceId,
      substanceRef: ingestion.substanceRef,
      route: ingestion.route.name,
      dose: Value(ingestion.dose),
      units: ingestion.units,
      isEstimate: Value(ingestion.isEstimate),
      estimateDeviation: Value(ingestion.estimateDeviation),
      startAt: ingestion.startAt.millisecondsSinceEpoch,
      endAt: Value(ingestion.endAt?.millisecondsSinceEpoch),
      tz: ingestion.zoneId,
      stomach: Value(ingestion.stomach),
      consumerName: Value(ingestion.consumerName),
      notes: Value(ingestion.notes),
      isPlanned: Value(ingestion.isPlanned),
      customUnitId: Value(ingestion.customUnitId),
    );

/// The row that stores [rating].
ShulginRatingsCompanion ratingToRow(ShulginRating rating) =>
    ShulginRatingsCompanion.insert(
      id: rating.id,
      experienceId: rating.experienceId,
      at: rating.at.millisecondsSinceEpoch,
      option: rating.option.storedName,
    );

/// The row that stores [note].
TimedNotesCompanion timedNoteToRow(TimedNote note) =>
    TimedNotesCompanion.insert(
      id: note.id,
      experienceId: note.experienceId,
      at: note.at.millisecondsSinceEpoch,
      noteText: note.text,
      colorArgb: note.colorArgb,
      showInTimeline: Value(note.showInTimeline),
    );

/// The row that stores [substance].
CustomSubstancesCompanion customSubstanceToRow(CustomSubstance substance) =>
    CustomSubstancesCompanion.insert(
      id: substance.id,
      name: substance.name,
      units: substance.units,
      description: Value(substance.description),
    );

/// The row that stores [unit].
CustomUnitsCompanion customUnitToRow(CustomUnit unit) =>
    CustomUnitsCompanion.insert(
      id: unit.id,
      substanceRef: unit.substanceRef,
      name: unit.name,
      unit: unit.unit,
      dosePerUnit: Value(unit.dosePerUnit),
      isEstimate: Value(unit.isEstimate),
      archived: Value(unit.archived),
      createdAt: unit.createdAt.millisecondsSinceEpoch,
    );
