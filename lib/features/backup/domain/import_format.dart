// SPDX-License-Identifier: GPL-3.0-or-later

/// What a picked file is, and why one is refused (UC-12; docs/SPEC.md,
/// Import flow, steps 1 to 3; docs/adr/0048-import-detection-and-reading.md).
library;

import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_reader.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The three formats the import reads.
enum ImportFormat {
  /// `.zadrya`: an encrypted container (ADR 0040).
  zadryaEncrypted,

  /// The plain Zadrya JSON.
  zadryaJson,

  /// A PsychonautWiki Journal export (ADR 0042).
  pwjJson,
}

/// What the user is told about a refused file, one message each.
enum ImportRefusalKind {
  /// Over 50 MB, or over 256 MiB once decompressed.
  tooLarge,

  /// The file could not be read from storage.
  unreadable,

  /// The device ran out of memory. It says nothing about the file, which can be
  /// tried again.
  outOfMemory,

  /// None of the three formats.
  unknownFormat,

  /// Made by a newer Zadrya: updating the app may open it.
  newerZadrya,

  /// One of the three formats, but incomplete, changed or not valid.
  damaged,

  /// Every password attempt failed: a wrong password, or a file changed
  /// after it was made, which cannot be told apart (ADR 0039).
  wrongPassword,
}

/// Why a file is refused. [reason] and [path] are for logs and tests: names
/// from this code and places in the document, never its content.
@immutable
final class ImportRefusal {
  /// Creates a refusal.
  const new(this.kind, {this.reason, this.path});

  /// The refusal of a container.
  factory container(ContainerRefusal refusal) => ImportRefusal(
    switch (refusal) {
      ContainerRefusal.notZadrya => ImportRefusalKind.unknownFormat,
      ContainerRefusal.tooLarge => ImportRefusalKind.tooLarge,
      // ADR 0039, Consequences: parameters this app does not accept are what
      // a later version that raised them would write.
      ContainerRefusal.newerContainer ||
      ContainerRefusal.parametersOutOfRange => ImportRefusalKind.newerZadrya,
      ContainerRefusal.authenticationFailed => ImportRefusalKind.wrongPassword,
      ContainerRefusal.truncated ||
      ContainerRefusal.unsupportedHeader ||
      ContainerRefusal.corruptPlaintext => ImportRefusalKind.damaged,
    },
    reason: refusal.name,
  );

  /// The refusal of a Zadrya document.
  factory document(ExportDocumentException error) => ImportRefusal(
    error.refusal == ExportRefusal.newerFormat
        ? ImportRefusalKind.newerZadrya
        : ImportRefusalKind.damaged,
    reason: error.refusal.name,
    path: error.path,
  );

  /// The refusal of a PsychonautWiki Journal export.
  factory pwj(PwjRefused refused) => ImportRefusal(
    refused.refusal == PwjRefusal.notPwjExport
        ? ImportRefusalKind.unknownFormat
        : ImportRefusalKind.damaged,
    reason: refused.refusal.name,
    path: refused.path.isEmpty ? null : refused.path,
  );

  /// What the user is told.
  final ImportRefusalKind kind;

  /// The name of the check that refused the file, when there is one.
  final String? reason;

  /// Where in the document, when known.
  final String? path;

  @override
  bool operator ==(Object other) =>
      other is ImportRefusal &&
      other.kind == kind &&
      other.reason == reason &&
      other.path == path;

  @override
  int get hashCode => Object.hash(kind, reason, path);

  @override
  String toString() =>
      'ImportRefusal(${kind.name}'
      '${reason == null ? '' : ', $reason'}'
      '${path == null ? '' : ' at $path'})';
}

/// The result of [detectImportFormat].
sealed class ImportDetection {
  const new();
}

/// A `.zadrya` file whose header this app can open: it needs the password.
final class DetectedContainer extends ImportDetection {
  /// Creates the result.
  const new();
}

/// A JSON file of one of the two JSON formats, not validated yet.
final class DetectedJson extends ImportDetection {
  /// Creates the result.
  const new(this.format, this.json);

  /// [ImportFormat.zadryaJson] or [ImportFormat.pwjJson].
  final ImportFormat format;

  /// The file as `parseStrictJson` read it, so it is parsed once.
  final Object? json;
}

/// A file refused by its first bytes or its shape.
final class NotDetected extends ImportDetection {
  /// Refuses with [refusal].
  const new(this.refusal);

  /// Why.
  final ImportRefusal refusal;
}

/// Detects the format of [file], the whole file, by its content only (ADR
/// 0044), in this order:
///
/// 1. The container header (`ContainerHeader.decode`), so every refusal
///    that needs no password comes before asking for one. An empty file is
///    a truncated container there (ADR 0040).
/// 2. Strict JSON. Bytes that are not are damaged when they start as a JSON
///    object does (a cut or edited export, or one with a byte order mark)
///    and unknown otherwise.
/// 3. The shape: an object with `formatVersion` is a Zadrya document, then
///    [looksLikePwjExport]. Any other JSON is unknown, never an empty
///    journal (docs/SPEC.md, Import flow, step 3).
ImportDetection detectImportFormat(Uint8List file) {
  switch (ContainerHeader.decode(file)) {
    case HeaderAccepted():
      return const DetectedContainer();
    case HeaderRefused(:final refusal)
        when refusal != ContainerRefusal.notZadrya:
      return NotDetected(ImportRefusal.container(refusal));
    case HeaderRefused():
      break;
  }
  final Object? json;
  try {
    json = parseStrictJson(file);
  } on StrictJsonException {
    // The exception is dropped: its message may quote a key of the file.
    return NotDetected(
      ImportRefusal(
        _startsAsJsonObject(file)
            ? ImportRefusalKind.damaged
            : ImportRefusalKind.unknownFormat,
        reason: ExportRefusal.invalidJson.name,
      ),
    );
  }
  if (json is Map<String, Object?> && json.containsKey('formatVersion')) {
    return DetectedJson(ImportFormat.zadryaJson, json);
  }
  if (looksLikePwjExport(json)) {
    return DetectedJson(ImportFormat.pwjJson, json);
  }
  return const NotDetected(ImportRefusal(ImportRefusalKind.unknownFormat));
}

/// Whether [file] starts with `{` and then a key, `}` or the end, after an
/// optional byte order mark and white space.
bool _startsAsJsonObject(Uint8List file) {
  var at = 0;
  if (file.length >= 3 &&
      file[0] == 0xEF &&
      file[1] == 0xBB &&
      file[2] == 0xBF) {
    at = 3;
  }
  void skipSpace() {
    while (at < file.length &&
        const [0x20, 0x09, 0x0A, 0x0D].contains(file[at])) {
      at++;
    }
  }

  skipSpace();
  if (at >= file.length || file[at] != 0x7B) return false; // {
  at++;
  skipSpace();
  return at >= file.length || file[at] == 0x22 || file[at] == 0x7D; // " or }
}
