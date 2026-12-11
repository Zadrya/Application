// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';

part 'active_dataset.g.dart';

/// The substance catalog the screens show: the active dataset.
///
/// Until UC-13 wires the download, the bundled dataset is the only one that
/// can be active, so this reads it from the assets, strictly and against the
/// vendored schema, as `DatasetRepository.bundled` does
/// (docs/adr/0025-catalog-search-and-substance-screens.md). UC-13 must
/// switch it to the dataset `DatasetRepository.loadActive` chose, so that a
/// downloaded dataset reaches the screens. Widget tests override it.
@Riverpod(keepAlive: true)
Future<SubstanceDataset> activeDataset(Ref ref) async {
  final schemas = await loadVendoredSchemas(rootBundle);
  final bytes = await loadAssetBytes(rootBundle, bundledDatasetAsset);
  return loadBundledDataset(bytes, schemas).dataset;
}
