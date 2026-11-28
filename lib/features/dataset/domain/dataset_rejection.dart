// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/dataset/domain/json_schema.dart';

/// A dataset release, a pinned key or a stored dataset was refused.
///
/// Every refusal of the verification is one of these subtypes, so a caller
/// that wants "accepted or not" catches one type and the subtype says why,
/// like `ReleaseRejectedError` in Zadrya/Data. A refusal never changes the
/// active dataset. Messages are English, for logs and tests, never shown to
/// the user as they are.
sealed class DatasetRejectedException implements Exception {
  const new(this.message);

  /// What was refused and why.
  final String message;

  @override
  String toString() => 'DatasetRejectedException: $message';
}

/// The signature file is not the one accepted spelling: 88 characters of
/// standard base64 for exactly 64 bytes, and one line feed.
final class SignatureFormatException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// No pinned key made this signature over these bytes: the data or the
/// signature was altered, or a key that is not pinned signed it. The three
/// cases cannot be told apart.
final class SignatureMismatchException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// There is no pinned public key, so nothing can be verified.
final class NoPinnedKeysException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// More public keys are pinned than a rotation needs (two).
final class TooManyPinnedKeysException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// A public key is not 32 bytes, or is a point of small order, for which
/// signatures can be forged.
final class PinnedKeyRejectedException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// `manifest.json` is not a strict JSON object.
final class ManifestFormatException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// `substances.json` is not a strict JSON object.
final class DatasetFormatException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The downloaded dataset that `dataset_state` names is not on disk, or is
/// incomplete.
final class StoredDatasetMissingException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The stored download could not be checked at all: an unexpected failure,
/// such as a `dataset_state` row that does not name a valid hash. It is
/// treated like any other refusal: the bundled dataset is used.
final class StoredDatasetUnreadableException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The SHA-256 the manifest states is not the SHA-256 of the dataset bytes,
/// or a stored dataset no longer has the hash it was installed with.
final class HashMismatchException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The signed dataset follows a schema major version this app cannot read.
final class SchemaMajorUnsupportedException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The signed dataset follows a newer minor version of the schema than the
/// one this app pins: it may hold keys the vendored schema refuses.
final class SchemaMinorTooNewException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The manifest or the dataset breaks its schema.
final class SchemaViolationException extends DatasetRejectedException {
  /// Creates the exception for the [violations] of the [document] named.
  new(this.document, this.violations)
    : super(
        '$document is not valid: '
        '${violations.take(5).join('; ')}'
        '${violations.length > 5 ? ' and ${violations.length - 5} more' : ''}',
      );

  /// `substances.json` or `manifest.json`.
  final String document;

  /// What breaks the schema.
  final List<SchemaViolation> violations;
}

/// The manifest states another schema version, dataset version or
/// attribution than the signed dataset.
final class ManifestMismatchException extends DatasetRejectedException {
  /// Creates the exception for the [field] that differs.
  new(this.field, String manifest, String signed)
    : super(
        '$field differs: the manifest states $manifest, and substances.json '
        'states $signed',
      );

  /// `schemaVersion`, `datasetVersion` or `attribution`.
  final String field;
}

/// The signed dataset is older than the active or the bundled one. Only
/// "restore the bundled dataset" goes back.
final class DatasetDowngradeException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The manifest asks for a newer app than this one.
final class AppTooOldException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}

/// The release tag and the version inside its signed dataset differ.
final class ReleaseTagMismatchException extends DatasetRejectedException {
  /// Creates the exception.
  const new(super.message);
}
