// SPDX-License-Identifier: GPL-3.0-or-later

/// Reads a picked file into an [IncomingJournal] or a typed refusal (UC-12;
/// docs/SPEC.md, Import flow, steps 1 to 4;
/// docs/adr/0048-import-detection-and-reading.md). Nothing here touches the
/// database.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/password_attempts.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_ids.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_reader.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// A picked file: its size, asked first, and its bytes.
final class ImportFile {
  /// A file whose size is [length] and whose bytes are [read].
  const new({required this.length, required this.read});

  /// The file at [path], such as the picker's copy. At most one byte over
  /// [maxContainerFileLength] is read, even if the file grows after its
  /// size was asked.
  factory atPath(String path) {
    final file = File(path);
    return ImportFile(
      length: file.length,
      read: () async {
        final bytes = BytesBuilder(copy: false);
        await file.openRead(0, maxContainerFileLength + 1).forEach(bytes.add);
        return bytes.takeBytes();
      },
    );
  }

  /// The size in bytes, without reading the content.
  final Future<int> Function() length;

  /// The content.
  final Future<Uint8List> Function() read;
}

/// What the PsychonautWiki Journal mapping needs from the app (ADR 0042).
@immutable
final class PwjImportContext {
  /// Creates the context. Throws an [ArgumentError] when [zoneId] is not an
  /// IANA zone or [importedAt] is not whole UTC milliseconds, so a mistake
  /// of the app is never reported as a damaged file.
  new({
    required this.zoneId,
    required this.importedAt,
    required this.catalog,
    this.zoneIsFallback = false,
  }) {
    checkZoneId(zoneId, 'zoneId');
    checkInstant(importedAt, 'importedAt');
  }

  /// The zone every imported ingestion gets.
  final String zoneId;

  /// Whether [zoneId] is only the fallback for a device zone that could not be
  /// read (`DeviceZone.isFallback`): the preview then says so
  /// ([PwjIssueKind.zoneUnknown]).
  final bool zoneIsFallback;

  /// The moment of the import.
  final DateTime importedAt;

  /// The active catalog. It is sent to another isolate, so it must hold
  /// plain data only: no provider, database or stream.
  final PwjCatalog catalog;
}

/// The result of [ImportReader.open].
sealed class ImportOpening;

/// The result of [EncryptedImport.tryPassword].
sealed class PasswordOutcome;

/// The file was read or refused: nothing more to ask.
sealed class ImportResult implements ImportOpening, PasswordOutcome {
  const new();
}

/// The file was read and is valid.
final class ImportRead extends ImportResult {
  /// Wraps [journal].
  const new(this.journal);

  /// Its content.
  final IncomingJournal journal;
}

/// The file is refused: the user goes back to file selection.
final class ImportRefused extends ImportResult {
  /// Refuses with [refusal].
  const new(this.refusal);

  /// Why.
  final ImportRefusal refusal;
}

/// The file is a `.zadrya` container: ask for its password.
final class ImportNeedsPassword implements ImportOpening {
  /// Wraps [file].
  const new(this.file);

  /// The file, waiting for its password.
  final EncryptedImport file;
}

/// The password did not open the file, and it can be tried again.
final class ImportWrongPassword implements PasswordOutcome {
  /// Says how many attempts are left.
  const new(this.attemptsLeft);

  /// How many attempts are left, at least one.
  final int attemptsLeft;
}

const _outOfMemory = ImportRefused(
  ImportRefusal(ImportRefusalKind.outOfMemory),
);

/// Reads picked files. Detection, decryption and validation run in another
/// isolate.
final class ImportReader {
  /// A reader that validates Zadrya documents against the schema that
  /// `loadExportSchema` compiles. Tests replace the container and the runner
  /// to work in their own isolate.
  new({
    required this._schema,
    @visibleForTesting ZadryaContainer? container,
    @visibleForTesting this._run = Isolate.run,
  }) : _container = container ?? ZadryaContainer();

  final JsonSchema _schema;
  final ZadryaContainer _container;
  final ContainerRunner _run;

  /// Reads [file]: refuses it over [maxContainerFileLength] without reading
  /// it, detects its format, and validates a JSON file at once. [pwj] is
  /// used only for a PsychonautWiki Journal export.
  ///
  /// Refuses with [ImportRefusalKind.outOfMemory] when the device runs out of
  /// memory at any point: the same file may be read later.
  Future<ImportOpening> open(
    ImportFile file, {
    required PwjImportContext pwj,
  }) async {
    try {
      return await _open(file, pwj);
      // The device's limit, not a mistake of this code.
      // ignore: avoid_catching_errors
    } on OutOfMemoryError {
      return _outOfMemory;
    }
  }

  Future<ImportOpening> _open(ImportFile file, PwjImportContext pwj) async {
    const tooLarge = ImportRefused(ImportRefusal(ImportRefusalKind.tooLarge));
    final Uint8List bytes;
    try {
      if (await file.length() > maxContainerFileLength) return tooLarge;
      bytes = await file.read();
    } on Exception {
      // Dropped on purpose: a storage error names the file.
      return const ImportRefused(ImportRefusal(ImportRefusalKind.unreadable));
    }
    if (bytes.length > maxContainerFileLength) return tooLarge;
    return await _openBytes(_run, bytes, _schema, pwj) ??
        ImportNeedsPassword(
          EncryptedImport._(bytes, _schema, _container, _run),
        );
  }
}

