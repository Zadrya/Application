// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';

part 'substance_catalog.g.dart';

/// The active dataset with what the substance screens look up in it: the
/// search index and the substances by name. Built once per dataset.
final class SubstanceCatalog {
  /// Indexes [dataset].
  new(this.dataset)
    : search = CatalogSearch(dataset.substances),
      _byName = {for (final s in dataset.substances) s.name: s};

  /// The dataset.
  final SubstanceDataset dataset;

  /// The catalog search (docs/adr/0025-catalog-search-and-substance-screens.md).
  final CatalogSearch search;

  final Map<String, Substance> _byName;

  /// The substance whose canonical name is [name], or null.
  Substance? substance(String name) => _byName[name];
}

/// The catalog of the active dataset.
@Riverpod(keepAlive: true)
Future<SubstanceCatalog> substanceCatalog(Ref ref) async =>
    SubstanceCatalog(await ref.watch(activeDatasetProvider.future));
