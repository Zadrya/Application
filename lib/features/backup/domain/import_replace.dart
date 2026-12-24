// SPDX-License-Identifier: GPL-3.0-or-later

/// The replace of docs/adr/0041-import-merge-and-replace.md (UC-12).
library;

import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_totals.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/surfaces/domain/name_visibility.dart';

/// The plan of putting [incoming] in the place of the journal on the device:
/// every record of the file as it is, instead of every one on the device.
/// What the file's format does not have stays as it is on the device (ADR
/// 0048).
///
/// Of the device it takes only the number of rows [stored], by kind, how many
/// of them are [unreadable], and the `substanceRef` of its frequency alerts by
/// id, [alertSubstances]: a journal nobody can read whole can still be
/// replaced by a good backup (docs/adr/0049-writing-an-import.md).
///
/// An alert about a custom substance that is gone afterwards goes too, also
/// when the file leaves the reminders. [canExportFirst] is false for a journal
/// nobody can read whole, also when none of its rows is [unreadable] and they
/// only do not fit together.
ImportPlan planReplace(
  Map<ImportRecordKind, int> stored,
  IncomingJournal incoming, {
  Map<ImportRecordKind, int> unreadable = const {},
  Map<String, String> alertSubstances = const {},
  bool canExportFirst = true,
}) {
  final file = _sizes(
    incoming.experiences,
    substances: incoming.customSubstances.length,
    units: incoming.customUnits.length,
    colors: incoming.substanceColors.length,
    reminders: incoming.reminders?.length ?? 0,
  );
  // A format without reminders says nothing about the device's (ADR 0048).
  final deletes = {
    for (final kind in ImportRecordKind.values)
      if (kind != ImportRecordKind.reminder || incoming.reminders != null) kind,
  };
  final substances = {for (final s in incoming.customSubstances) s.id};
  final reminderDeletes = {
    if (!deletes.contains(ImportRecordKind.reminder))
      for (final MapEntry(key: id, value: ref) in alertSubstances.entries)
        if (isUuidV7(ref) && !substances.contains(ref)) id,
  };
  final (first, last) = dateRangeOf(incoming);
  return ImportPlan(
    mode: ImportMode.replace,
    deletes: deletes,
    reminderDeletes: reminderDeletes,
    counts: {
      for (final kind in ImportRecordKind.values)
        kind: ImportCounts(
          inserted: file[kind]!,
          removed: deletes.contains(kind)
              ? stored[kind] ?? 0
              : reminderDeletes.length,
          unreadable: deletes.contains(kind) ? unreadable[kind] ?? 0 : 0,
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
    settings: switch (incoming.settings) {
      null => null,
      final settings => {
        for (final MapEntry(:key, :value) in settings.entries)
          if (key != datasetUpdatesSetting) key: value,
      },
    },
    fileIssues: countIssues(incoming),
    firstAt: first,
    lastAt: last,
    canExportFirst: canExportFirst,
  );
}

/// Whether substance names are hidden outside the app after a replace by a file
/// with settings (docs/adr/0052-substance-names-outside-the-app.md, When a file
/// replaces the journal).
///
/// [inFile] is the value of [hideNamesSetting] in the file, null when it has
/// none. Only a file that clearly shows the names can show them on a [device]
/// that hides them, or may.
bool hidesNamesAfterReplace(HideNamesReading device, Object? inFile) =>
    switch (inFile) {
      final bool hides => hides,
      _ => !mayShowSubstanceNames(device),
    };

/// The `substanceRef` of the frequency alerts among [reminders], by id.
Map<String, String> alertSubstancesOf(Iterable<Reminder> reminders) => {
  for (final reminder in reminders)
    if (reminder is FrequencyAlert) reminder.id: reminder.substanceRef,
};

/// The number of records of each kind in [journal].
Map<ImportRecordKind, int> countRecords(ExportDocument journal) => _sizes(
  journal.experiences,
  substances: journal.customSubstances.length,
  units: journal.customUnits.length,
  colors: journal.substanceColors.length,
  reminders: journal.reminders.length,
);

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
