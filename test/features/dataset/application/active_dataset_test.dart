// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

void main() {
  test(
    'reads the bundled dataset from the assets, as the active one',
    () async {
      final container = ProviderContainer();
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
}