/// A `.zadrya` file and its password attempts. It keeps the encrypted bytes
/// until the file is read, refused or no longer referenced, and never a
/// password.
final class EncryptedImport {
  new _(this._bytes, this._schema, this._container, this._run);

  Uint8List? _bytes;
  final JsonSchema _schema;
  final ZadryaContainer _container;
  final ContainerRunner _run;
  var _attempts = const PasswordAttempts();
  var _trying = false;

  /// How many wrong passwords the file still takes.
  int get attemptsLeft => _attempts.remaining;

  /// Opens the file with [password]. A wrong one uses an attempt, and the
  /// last one refuses the file ([ImportRefusalKind.wrongPassword]). Any
  /// other refusal uses none and is final, since the password was right, but
  /// for [ImportRefusalKind.outOfMemory]: the file can then be tried again.
  ///
  /// [password] is passed on to the container and not kept while the document
  /// is read.
  ///
  /// Throws a [StateError] while another attempt runs, and after the file
  /// was read or refused.
  // Not async: the frame of an async function would hold the password until
  // the whole document is read.
  Future<PasswordOutcome> tryPassword(String password) {
    final bytes = _bytes;
    if (bytes == null) {
      return Future.error(StateError('the file was already read or refused'));
    }
    if (_trying) return Future.error(StateError('another attempt is running'));
    _trying = true;
    return _read(_container.open(bytes, password));
  }

  Future<PasswordOutcome> _read(Future<Uint8List> opening) async {
    try {
      final json = await opening;
      final outcome = await _readPlaintext(_run, json, _schema);
      _bytes = null;
      return outcome;
    } on ContainerException catch (error) {
      if (error.refusal == ContainerRefusal.authenticationFailed) {
        _attempts = _attempts.afterWrongPassword();
        if (!_attempts.exhausted) return ImportWrongPassword(attemptsLeft);
      }
      _bytes = null;
      return ImportRefused(ImportRefusal.container(error.refusal));
      // The device's limit, not a mistake of this code.
      // ignore: avoid_catching_errors
    } on OutOfMemoryError {
      return _outOfMemory;
    } finally {
      _trying = false;
    }
  }
}

// Top-level functions, so that the closures sent to the other isolate hold
// their arguments and nothing else.

/// Null when [bytes] are a container, which needs a password.
Future<ImportResult?> _openBytes(
  ContainerRunner run,
  Uint8List bytes,
  JsonSchema schema,
  PwjImportContext pwj,
) => run(
  () => _guarded<ImportResult?>(
    () => switch (detectImportFormat(bytes)) {
      DetectedContainer() => null,
      NotDetected(:final refusal) => ImportRefused(refusal),
      DetectedJson(format: ImportFormat.pwjJson, :final json) => _readPwj(
        json,
        pwj,
      ),
      DetectedJson(:final json) => _readDocument(
        () => decodeExportDocumentJson(json, schema: schema),
        ImportFormat.zadryaJson,
      ),
    },
  ),
);

/// Reads the decrypted [bytes], which can only be a Zadrya document.
Future<ImportResult> _readPlaintext(
  ContainerRunner run,
  Uint8List bytes,
  JsonSchema schema,
) => run(
  () => _guarded(
    () => _readDocument(
      () => decodeExportDocument(bytes, schema: schema),
      ImportFormat.zadryaEncrypted,
    ),
  ),
);

/// The result of [read], or a damaged file when it fails in a way this code
/// did not foresee: the bytes come from outside, so a missed check must not
/// reach the screen as a crash, nor leave an encrypted file open to the same
/// password for ever. Only the error's type is kept, since its message may
/// quote the file. Running out of memory is not the file's fault, and is thrown
/// on to the reader.
T _guarded<T extends ImportResult?>(T Function() read) {
  try {
    return read();
    // Every error, whatever its type: see above.
  } catch (error) {
    if (error is OutOfMemoryError) rethrow;
    return ImportRefused(
      ImportRefusal(
        ImportRefusalKind.damaged,
        reason: 'unexpected ${error.runtimeType}',
      ),
    ) as T;
  }
}

ImportResult _readDocument(
  ExportDocument Function() decode,
  ImportFormat format,
) {
  try {
    return ImportRead(IncomingJournal.fromDocument(decode(), format: format));
  } on ExportDocumentException catch (error) {
    return ImportRefused(ImportRefusal.document(error));
  }
}

ImportResult _readPwj(Object? json, PwjImportContext context) =>
    switch (readPwjExportJson(json)) {
      final PwjRefused refused => ImportRefused(ImportRefusal.pwj(refused)),
      PwjRead(:final export) => ImportRead(
        IncomingJournal.fromPwj(
          mapPwjExport(
            export,
            zoneId: context.zoneId,
            zoneIsFallback: context.zoneIsFallback,
            importedAt: context.importedAt,
            ids: PwjIds.import(),
            catalog: context.catalog,
          ),
        ),
      ),
    };
