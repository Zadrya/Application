// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/pinned_keys.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// Asset path of the bundled dataset.
const bundledDatasetAsset = 'assets/dataset/substances.json';

/// Asset path of the vendored dataset schema.
const substancesSchemaAsset = 'assets/dataset/schema/substances.schema.json';

/// Asset path of the vendored manifest schema.
const manifestSchemaAsset = 'assets/dataset/schema/manifest.schema.json';

/// The exact bytes of an asset.
Future<Uint8List> loadAssetBytes(AssetBundle bundle, String key) async {
  final data = await bundle.load(key);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// The vendored schemas, compiled from the app's assets.
Future<DatasetSchemas> loadVendoredSchemas(AssetBundle bundle) async =>
    DatasetSchemas.fromJson(
      substances: parseStrictJson(
        await loadAssetBytes(bundle, substancesSchemaAsset),
      ),
      manifest: parseStrictJson(
        await loadAssetBytes(bundle, manifestSchemaAsset),
      ),
    );

/// The directory of downloaded releases: `dataset/` in Application Support,
/// next to the database and outside the user's documents.
Future<Directory> downloadedDatasetDirectory() async =>
    Directory('${(await getApplicationSupportDirectory()).path}/dataset');

/// The repository the app uses: the bundled dataset and schemas from the
/// assets, downloads in Application Support, the production pinned keys
/// (none yet, so every download is refused) and this app's version.
///
/// The first-launch initialization (UC-01) calls `loadActive` on it at every
/// start. Nothing downloads yet: the download client is wired in UC-13.
Future<DatasetRepository> createDatasetRepository(
  AppDatabase database, {
  AssetBundle? bundle,
  Future<Directory> Function() directory = downloadedDatasetDirectory,
}) async {
  final assets = bundle ?? rootBundle;
  return DatasetRepository(
    database: database,
    store: DatasetFileStore(await directory()),
    bundledBytes: () => loadAssetBytes(assets, bundledDatasetAsset),
    schemas: await loadVendoredSchemas(assets),
    pinnedKeys: productionPinnedKeys,
    appVersion: SemanticVersion.parse(appVersion),
  );
}
