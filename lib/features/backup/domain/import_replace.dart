// SPDX-License-Identifier: GPL-3.0-or-later

/// The replace of docs/adr/0041-import-merge-and-replace.md (UC-12).
library;

import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_totals.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';

/// The plan of putting [incoming] in the place of the journal [local]: every
/// record of the file as it is, instead of every one on the device. What the
/// file's format does not have stays as it is on the device (ADR 0048).
ImportPlan planReplace(ExportDocument local, IncomingJournal incoming) {
  final file = _sizes(
    incoming.experiences,
    substances: incoming.customSubstances.length,
    units: incoming.customUnits.length,
    colors: incoming.substanceColors.length,
    reminders: incoming.reminders?.length ?? 0,
  );
  final device = _sizes(
    local.experiences,
    substances: local.customSubstances.length,
    units: local.customUnits.length,
    colors: local.substanceColors.length,
    reminders: local.reminders.length,
  );
  // A format without reminders says nothing about the device's (ADR 0048).
  final deletes = {
    for (final kind in ImportRecordKind.values)
      if (kind != ImportRecordKind.reminder || incoming.reminders != null) kind,
  };
  final (first, last) = dateRangeOf(incoming);
  return ImportPlan(
    mode: ImportMode.replace,
    deletes: deletes,
    counts: {
      for (final kind in ImportRecordKind.values)
        kind: ImportCounts(
          inserted: file[kind]!,
          removed: deletes.contains(kind) ? device[kind]! : 0,
        ),
    },
    customSubstances: incoming.customSubstances,
    customUnits: incoming.customUnits,
    experiences: incoming.experiences.map((record) => record.experience),
    ingestions: incoming.experiences.expand((record) => record.ingestions),
    ratings: incoming.experiences.expand((record) => record.ratings),
    timedNotes: incoming.experiences.expand((record) => record.timedNotes),
    substanceColors: incoming.substanceColors,
    reminders: (incoming.reminders ?? const []).map(switchedOff),
    noteAdditions: incoming.noteAdditions,
    settings: incoming.settings,
    fileIssues: countIssues(incoming),
    firstAt: first,
    lastAt: last,
  );
}

Map<ImportRecordKind, int> _sizes(
  List<ExportedExperience> experiences, {
  required int substances,
  required int units,
  required int colors,
  required int reminders,
}) => {
  ImportRecordKind.experience: experiences.length,
  ImportRecordKind.ingestion: experiences.fold(
    0,
    (sum, record) => sum + record.ingestions.length,
  ),
  ImportRecordKind.shulginRating: experiences.fold(
    0,
    (sum, record) => sum + record.ratings.length,
  ),
  ImportRecordKind.timedNote: experiences.fold(
    0,
    (sum, record) => sum + record.timedNotes.length,
  ),
  ImportRecordKind.customSubstance: substances,
  ImportRecordKind.customUnit: units,
  ImportRecordKind.substanceColor: colors,
  ImportRecordKind.reminder: reminders,
};
