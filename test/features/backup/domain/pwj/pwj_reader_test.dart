// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_reader.dart';

import 'pwj_cases.dart';

/// Reading a PsychonautWiki Journal v11.11 export and the shape check of the
/// format detection (docs/adr/0042-pwj-import-mapping.md, Reading), against
/// pwj_mapping.json.
void main() {
  group('looks like an export', () {
    for (final c in pwjCasesOf('looksLike')) {
      test(c['name']! as String, () {
        expect(looksLikePwjExport(c['input']), c['expect']);
      });
    }
  });

  group('reading', () {
    for (final c in pwjCasesOf('reading')) {
      test(c['name']! as String, () {
        final reading = readPwjExport(pwjBytesOf(c));
        final expected = c['expect']! as Map<String, Object?>;
        if (expected['refusal'] case final String refusal) {
          expect(reading, isA<PwjRefused>());
          final refused = reading as PwjRefused;
          expect(refused.refusal.name, refusal);
          expect(refused.path, expected['path'] ?? '');
        } else {
          expect(reading, isA<PwjRead>(), reason: _describe(reading));
          final export = (reading as PwjRead).export;
          expect(export.experiences, hasLength(expected['experiences']));
        }
      });
    }
  });
}

String _describe(PwjReading reading) => switch (reading) {
  PwjRefused(:final refusal, :final path) => 'refused: $refusal at $path',
  PwjRead() => 'read',
};
