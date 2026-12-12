// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:zadrya/features/dataset/domain/strict_json.dart';

/// The reference cases of the PsychonautWiki Journal import
/// (docs/adr/0042-pwj-import-mapping.md).
final Map<String, Object?> pwjCases =
    parseStrictJson(
          File('test/fixtures/backup/pwj_mapping.json').readAsBytesSync(),
        )!
        as Map<String, Object?>;

/// The cases of [section].
List<Map<String, Object?>> pwjCasesOf(String section) =>
    (pwjCases[section]! as List<Object?>).cast<Map<String, Object?>>();

/// The bytes a case reads: `file` (in test/fixtures/backup/pwj/),
/// `inputText` or `input` encoded as JSON.
List<int> pwjBytesOf(Map<String, Object?> c) {
  if (c['file'] case final String file) {
    return File('test/fixtures/backup/pwj/$file').readAsBytesSync();
  }
  if (c['inputText'] case final String text) return utf8.encode(text);
  return utf8.encode(jsonEncode(c['input']));
}
