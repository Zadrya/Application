// SPDX-License-Identifier: GPL-3.0-or-later

/// What the merge and the replace plans share
/// (docs/adr/0041-import-merge-and-replace.md).
library;

import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';

/// The issues of [incoming], as counts per kind.
Map<PwjIssueKind, int> countIssues(IncomingJournal incoming) {
  final counts = <PwjIssueKind, int>{};
  for (final issue in incoming.issues) {
    counts.update(issue.kind, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// The first and last moment of [incoming]: the starts of its ingestions, and
/// the sort time of an experience without any; nulls without an experience.
(DateTime?, DateTime?) dateRangeOf(IncomingJournal incoming) {
  DateTime? first;
  DateTime? last;
  void see(DateTime at) {
    if (first == null || at.isBefore(first!)) first = at;
    if (last == null || at.isAfter(last!)) last = at;
  }

  for (final record in incoming.experiences) {
    if (record.ingestions.isEmpty) see(record.experience.sortAt);
    for (final ingestion in record.ingestions) {
      see(ingestion.startAt);
    }
  }
  return (first, last);
}

/// [reminder], off: every reminder is off until the user turns it on
/// (docs/SPEC.md, Reminders and alerts).
ExportedReminder switchedOff(ExportedReminder reminder) => !reminder.enabled
    ? reminder
    : ExportedReminder(
        id: reminder.id,
        kind: reminder.kind,
        enabled: false,
        schedule: reminder.schedule,
        params: reminder.params,
      );
