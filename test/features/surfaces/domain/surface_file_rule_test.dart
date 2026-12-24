// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';
import 'package:zadrya/features/surfaces/domain/surface_file_rule.dart';

import '../surface_fixtures.dart';

void main() {
  final fixture = surfaceFixture('surface_file_steps.json');
  final contents = {
    for (final MapEntry(:key, :value)
        in (fixture['contents']! as Map<String, Object?>).entries)
      key: decodeSurfaceContent(utf8.encode(jsonEncode(value))),
  };
  final cases = entriesOf(fixture, 'cases');

  test('the contents are read as written', () {
    expect([
      for (final c in contents.values)
        if (c is NothingActive) c,
    ], hasLength(1));
  });

  test('every presence and every state of the names has a case', () {
    expect(
      {for (final c in cases) c['presence']},
      {for (final p in WidgetPresence.values) p.name},
    );
    expect(
      {for (final c in cases) c['names']},
      {'visible', 'hidden', 'undecided'},
    );
  });

  group('surfaceStepFor reference cases', () {
    for (final entry in cases) {
      test('${entry['name']} (${entry['source']})', () {
        final step = surfaceStepFor(
          presence: WidgetPresence.values.byName(entry['presence']! as String),
          namesVisible: switch (entry['names']) {
            'visible' => true,
            'hidden' => false,
            _ => null,
          },
          content: switch (entry['content']) {
            null => null,
            final name => contents[name]!,
          },
          file: switch (entry['file']) {
            'unknown' => const FileUnknown(),
            'absent' => const NoFile(),
            final name => FileHolds(contents[name]!),
          },
        );
        switch (entry['expect']) {
          case 'keep':
            expect(step, isA<KeepFile>());
          case 'delete':
            expect(step, isA<DeleteFile>());
          case final name:
            expect((step as WriteFile).content, contents[name]);
        }
      });
    }
  });
}
