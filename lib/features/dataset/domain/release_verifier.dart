// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/models/release_manifest.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The schema version this app pins: the vendored `substances.schema.json`.
/// A dataset of another major version, or of a newer minor, is refused.
const supportedSchemaVersion = SemanticVersion(1, 0, 0);

/// The SHA-256 of the exact [bytes], as 64 lowercase hexadecimal characters.
String sha256Hex(List<int> bytes) => const DartSha256()
    .hashSync(bytes)
    .bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

/// The two vendored schemas, compiled.
@immutable
final class DatasetSchemas {
  /// Creates the pair.
  const new({required this.substances, required this.manifest});

  /// Compiles both from their parsed JSON.
  factory fromJson({required Object? substances, required Object? manifest}) =>
      DatasetSchemas(
        substances: JsonSchema.fromJson(substances),
        manifest: JsonSchema.fromJson(manifest),
      );

  /// `substances.schema.json`.
  final JsonSchema substances;

  /// `manifest.schema.json`.
  final JsonSchema manifest;
}

/// The three files of a release, as their exact bytes.
@immutable
final class ReleaseFiles {
  /// Creates the triple.
  const new({
    required this.substances,
    required this.signature,
    required this.manifest,
  });

  /// `substances.json`.
  final Uint8List substances;

  /// `substances.json.sig`.
  final Uint8List signature;

  /// `manifest.json`.
  final Uint8List manifest;
}

/// A dataset that passed every check, read into the models.
@immutable
final class LoadedDataset {
  /// Creates the result.
  const new({required this.dataset, required this.sha256, this.verifiedBy});

  /// The catalog.
  final SubstanceDataset dataset;

  /// SHA-256 of the exact bytes it was read from.
  final String sha256;

  /// The pinned key that signed it; null for the bundled dataset, which is
  /// trusted as part of the app binary.
  final PinnedKey? verifiedBy;
}

/// A verified release: the dataset, the key that signed it, and the
/// manifest's `minAppVersion`, which is not signed (it was only used to
/// refuse).
@immutable
final class VerifiedRelease {
  /// Creates the result.
  const new({required this.loaded, required this.unsignedMinAppVersion});

  /// The verified dataset.
  final LoadedDataset loaded;

  /// The manifest's `minAppVersion`. Unsigned: never a reason to accept.
  final SemanticVersion unsignedMinAppVersion;

  /// The pinned key that signed the release.
  PinnedKey get key => loaded.verifiedBy!;
}

/// Accepts the three files of a downloaded or stored release, or throws a
/// [DatasetRejectedException]. There is no partial acceptance, and nothing
/// here changes the active dataset.
///
/// The checks mirror `verify_release` in Zadrya/Data
/// (`src/zadrya_data/release_check.py`), in its order and strictness, then add
/// the app's own rules of its ADR 3 ("What the app must do"):
/// 1. the signature file decodes to exactly 64 bytes, and Ed25519 over the
///    exact bytes of `substances.json` verifies with one of [pinnedKeys]
///    (small-order keys refused). Until this passes no parser reads the
///    dataset;
/// 2. the manifest is a strict JSON object and states the SHA-256 of those
///    bytes;
/// 3. the manifest is valid against its schema; the signed `schemaVersion` has
///    the supported major and no newer minor than [supportedSchemaVersion];
///    the dataset is valid against its schema;
/// 4. `schemaVersion`, `datasetVersion` and `attribution` of the manifest
///    equal those of the signed dataset;
/// 5. the signed `datasetVersion` is not older than [activeVersion] (when a
///    dataset is active) nor than [bundledVersion];
/// 6. [appVersion] is at least the manifest's `minAppVersion`.
Future<VerifiedRelease> verifyRelease({
  required ReleaseFiles files,
  required List<PinnedKey> pinnedKeys,
  required DatasetSchemas schemas,
  required SemanticVersion appVersion,
  required SemanticVersion bundledVersion,
  SemanticVersion? activeVersion,
}) async {
  // 1. Signature.
  final signature = decodeSignatureFile(files.signature);
  final key = await verifySignature(files.substances, signature, pinnedKeys);

  // 2. Hash.
  final manifestJson = _strictObject(
    files.manifest,
    'manifest.json',
    ManifestFormatException.new,
  );
  final sha256 = sha256Hex(files.substances);
  final stated = manifestJson['sha256'];
  if (stated != sha256) {
    throw HashMismatchException(
      'the manifest states the SHA-256 '
      '${stated is String ? stated : 'no text value'}, and substances.json '
      'has $sha256',
    );
  }

  // 3. Schemas, with the compatibility of the signed schema version.
  _requireValid(schemas.manifest, manifestJson, 'manifest.json');
  final manifest = _read(
    () => ReleaseManifest.fromJson(manifestJson),
    'manifest.json',
    ManifestFormatException.new,
  );
  final signedJson = _strictObject(
    files.substances,
    'substances.json',
    DatasetFormatException.new,
  );
  checkSchemaCompatibility(signedJson);
  _requireValid(schemas.substances, signedJson, 'substances.json');
  final dataset = _read(
    () => SubstanceDataset.fromJson(signedJson),
    'substances.json',
    DatasetFormatException.new,
  );

  // 4. Consistency of the unsigned manifest with the signed bytes.
  if (manifest.schemaVersion != dataset.schemaVersion) {
    throw ManifestMismatchException(
      'schemaVersion',
      '${manifest.schemaVersion}',
      '${dataset.schemaVersion}',
    );
  }
  if (manifest.datasetVersion != dataset.datasetVersion) {
    throw ManifestMismatchException(
      'datasetVersion',
      '${manifest.datasetVersion}',
      '${dataset.datasetVersion}',
    );
  }
  if (!_sameAttribution(manifest.attribution, dataset.attribution)) {
    throw ManifestMismatchException(
      'attribution',
      '${manifest.attribution.map((a) => a.toJson()).toList()}',
      '${dataset.attribution.map((a) => a.toJson()).toList()}',
    );
  }

  // 5. No downgrade, by the signed version.
  final version = dataset.datasetVersion;
  if (activeVersion != null && version < activeVersion) {
    throw DatasetDowngradeException(
      'the release holds dataset $version, older than the active '
      '$activeVersion',
    );
  }
  if (version < bundledVersion) {
    throw DatasetDowngradeException(
      'the release holds dataset $version, older than the bundled '
      '$bundledVersion',
    );
  }

  // 6. The unsigned minimum app version may only refuse.
  if (appVersion < manifest.minAppVersion) {
    throw AppTooOldException(
      'the release needs app ${manifest.minAppVersion}, this is $appVersion',
    );
  }

  return VerifiedRelease(
    loaded: LoadedDataset(dataset: dataset, sha256: sha256, verifiedBy: key),
    unsignedMinAppVersion: manifest.minAppVersion,
  );
}

