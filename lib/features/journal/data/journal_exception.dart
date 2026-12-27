// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/journal/data/journal_read.dart';

/// A journal write was refused or failed; nothing was written
/// (docs/adr/0026-journal-data-layer.md, "Writes"). Messages name rows by
/// identifier only, never by their free text.
sealed class JournalException implements Exception {
  const new();
}

/// The row [id] of [table] does not exist (any more).
final class RecordNotFound extends JournalException {
  /// Creates the exception.
  const new(this.table, this.id);

  /// The table.
  final JournalTable table;

  /// The identifier looked for.
  final String id;

  @override
  String toString() => 'RecordNotFound(${table.name}, $id)';
}

/// The ingestion [id] is no longer stored in the experience the screen read
/// it from; the screen reads it again.
final class IngestionMoved extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The ingestion.
  final String id;

  @override
  String toString() => 'IngestionMoved($id)';
}

/// An ingestion that is not planned starts or ends in the future (UC-02:
/// a future time is allowed only as planned).
final class FutureIngestionNotPlanned extends JournalException {
  /// Creates the exception.
  const new();

  @override
  String toString() => 'FutureIngestionNotPlanned()';
}

/// The custom unit [id] is used by ingestions, so it cannot be deleted, nor
/// can its substance, unit, dose per unit or estimate flag change: the doses
/// already counted in it would change meaning. The screen archives it and
/// creates a new unit instead (ADR 0010, docs/adr/0026-journal-data-layer.md).
final class CustomUnitInUse extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The unit.
  final String id;

  @override
  String toString() => 'CustomUnitInUse($id)';
}

/// The custom unit [unitId] belongs to another substance than the
/// ingestion counted in it; a dose in it would mean something else.
final class CustomUnitOfAnotherSubstance extends JournalException {
  /// Creates the exception.
  const new(this.unitId);

  /// The unit.
  final String unitId;

  @override
  String toString() => 'CustomUnitOfAnotherSubstance($unitId)';
}

/// The custom substance [id] is used by ingestions or custom units, so it
/// cannot be deleted, nor can its unit change: the doses counted in it would
/// change meaning (docs/adr/0026-journal-data-layer.md).
final class CustomSubstanceInUse extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The substance.
  final String id;

  @override
  String toString() => 'CustomSubstanceInUse($id)';
}

/// The custom substance [id] is not counted in the unit any more that the
/// form showed for the dose of one custom unit: 2 g would be stored as 2 mg.
final class CustomSubstanceUnitChanged extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The substance.
  final String id;

  @override
  String toString() => 'CustomSubstanceUnitChanged($id)';
}

/// The reminder [id] already is the one hydration reminder, redose alert,
/// reminder of planned doses or frequency alert of its substance
/// (docs/adr/0054-reminder-model-and-planner.md, Model).
final class ReminderSlotTaken extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The reminder that is there.
  final String id;

  @override
  String toString() => 'ReminderSlotTaken($id)';
}

/// The database failed. Only the type of the underlying error is kept: its
/// message could quote a stored value.
final class JournalStorageException extends JournalException {
  /// Creates the exception.
  const new(this.errorType);

  /// The type of the underlying error, such as `SqliteException`.
  final String errorType;

  @override
  String toString() => 'JournalStorageException($errorType)';
}
