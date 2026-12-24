// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:cryptography/dart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/export_schema_asset.dart';

/// The bundled export schema is the published one (docs/export/, ADR 0040),
/// byte for byte, and pinned: a change to the schema must come with a
/// reviewed change of this hash and, once a release has shipped an export, a
/// new formatVersion.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pinned =
      '6529c397501f6215d7ae655d93637044b0a8a3f69ce222c1d1c8c74d8203bd71';

  String sha256Hex(List<int> bytes) => const DartSha256()
      .hashSync(bytes)
      .bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();

  test('the asset is the published schema, byte for byte', () {
    final asset = File(exportSchemaAsset).readAsBytesSync();
    expect(
      asset,
      File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
    );
    expect(sha256Hex(asset), pinned);
  });

  test('the bundled asset compiles', () async {
    final schema = await loadExportSchema(rootBundle);
    expect(schema.isValid(<String, Object?>{}), isFalse);
  });
}
