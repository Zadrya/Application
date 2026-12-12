// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// Asset path of the export schema: a copy of
/// docs/export/zadrya-export-v1.schema.json, kept byte for byte equal and
/// pinned by SHA-256 in test/features/backup/data/export_schema_asset_test.dart
/// (docs/adr/0040-export-file-layout-and-versioning.md, Consequences).
const exportSchemaAsset = 'assets/export/zadrya-export-v1.schema.json';

/// The export schema, compiled from the app's assets.
Future<JsonSchema> loadExportSchema(AssetBundle bundle) async =>
    JsonSchema.fromJson(
      parseStrictJson(await loadAssetBytes(bundle, exportSchemaAsset)),
    );
