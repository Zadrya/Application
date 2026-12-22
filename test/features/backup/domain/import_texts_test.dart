// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/import_texts.dart';

import '../merge_cases.dart';

/// Text an import adds to notes and finds again
/// (docs/adr/0041-import-merge-and-replace.md, Added text), against
/// merge_cases.json.
void main() {
  group('holds', () {
    for (final c in jsonList(mergeCases, 'holds')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        expect(
          holdsText(c['notes']! as String, c['text']! as String),
          c['expect'],
        );
      });
    }
  });

  group('holds title', () {
    for (final c in jsonList(mergeCases, 'holdsTitle')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        expect(
          holdsTitle(c['notes']! as String, c['title']! as String),
          c['expect'],
        );
      });
    }
  });

  test('added parts are held, and the notes stay as they are', () {
    const notes = ' mine \n';
    const parts = ['one\r\ntwo', ' ', '  three ', 'one'];
    final result = addToNotes(notes, parts);
    expect(result, ' mine \n\n\none\r\ntwo\n\nthree\n\none');
    for (final part in [notes, ...parts]) {
      expect(holdsText(result, part), isTrue);
    }
    expect(addToNotes(notes, const [' ']), notes);
    expect(addToNotes(' \n', const [' one ']), 'one');
  });
}
