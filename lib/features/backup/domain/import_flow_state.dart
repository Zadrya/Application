// SPDX-License-Identifier: GPL-3.0-or-later

/// What the import shows and asks, step by step (UC-12;
/// docs/adr/0050-import-flow.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';

/// Where the import is. No state holds a password, and none is an error text:
/// the screens word each one.
@immutable
sealed class ImportFlowState {
  const new();
}

/// Nothing is under way.
final class ImportFlowIdle extends ImportFlowState {
  /// Creates the state.
  const new();
}

/// The system's file picker is open or about to open, or copies the file.
final class ImportFlowPicking extends ImportFlowState {
  /// Creates the state.
  const new();
}

/// The file is being read and checked.
final class ImportFlowReading extends ImportFlowState {
  /// Creates the state.
  const new();
}

/// Why the last password did not open the file.
enum ImportPasswordProblem {
  /// The password is wrong, or the file is damaged: the two cannot be told
  /// apart (ADR 0039), and the message says so.
  notOpened,

  /// The device ran out of memory. No attempt was used.
  outOfMemory,

  /// Something else failed on the device. No attempt was used.
  failed,
}

/// The file is encrypted: its password is needed.
final class ImportFlowPassword extends ImportFlowState {
  /// Creates the state.
  const new({required this.attemptsLeft, this.problem});

  /// How many wrong passwords the file still takes (`PasswordAttempts`).
  final int attemptsLeft;

  /// What happened to the last password; null before the first.
  final ImportPasswordProblem? problem;
}

/// A password is being tried.
final class ImportFlowDecrypting extends ImportFlowState {
  /// Creates the state.
  const new();
}

/// The preview is being made.
final class ImportFlowPlanning extends ImportFlowState {
  /// Plans an import by [mode].
  const new(this.mode);

  /// Merge or replace.
  final ImportMode mode;
}

/// What the import would do, for the user to confirm.
final class ImportFlowPreview extends ImportFlowState {
  /// Shows [plan].
  const new(
    this.plan, {
    this.taken = const {},
    this.answered = false,
    this.journalChanged = false,
  });

  /// The counts, dates, notices and questions
  /// ([ImportPlan.plannedHereTakenInFile]).
  final ImportPlan plan;

  /// The planned doses confirmed as taken, by id, which [plan] includes.
  final Set<String> taken;

  /// Whether the user answered the questions of [plan].
  final bool answered;

  /// Whether the journal changed after the user saw an earlier preview, so
  /// that this one has to be read again. Its questions are asked again too,
  /// unless they are still the ones just answered ([answered]).
  final bool journalChanged;

  /// Whether the import can be confirmed: a question left open would leave a
  /// dose out of every total without the user knowing.
  bool get canConfirm => answered || plan.plannedHereTakenInFile.isEmpty;
}

/// The import is being written.
final class ImportFlowWriting extends ImportFlowState {
  /// Writes an import by [mode].
  const new(this.mode);

  /// Merge or replace.
  final ImportMode mode;
}

/// The import is in the journal.
final class ImportFlowDone extends ImportFlowState {
  /// Shows [summary].
  const new(this.summary);

  /// What was written.
  final ImportSummary summary;
}

/// The file is refused; the user can pick another, or the same one again.
final class ImportFlowRefused extends ImportFlowState {
  /// Refuses with [refusal].
  const new(this.refusal);

  /// Why.
  final ImportRefusal refusal;
}

/// The journal on the device is damaged, so nothing can be merged into it. The
/// user can still replace it (ADR 0049, A damaged journal).
final class ImportFlowMergeRefused extends ImportFlowState {
  /// Refuses with the number of rows that cannot be used, by kind.
  const new(this.unreadable);

  /// Those rows; empty when the only damage is a broken reference.
  final Map<ImportRecordKind, int> unreadable;
}

/// What failed on the device; the file is not to blame.
enum ImportFlowProblem {
  /// The system gave no file.
  picking,

  /// The system still copies the file of an earlier pick, which was left: the
  /// user can try again in a moment.
  pickerBusy,

  /// The app could not get ready to read the file.
  reading,

  /// The preview could not be made.
  planning,

  /// The import could not be written. Nothing of it is in the journal.
  writing,
}

/// The import stopped because of [problem], and can be tried again.
final class ImportFlowFailed extends ImportFlowState {
  /// Creates the state.
  const new(this.problem);

  /// What failed.
  final ImportFlowProblem problem;

  /// Whether the file is still read, so that choosing merge or replace tries
  /// again; else the user picks it again.
  bool get keepsFile => switch (problem) {
    ImportFlowProblem.picking ||
    ImportFlowProblem.pickerBusy ||
    ImportFlowProblem.reading => false,
    ImportFlowProblem.planning || ImportFlowProblem.writing => true,
  };
}

/// What an import did, as counts: nothing of the journal is in it.
@immutable
final class ImportSummary {
  /// The summary of a written [plan].
  new of(ImportPlan plan)
    : mode = plan.mode,
      counts = plan.counts,
      notices = plan.notices,
      fileIssues = plan.fileIssues,
      fileHidesNames = plan.fileHidesNames;

  /// Merge or replace.
  final ImportMode mode;

  /// What happened to the records of each kind; every kind has an entry.
  final Map<ImportRecordKind, ImportCounts> counts;

  /// The notices, by kind.
  final Map<ImportNotice, int> notices;

  /// What reading the file changed, by kind.
  final Map<PwjIssueKind, int> fileIssues;

  /// Whether a merged file had substance names hidden, which the import of the
  /// first launch keeps (ADR 0051).
  final bool fileHidesNames;
}
