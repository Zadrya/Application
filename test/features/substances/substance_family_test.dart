// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

/// The `bundled` cases of test/fixtures/substances/substance_colors.json: the
/// color family of substances of the bundled dataset.
void main() {
  Map<String, Object?> read(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

  final catalog = SubstanceCatalog(
    SubstanceDataset.fromJson(read('assets/dataset/substances.json')),
  );
  final cases =
      read('test/fixtures/substances/substance_colors.json')['bundled']!
          as List<Object?>;
  for (final c in cases.cast<Map<String, Object?>>()) {
    final name = c['name']! as String;
    test('$name: ${c['expect']}', () {
      expect(catalog.familyOf(name).name, c['expect']);
    });
  }
}
