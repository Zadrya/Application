// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/pwj/dataset_pwj_catalog.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

import 'pwj_cases.dart';

/// The catalog of the PsychonautWiki Journal mapping over the bundled dataset
/// (docs/adr/0042-pwj-import-mapping.md, Catalog).
void main() {
  final dataset = SubstanceDataset.fromJson(
    parseStrictJson(File('assets/dataset/substances.json').readAsBytesSync()),
  );
  final catalog = DatasetPwjCatalog(dataset);

  group('reference cases', () {
    for (final c in pwjCasesOf('catalog')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final name = catalog.canonicalName(c['substance']! as String);
        expect(name, c['canonicalName']);
        if (name == null) return;
        expect(catalog.doseUnits(name).toSet(), {
          ...c['doseUnits']! as List<Object?>,
        });
      });
    }
  });

  test('every substance of the dataset has its own name and a unit per route '
      'with doses', () {
    for (final substance in dataset.substances) {
      expect(catalog.canonicalName(substance.name), substance.name);
      expect(
        catalog.doseUnits(substance.name),
        hasLength(substance.roas.where((roa) => roa.dose != null).length),
      );
    }
    expect(catalog.doseUnits('Homemade kava'), isEmpty);
  });

  test('it can be sent to another isolate', () async {
    final name = await Isolate.run(() => catalog.canonicalName('MDMA'));
    expect(name, 'MDMA');
  });
}
