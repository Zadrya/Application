// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_ids.dart';

import 'pwj_cases.dart';

/// The ids of imported records (docs/adr/0042-pwj-import-mapping.md,
/// Identifiers), against UUIDv7s computed with Python's hashlib in
/// pwj_mapping.json.
void main() {
  for (final c in pwjCasesOf('ids')) {
    test(c['name']! as String, () {
      final ids = PwjIds(utf8.encode(c['seed']! as String));
      expect(
        ids.id(c['key']! as String, DateTime.parse(c['at']! as String)),
        c['expect'],
      );
    });
  }

  test('the import generator is seeded with the namespace', () {
    final at = DateTime.utc(2024);
    expect(
      PwjIds.import().id('k', at),
      PwjIds(utf8.encode('zadrya/pwj-import/v1')).id('k', at),
    );
  });
}
