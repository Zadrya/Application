// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

Map<String, Object?> _read(String path) =>
    parseStrictJson(File(path).readAsBytesSync())! as Map<String, Object?>;

List<Map<String, Object?>> _listOf(Map<String, Object?> file, String key) =>
    (file[key]! as List<Object?>).cast<Map<String, Object?>>();

/// The cases of [section] of detection_cases.json
/// (docs/adr/0048-import-detection-and-reading.md).
List<Map<String, Object?>> detectionCasesOf(String section) =>
    _listOf(_read('test/fixtures/backup/detection_cases.json'), section);

/// The file of a `detection` case.
Uint8List detectionBytesOf(Map<String, Object?> c) => switch (c) {
  {'text': final String text} => utf8.encode(text),
  {'base64': final String encoded} => base64.decode(encoded),
  {'file': final String path} => File(path).readAsBytesSync(),
  _ => utf8.encode(jsonEncode(c['json'])),
};

/// The container_vectors.json file called [name].
Uint8List containerNamed(String name) {
  final vectors = _read('test/fixtures/backup/container_vectors.json');
  final found = [
    ..._listOf(vectors, 'valid'),
    ..._listOf(vectors, 'invalid'),
  ].singleWhere((c) => c['name'] == name);
  return base64.decode(found['fileBase64']! as String);
}

/// [refusal] as the cases write it.
Map<String, Object?> refusalView(ImportRefusal refusal) => {
  'refusal': refusal.kind.name,
  'reason': ?refusal.reason,
  'path': ?refusal.path,
};
