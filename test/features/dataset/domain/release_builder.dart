// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

import 'signing_helpers.dart';

/// The vendored schemas, compiled from the files on disk.
DatasetSchemas vendoredSchemas() => DatasetSchemas.fromJson(
  substances: parseStrictJson(
    File('assets/dataset/schema/substances.schema.json').readAsBytesSync(),
  ),
  manifest: parseStrictJson(
    File('assets/dataset/schema/manifest.schema.json').readAsBytesSync(),
  ),
);

/// The minimal valid dataset of the schema fixtures, as a JSON map.
Map<String, Object?> minimalDataset({
  String datasetVersion = '1.0.0',
  String schemaVersion = '1.0.0',
}) {
  final json =
      parseStrictJson(
            File('test/fixtures/dataset/schema/substances/valid/minimal.json')
                .readAsBytesSync(),
          )!
          as Map<String, Object?>;
  return {
    ...json,
    'datasetVersion': datasetVersion,
    'schemaVersion': schemaVersion,
  };
}

/// Encodes JSON as a release would publish it.
Uint8List encode(Object? json) =>
    utf8.encode('${const JsonEncoder.withIndent('  ').convert(json)}\n');

/// The manifest of [substances], as the release workflow builds it, with
/// [overrides] applied.
Map<String, Object?> manifestFor(
  Uint8List substances, {
  String minAppVersion = '0.1.0',
  Map<String, Object?> overrides = const {},
}) {
  // A release of bytes that are not a dataset gets its fields from overrides.
  Map<String, Object?> document;
  try {
    document = parseStrictJson(substances)! as Map<String, Object?>;
  } on StrictJsonException {
    document = const {};
  }
  return {
    'datasetVersion': document['datasetVersion'],
    'schemaVersion': document['schemaVersion'],
    'minAppVersion': minAppVersion,
    'sha256': sha256Hex(substances),
    'date': '2026-11-28',
    'attribution': document['attribution'],
    ...overrides,
  };
}

/// A complete release of [substances] signed by [signer].
Future<ReleaseFiles> signedRelease(
  TestSigner signer,
  Uint8List substances, {
  String minAppVersion = '0.1.0',
  Map<String, Object?> manifestOverrides = const {},
}) async => ReleaseFiles(
  substances: substances,
  signature: await signer.signatureFile(substances),
  manifest: encode(
    manifestFor(
      substances,
      minAppVersion: minAppVersion,
      overrides: manifestOverrides,
    ),
  ),
);