/// Reads the `manifest.json` of the release whose tag names
/// [releaseVersion], before the dataset is downloaded, and throws a
/// [DatasetRejectedException] when the release cannot be used here
/// (docs/adr/0046-dataset-update-flow.md).
///
/// The manifest is not signed, so this may only refuse early, to spare a
/// download this app would refuse anyway: [verifyRelease] checks everything
/// again on the downloaded files. In order:
/// 1. the manifest is a strict JSON object, valid against its schema;
/// 2. its `datasetVersion` is the version of the tag;
/// 3. its `schemaVersion` has the supported major and no newer minor;
/// 4. [appVersion] is at least its `minAppVersion`.
ReleaseManifest precheckManifest(
  Uint8List bytes, {
  required DatasetSchemas schemas,
  required SemanticVersion releaseVersion,
  required SemanticVersion appVersion,
}) {
  final json = _strictObject(
    bytes,
    'manifest.json',
    ManifestFormatException.new,
  );
  _requireValid(schemas.manifest, json, 'manifest.json');
  final manifest = _read(
    () => ReleaseManifest.fromJson(json),
    'manifest.json',
    ManifestFormatException.new,
  );
  if (manifest.datasetVersion != releaseVersion) {
    throw ReleaseTagMismatchException(
      'the manifest of release $releaseVersion states dataset '
      '${manifest.datasetVersion}',
    );
  }
  checkSchemaCompatibility(json);
  if (appVersion < manifest.minAppVersion) {
    throw AppTooOldException(
      'the release needs app ${manifest.minAppVersion}, this is $appVersion',
    );
  }
  return manifest;
}

/// Reads the bundled dataset, which ships inside the app binary and has no
/// signature (docs/adr/0011-dataset-loading.md): strict JSON, a compatible
/// schema version and the vendored schema, like a download. Throws a
/// [DatasetRejectedException] otherwise.
LoadedDataset loadBundledDataset(Uint8List bytes, DatasetSchemas schemas) {
  final json = _strictObject(
    bytes,
    'substances.json',
    DatasetFormatException.new,
  );
  checkSchemaCompatibility(json);
  _requireValid(schemas.substances, json, 'substances.json');
  return LoadedDataset(
    dataset: _read(
      () => SubstanceDataset.fromJson(json),
      'substances.json',
      DatasetFormatException.new,
    ),
    sha256: sha256Hex(bytes),
  );
}

/// Throws unless the `schemaVersion` of [dataset] has the supported major
/// and no newer minor. A value that is not a version is left to the schema,
/// which refuses it.
void checkSchemaCompatibility(Map<String, Object?> dataset) {
  final value = dataset['schemaVersion'];
  final version = value is String ? SemanticVersion.tryParse(value) : null;
  if (version == null) return;
  if (version.major != supportedSchemaVersion.major) {
    throw SchemaMajorUnsupportedException(
      'the dataset follows schema $version, this app reads major '
      '${supportedSchemaVersion.major} only',
    );
  }
  if (version.minor > supportedSchemaVersion.minor) {
    throw SchemaMinorTooNewException(
      'the dataset follows schema $version, newer than the supported '
      '$supportedSchemaVersion',
    );
  }
}

/// Builds a model from a document that passed its schema. The models are
/// stricter than the schema in one place: a version component above
/// 2^53 - 1, which the schema's pattern allows, cannot be read. Any failure
/// is a typed refusal, never an untyped error.
T _read<T>(
  T Function() build,
  String name,
  DatasetRejectedException Function(String message) error,
) {
  try {
    return build();
  } on Object catch (problem) {
    throw error('$name cannot be read: $problem');
  }
}

Map<String, Object?> _strictObject(
  Uint8List bytes,
  String name,
  DatasetRejectedException Function(String message) error,
) {
  final Object? document;
  try {
    document = parseStrictJson(bytes);
  } on StrictJsonException catch (problem) {
    throw error('$name is not strict JSON: ${problem.message}');
  }
  if (document is! Map<String, Object?>) {
    throw error('$name is not a JSON object');
  }
  return document;
}

void _requireValid(JsonSchema schema, Object? document, String name) {
  final violations = schema.validate(document);
  if (violations.isNotEmpty) throw SchemaViolationException(name, violations);
}

bool _sameAttribution(List<Attribution> a, List<Attribution> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
