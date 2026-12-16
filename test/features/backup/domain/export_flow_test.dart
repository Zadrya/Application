// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_flow.dart';

/// The export's file name against export_file_names.json, and what its
/// values show when printed (ADR 0045).
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/backup/export_file_names.json').readAsStringSync(),
  ) as Map<String, Object?>;

  group('the file name', () {
    for (final c
        in (fixture['cases']! as List<Object?>).cast<Map<String, Object?>>()) {
      test('${c['name']}', () {
        final [year, month, day, hour, minute] = (c['day']! as List<Object?>)
            .cast<int>();
        expect(
          exportFileName(
            DateTime(year, month, day, hour, minute),
            encrypted: c['encrypted']! as bool,
          ),
          c['expect'],
        );
      });
    }
  });

  test('a printed request never shows the password', () {
    expect(
      const EncryptedExport('correct horse').toString(),
      isNot(contains('horse')),
    );
  });

  test('a printed failure shows the problem and the counts only', () {
    expect(
      ExportFailed(
        ExportProblem.unreadableRows,
        unreadableRows: const {'ingestion': 2},
      ).toString(),
      'ExportFailed(unreadableRows, {ingestion: 2})',
    );
  });
}
