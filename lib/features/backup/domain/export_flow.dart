// SPDX-License-Identifier: GPL-3.0-or-later

/// What the user asks the export for and how it ends (UC-11,
/// docs/adr/0045-export-flow-and-plain-json-warning.md).
library;

import 'package:meta/meta.dart';

/// The kind of file to export. Two types rather than an optional password,
/// so a missing password can never mean "unencrypted".
@immutable
sealed class ExportRequest {
  const new();
}

/// A `.zadrya` file sealed with [password] (ADR 0039, ADR 0040).
///
/// It has no readable `toString`: the password must never reach a log or an
/// error.
final class EncryptedExport extends ExportRequest {
  /// Asks for a file sealed with [password], exactly as typed.
  const new(this.password);

  /// The password as typed.
  final String password;
}

/// A plain JSON file, readable by anyone, after the warning of ADR 0045.
final class PlainExport extends ExportRequest {
  /// Asks for a plain file.
  const new();
}

/// Where a running export is, for the progress text.
enum ExportStage {
  /// Reading the journal and writing its JSON.
  reading,

  /// Deriving the key and sealing the file.
  encrypting,

  /// The file is staged and the share sheet is open.
  sharing,
}

/// Why an export stopped without a file. Each has its own message.
enum ExportProblem {
  /// Some rows cannot be read as stored, or belong to an experience that does
  /// not exist (ADR 0040, "Rows the journal cannot read");
  /// [ExportFailed.unreadableRows] counts them.
  unreadableRows,

  /// The records do not form a document the import would accept.
  invalidDocument,

  /// The database failed.
  journalUnavailable,

  /// The file would be larger than an import reads (50 MB).
  tooLarge,

  /// The device has no room for the temporary file.
  diskFull,

  /// The temporary file could not be written for another reason.
  fileFailed,

  /// The share sheet could not be opened.
  shareFailed,

  /// Anything else.
  unexpected,
}

/// How an export ended. Whatever it is, the staging file is gone.
@immutable
sealed class ExportResult {
  const new();
}

/// The system says the file went to the target the user chose. It is not a
/// proof that the file was saved there.
final class ExportShared extends ExportResult {
  /// Creates the result.
  const new();
}

/// The system says the share sheet closed without a choice.
final class ExportNotShared extends ExportResult {
  /// Creates the result.
  const new();
}

/// The share sheet closed and the system does not say how.
final class ExportUnconfirmed extends ExportResult {
  /// Creates the result.
  const new();
}

/// The user left or cancelled before the share sheet opened.
final class ExportCancelled extends ExportResult {
  /// Creates the result.
  const new();
}

/// No file was shared, because of [problem]. It carries no text of the
/// error, which could hold journal data.
final class ExportFailed extends ExportResult {
  /// Creates the result.
  new(this.problem, {Map<String, int> unreadableRows = const {}})
    : unreadableRows = Map.unmodifiable(unreadableRows);

  /// Why.
  final ExportProblem problem;

  /// For [ExportProblem.unreadableRows], the number of rows by table of
  /// schema v1.
  final Map<String, int> unreadableRows;

  @override
  String toString() => 'ExportFailed(${problem.name}, $unreadableRows)';
}

/// The name of an export made on the calendar day of [day] (its own fields,
/// so pass local time): `zadrya-YYYY-MM-DD.zadrya`, or
/// `zadrya-YYYY-MM-DD-unencrypted.json` for a plain file, so its name says
/// what it is wherever it ends up (ADR 0045).
String exportFileName(DateTime day, {required bool encrypted}) {
  String pad(int value, int width) => value.toString().padLeft(width, '0');
  final date = '${pad(day.year, 4)}-${pad(day.month, 2)}-${pad(day.day, 2)}';
  return encrypted ? 'zadrya-$date.zadrya' : 'zadrya-$date-unencrypted.json';
}
