// SPDX-License-Identifier: GPL-3.0-or-later

/// Plans an import (UC-12; docs/adr/0041-import-merge-and-replace.md). Pure:
/// it writes nothing.
library;

import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_merge.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_replace.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';

/// The plan of importing [incoming] into the journal [local] (every user
/// table of the device, as the export reads it) by [mode]. The ids of each
/// kind are unique in both, as `checkExportRules` and the PsychonautWiki
/// Journal mapping guarantee.
///
/// [taken] are the ids of the doses of [ImportPlan.plannedHereTakenInFile]
/// the user confirmed. Throws a [NotPlannedHereException] when one is not
/// among them.
ImportPlan planImport(
  ExportDocument local,
  IncomingJournal incoming,
  ImportMode mode, {
  Set<String> taken = const {},
}) => switch (mode) {
  ImportMode.merge => planMerge(local, incoming, taken: taken),
  // It asks nothing.
  ImportMode.replace when taken.isNotEmpty =>
    throw const NotPlannedHereException(),
  ImportMode.replace => planReplace(
    countRecords(local),
    incoming,
    alertSubstances: alertSubstancesOf(local.reminders),
  ),
};
