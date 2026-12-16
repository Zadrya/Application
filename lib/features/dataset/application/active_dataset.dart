// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';

part 'active_dataset.g.dart';

/// The dataset in use: the one `DatasetRepository.loadActive` chose at this
/// start, until the user confirms a new download or restores the bundled
/// dataset (docs/adr/0046-dataset-update-flow.md). Null before the launch is
/// ready and on ports that load no dataset (tests).
@Riverpod(keepAlive: true)
class ChosenDataset extends _$ChosenDataset {
  @override
  ActiveDataset? build() {
    // Only a change of readiness rebuilds it, so a confirmed download or a
    // restore is kept for the whole run.
    if (!ref.watch(_launchReadyProvider)) return null;
    final ports = ref.watch(initializationPortsProvider);
    return ports is PlatformInitializationPorts ? ports.activeDataset : null;
  }

  /// The dataset in use, if one was chosen.
  ActiveDataset? get inUse => state;

  /// Makes [active] the dataset in use, from a confirmation or a restore.
  set inUse(ActiveDataset? active) => state = active;
}

/// Whether the launch is ready; it changes only when readiness does.
@Riverpod(keepAlive: true)
bool _launchReady(Ref ref) =>
    ref.watch(launchControllerProvider) is LaunchReady;

/// The substance catalog the screens show: the active dataset.
///
/// It is the dataset of [chosenDatasetProvider], so a verified download
/// reaches the screens (docs/adr/0046-dataset-update-flow.md). Without one
/// (before the launch is ready) it reads the bundled dataset from the
/// assets, strictly and against the vendored schema, as
/// `DatasetRepository.bundled` does
/// (docs/adr/0025-catalog-search-and-substance-screens.md). Widget tests
/// override it.
@Riverpod(keepAlive: true)
Future<SubstanceDataset> activeDataset(Ref ref) async {
  final chosen = ref.watch(chosenDatasetProvider);
  if (chosen != null) return chosen.loaded.dataset;
  final schemas = await loadVendoredSchemas(rootBundle);
  final bytes = await loadAssetBytes(rootBundle, bundledDatasetAsset);
  return loadBundledDataset(bytes, schemas).dataset;
}
