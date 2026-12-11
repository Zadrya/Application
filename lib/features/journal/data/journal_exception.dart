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

/// The custom unit [id] is used by ingestions, so it cannot be deleted; the
/// screen archives it instead (ADR 0010).
final class CustomUnitInUse extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The unit.
  final String id;

  @override
  String toString() => 'CustomUnitInUse($id)';
}

/// The custom substance [id] is used by ingestions or custom units, so it
/// cannot be deleted.
final class CustomSubstanceInUse extends JournalException {
  /// Creates the exception.
  const new(this.id);

  /// The substance.
  final String id;

  @override
  String toString() => 'CustomSubstanceInUse($id)';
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
