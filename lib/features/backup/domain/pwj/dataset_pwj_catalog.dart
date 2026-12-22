// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';

/// The active dataset as the mapping of a PsychonautWiki Journal file needs it
/// (docs/adr/0042-pwj-import-mapping.md, Catalog): names and units only, plain
/// data that can be sent to another isolate.
@immutable
final class DatasetPwjCatalog implements PwjCatalog {
  /// Copies what the mapping needs out of [dataset].
  new(SubstanceDataset dataset)
    : _doseUnits = Map.unmodifiable({
        for (final substance in dataset.substances)
          substance.name: List<String>.unmodifiable([
            for (final roa in substance.roas) ?roa.dose?.units,
          ]),
      });

  /// The dose units of each substance, one per route with doses, by name.
  final Map<String, List<String>> _doseUnits;

  /// Only the very name: an alias, or another case, stays as the user's file
  /// has it (ADR 0042, Catalog).
  @override
  String? canonicalName(String name) =>
      _doseUnits.containsKey(name) ? name : null;

  @override
  Iterable<String> doseUnits(String canonicalName) =>
      _doseUnits[canonicalName] ?? const [];
}
