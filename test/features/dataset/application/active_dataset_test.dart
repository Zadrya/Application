// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

import '../../onboarding/fake_initialization_ports.dart';
import '../../substances/presentation/screen_dataset.dart';

void main() {
  test(
    'reads the bundled dataset from the assets, as the active one',
    () async {
      final container = ProviderContainer(
        overrides: [
          initializationPortsProvider.overrideWithValue(
            FakeInitializationPorts(FakeDevice.onboarded()),
          ),
        ],
      );
      addTearDown(container.dispose);

      final dataset = await container.read(activeDatasetProvider.future);

      final raw = jsonDecode(
        File('assets/dataset/substances.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect('${dataset.datasetVersion}', raw['datasetVersion']);
      expect(
        dataset.substances,
        hasLength((raw['substances']! as List).length),
      );

      final catalog = await container.read(substanceCatalogProvider.future);
      expect(catalog.dataset, same(dataset));
      expect(catalog.substance('MDMA')?.name, 'MDMA');
      expect(catalog.substance('Nothing'), isNull);
    },
  );

  test('serves the dataset in use, and follows a change of it', () async {
    final container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(
          FakeInitializationPorts(FakeDevice.onboarded()),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(chosenDatasetProvider, (_, _) {});
    final bundled = await container.read(activeDatasetProvider.future);
    await pumpEventQueue();
    expect(container.read(launchControllerProvider), isA<LaunchReady>());
    // The fake ports load no dataset: the assets' bundled one is read.
    expect(container.read(chosenDatasetProvider), isNull);

    container.read(chosenDatasetProvider.notifier).inUse = ActiveDataset(
      loaded: LoadedDataset(dataset: screenDataset, sha256: 'a' * 64),
      source: DatasetSource.downloaded,
    );
    expect(await container.read(activeDatasetProvider.future), screenDataset);
    expect(screenDataset, isNot(same(bundled)));
    expect(
      container.read(chosenDatasetProvider.notifier).inUse!.source,
      DatasetSource.downloaded,
    );
  });
}
