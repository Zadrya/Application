// SPDX-License-Identifier: GPL-3.0-or-later

/// Mapping between the rows of `reminder` and [Reminder], with the reading
/// rules of the journal (docs/adr/0026-journal-data-layer.md, "Reads").
library;

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// Reads [row]; one [Reminder] refuses is skipped and reported, never a
/// crash and never a guess.
MappedRow<Reminder> reminderFromRow(ReminderRow row) {
  MappedRow<Reminder> skipped(SkipReason reason) =>
      MappedRow(null, [SkippedRow(JournalTable.reminder, row.id, reason)]);
  if (!isUuidV7(row.id)) return skipped(SkipReason.invalidIdentifier);
  final kind = ReminderKind.parse(row.kind);
  try {
    if ((
          kind,
          parseStrictJsonText(row.schedule),
          parseStrictJsonText(row.params),
        )
        case (
          final kind?,
          final Map<String, Object?> schedule,
          final Map<String, Object?> params,
        )) {
      return MappedRow(
        Reminder.fromJson(
          id: row.id,
          kind: kind,
          enabled: row.enabled,
          schedule: schedule,
          params: params,
        ),
      );
    }
  } on StrictJsonException {
    // Text that strict JSON refuses, such as a repeated key.
    // The value types refuse with an ArgumentError by contract (ADR 0014).
    // ignore: avoid_catching_errors
  } on ArgumentError {
    // Skipped below, as any other value that cannot be read.
  }
  return skipped(SkipReason.invalidValue);
}

/// [reminder] as a row.
RemindersCompanion reminderToRow(Reminder reminder) =>
    RemindersCompanion.insert(
      id: reminder.id,
      kind: reminder.kind.name,
      enabled: Value(reminder.enabled),
      schedule: jsonEncode(reminder.schedule),
      params: jsonEncode(reminder.params),
    );
