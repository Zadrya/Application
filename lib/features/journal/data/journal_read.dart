// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';

/// A table the journal reads.
enum JournalTable {
  /// `experience`.
  experience,

  /// `ingestion`.
  ingestion,

  /// `shulgin_rating`.
  shulginRating,

  /// `timed_note`.
  timedNote,

  /// `custom_substance`.
  customSubstance,

  /// `custom_unit`.
  customUnit,
}

/// Why a stored row was left out of a read (ADR 0014, "Reading rows the
/// types refuse").
enum SkipReason {
  /// An identifier of the row (its own or one it refers to) is not a
  /// canonical lowercase UUIDv7.
  invalidIdentifier,

  /// An ingestion without a substance.
  blankSubstance,

  /// An ingestion without a route.
  blankRoute,

  /// Any other value the value types refuse.
  invalidValue,
}

/// Something met while reading a row, reported with the result instead of
/// being dropped. It names the row, never its free text.
@immutable
sealed class ReadProblem {
  const new(this.table, this.rowId);

  /// The table of the row.
  final JournalTable table;

  /// The row's identifier, as stored.
  final String rowId;
}

/// The row was left out of the result.
final class SkippedRow extends ReadProblem {
  /// Creates the problem.
  const new(super.table, super.rowId, this.reason);

  /// Why.
  final SkipReason reason;

  @override
  bool operator ==(Object other) =>
      other is SkippedRow &&
      other.table == table &&
      other.rowId == rowId &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(SkippedRow, table, rowId, reason);

  @override
  String toString() => 'SkippedRow(${table.name}, $rowId, ${reason.name})';
}

/// The ingestion's zone is not an IANA identifier; it was read as `UTC`.
final class ZoneReadAsUtc extends ReadProblem {
  /// Creates the problem.
  const new(String rowId, this.storedZone)
    : super(JournalTable.ingestion, rowId);

  /// The zone as stored, so the screen can show what was replaced.
  final String storedZone;

  @override
  bool operator ==(Object other) =>
      other is ZoneReadAsUtc &&
      other.rowId == rowId &&
      other.storedZone == storedZone;

  @override
  int get hashCode => Object.hash(ZoneReadAsUtc, rowId, storedZone);

  @override
  String toString() => 'ZoneReadAsUtc($rowId)';
}

/// The ingestion has a deviation but no dose; the deviation was dropped.
final class DeviationDropped extends ReadProblem {
  /// Creates the problem.
  const new(String rowId) : super(JournalTable.ingestion, rowId);

  @override
  bool operator ==(Object other) =>
      other is DeviationDropped && other.rowId == rowId;

  @override
  int get hashCode => Object.hash(DeviationDropped, rowId);

  @override
  String toString() => 'DeviationDropped($rowId)';
}

/// The values a read produced, and the problems met on the way.
@immutable
final class JournalRead<T> {
  /// Creates the result, keeping unmodifiable copies of both lists.
  new(Iterable<T> items, [Iterable<ReadProblem> problems = const []])
    : items = List.unmodifiable(items),
      problems = List.unmodifiable(problems);

  /// The rows that could be read, in the order of the query.
  final List<T> items;

  /// What was skipped or changed while reading.
  final List<ReadProblem> problems;

  /// Whether every row was read as stored.
  bool get isComplete => problems.isEmpty;
}

/// One row read: its value, or null when it was skipped, and its problems.
@immutable
final class MappedRow<T> {
  /// Creates the result.
  const new(this.value, [this.problems = const []]);

  /// The value, null when the row was skipped.
  final T? value;

  /// What was skipped or changed.
  final List<ReadProblem> problems;
}

/// Gathers [rows] into one result.
JournalRead<T> gather<T>(Iterable<MappedRow<T>> rows) {
  final items = <T>[];
  final problems = <ReadProblem>[];
  for (final row in rows) {
    if (row.value case final value?) items.add(value);
    problems.addAll(row.problems);
  }
  return JournalRead(items, problems);
}
