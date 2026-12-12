// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/guides/domain/guide_catalog.dart';
import 'package:zadrya/features/guides/domain/guide_structure.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/guides/guide_catalog.json').readAsStringSync(),
) as Map<String, Object?>;

String kindOf(GuideBlock block) => switch (block) {
  GuideHeading() => 'heading',
  GuideParagraph() => 'paragraph',
  GuideBullets() => 'bullets',
  GuideSteps() => 'steps',
  GuideLink() => 'link',
};

List<Map<String, Object?>> casesOf(String key) => [
  for (final raw in fixture[key]! as List<Object?>)
    raw! as Map<String, Object?>,
];

void main() {
  group('parseGuideCatalog', () {
    for (final entry in casesOf('parse')) {
      test('${entry['name']} (${entry['source']})', () {
        final text = jsonEncode(entry['input']);
        final expected = entry['expect']! as Map<String, Object?>;
        if (expected.containsKey('error')) {
          expect(
            () => parseGuideCatalog(text),
            throwsA(
              isA<GuideFormatException>().having(
                (e) => e.message,
                'message',
                contains(expected['error']! as String),
              ),
            ),
          );
        } else {
          final catalog = parseGuideCatalog(text);
          expect([
            for (final guide in catalog.guides)
              [
                guide.id,
                [for (final block in guide.blocks) kindOf(block)],
                guide.sources.length,
              ],
          ], expected['guides']);
        }
      });
    }

    test('keeps every text and address as written', () {
      final catalog = parseGuideCatalog(
        jsonEncode(casesOf('parse')[1]['input']),
      );
      expect(catalog.language, 'es');
      final guide = catalog.guide('emergency')!;
      expect(guide.title, 'Emergencias');
      expect(guide.summary, 'Señales.');
      expect((guide.blocks[0] as GuideHeading).text, 'Qué hacer');
      expect((guide.blocks[1] as GuideParagraph).text, 'Texto.');
      expect((guide.blocks[2] as GuideBullets).items, ['Uno.', 'Dos.']);
      expect((guide.blocks[3] as GuideSteps).items, ['Primero.', 'Segundo.']);
      final link = guide.blocks[4] as GuideLink;
      expect(link.label, 'PsychonautWiki');
      expect(
        link.url,
        Uri.parse('https://psychonautwiki.org/wiki/Recovery_position'),
      );
      expect(guide.sources.last.license, 'GPL-3.0-or-later');
      expect(catalog.guide('missing'), isNull);
      expect(
        () => guide.blocks.add(const GuideParagraph('x')),
        throwsUnsupportedError,
      );
    });

    test('refuses text that is not strict JSON', () {
      expect(
        () => parseGuideCatalog('{"language": "en", "language": "es"}'),
        throwsA(
          isA<GuideFormatException>().having(
            (e) => e.toString(),
            'text',
            startsWith('GuideFormatException: not valid JSON'),
          ),
        ),
      );
    });

    test('refuses a blank item and a guide that is not an object', () {
      const source =
          '{"name": "S", "creator": "C", "url": "https://example.org/s", '
          '"license": "CC-BY-SA-4.0"}';
      expect(
        () => parseGuideCatalog(
          '{"language": "en", "guides": [{"id": "a", "title": "T", '
          '"summary": "S.", "blocks": [{"bullets": [" "]}], '
          '"sources": [$source]}]}',
        ),
        throwsA(
          isA<GuideFormatException>().having(
            (e) => e.message,
            'message',
            'guide "a", block 1: "bullets" item 1 is blank',
          ),
        ),
      );
      expect(
        () => parseGuideCatalog('{"language": "en", "guides": [1]}'),
        throwsA(isA<GuideFormatException>()),
      );
    });

    test('sources compare by name, address and license', () {
      final a = GuideSource(
        name: 'S',
        creator: 'C',
        url: Uri.parse('https://example.org/s'),
        license: 'CC-BY-SA-4.0',
      );
      final b = GuideSource(
        name: 'S',
        creator: 'C',
        url: Uri.parse('https://example.org/s'),
        license: 'CC-BY-SA-4.0',
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a.licenseUrl,
        Uri.parse('https://creativecommons.org/licenses/by-sa/4.0/'),
      );
      expect(guideLicenses.keys, ['GPL-3.0-or-later', 'CC-BY-SA-4.0']);
    });

    test('a source built with an unknown license has no license address', () {
      final source = GuideSource(
        name: 'S',
        creator: 'C',
        url: Uri.parse('https://example.org/s'),
        license: 'MIT',
      );
      expect(source.licenseUrl, isNull);
    });
  });

  group('guideStructureMismatches', () {
    for (final entry in casesOf('structure')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          guideStructureMismatches(
            readGuideCatalog(entry['a']),
            readGuideCatalog(entry['b']),
          ),
          entry['expect'],
        );
      });
    }
  });
}
