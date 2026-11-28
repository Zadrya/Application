// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/attribution.dart';
import 'package:zadrya/features/dataset/domain/models/json_reading.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';

/// `manifest.json` of a dataset release (`manifest.schema.json`).
///
/// It is not signed. Its versions and attribution are compared with the
/// signed dataset, its `sha256` with the signed bytes; `minAppVersion` and
/// `date` are protected by nothing, so they may only cause a refusal
/// (Zadrya/Data ADR 3).
@immutable
final class ReleaseManifest {
  /// Creates a manifest.
  const new({
    required this.datasetVersion,
    required this.schemaVersion,
    required this.minAppVersion,
    required this.sha256,
    required this.date,
    required this.attribution,
  });

  /// Reads a manifest from its JSON object, validated against the schema.
  factory fromJson(Object? json) {
    final map = objectOf(json, 'the manifest');
    return ReleaseManifest(
      datasetVersion: SemanticVersion.parse(
        requiredString(map, 'datasetVersion'),
      ),
      schemaVersion: SemanticVersion.parse(
        requiredString(map, 'schemaVersion'),
      ),
      minAppVersion: SemanticVersion.parse(
        requiredString(map, 'minAppVersion'),
      ),
      sha256: requiredString(map, 'sha256'),
      date: requiredString(map, 'date'),
      attribution: requiredList(map, 'attribution', Attribution.fromJson),
    );
  }

  /// Version of the dataset, as the manifest states it.
  final SemanticVersion datasetVersion;

  /// Schema version of the dataset, as the manifest states it.
  final SemanticVersion schemaVersion;

  /// Lowest app version that may use the dataset. Unsigned.
  final SemanticVersion minAppVersion;

  /// SHA-256 of the exact bytes of `substances.json`, lowercase hexadecimal.
  final String sha256;

  /// Release date, YYYY-MM-DD. Unsigned, display only.
  final String date;

  /// Sources of the dataset, as the manifest states them.
  final List<Attribution> attribution;

  /// The JSON object of this manifest.
  Map<String, Object?> toJson() => {
    'datasetVersion': '$datasetVersion',
    'schemaVersion': '$schemaVersion',
    'minAppVersion': '$minAppVersion',
    'sha256': sha256,
    'date': date,
    'attribution': [for (final a in attribution) a.toJson()],
  };
}
