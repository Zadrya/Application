// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The published export schema (docs/export/, ADR 0040) against the app's
/// own validator, with the sample exports of test/fixtures/backup/samples/
/// and their expected verdicts (written and checked independently by
/// tool/backup-vectors.py with Python's jsonschema).
void main() {
  const samples = 'test/fixtures/backup/samples';

  Object? read(String path) => parseStrictJson(File(path).readAsBytesSync());

  final schema = JsonSchema.fromJson(
    read('docs/export/zadrya-export-v1.schema.json'),
  );
  final index = read('$samples/samples.json')! as Map<String, Object?>;
  final valid = (index['valid']! as List<Object?>).cast<Map<String, Object?>>();
  final invalid = (index['invalid']! as List<Object?>)
      .cast<Map<String, Object?>>();
  // Refused by a rule of ADR 0040 that the schema cannot state, so the
  // schema itself accepts them (test/features/backup/domain/ checks the rule).
  final refused = (index['refused']! as List<Object?>)
      .cast<Map<String, Object?>>();

  Set<String> filesIn(String directory) => {
    for (final file in Directory('$samples/$directory').listSync())
      if (file is File) '$directory/${file.uri.pathSegments.last}',
  };

  test('the schema uses only keywords the app validator supports', () {
    // JsonSchema.fromJson above refuses any other keyword, a remote
    // reference or another dialect; reaching here means it compiled.
    expect(schema.isValid(<String, Object?>{}), isFalse);
  });

  test('every sample file is listed once, with its source', () {
    expect(valid.map((c) => c['file']).toSet(), filesIn('valid'));
    expect(invalid.map((c) => c['file']).toSet(), filesIn('invalid'));
    expect(refused.map((c) => c['file']).toSet(), filesIn('refused'));
    for (final entry in [...valid, ...invalid, ...refused]) {
      expect(
        entry['source'],
        isA<String>().having((s) => s, 'source', isNotEmpty),
      );
    }
  });

  for (final entry in [...valid, ...refused]) {
    test('accepts ${entry['name']}', () {
      final found = schema.validate(read('$samples/${entry['file']}'));
      expect(found, isEmpty, reason: found.join('\n'));
    });
  }

  for (final entry in invalid) {
    test('refuses ${entry['name']} with ${entry['keyword']}', () {
      final found = schema.validate(read('$samples/${entry['file']}'));
      expect(found.map((v) => (v.path, v.keyword)).toList(), [
        (entry['path'], entry['keyword']),
      ], reason: found.join('\n'));
    });
  }
}
