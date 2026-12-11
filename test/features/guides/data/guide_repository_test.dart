// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/guides/data/guide_repository.dart';
import 'package:zadrya/features/guides/domain/guide_catalog.dart';
import 'package:zadrya/features/guides/domain/guide_structure.dart';

/// An asset bundle that serves [assets] by key.
final class MapAssetBundle extends CachingAssetBundle {
  new(this.assets);

  final Map<String, String> assets;

  @override
  Future<ByteData> load(String key) async {
    final text = assets[key];
    if (text == null) throw StateError('no asset $key');
    return ByteData.sublistView(utf8.encode(text));
  }
}

String catalogText(String language) => jsonEncode({
  'language': language,
  'guides': [
    {
      'id': 'a',
      'title': 'T',
      'summary': 'S.',
      'blocks': [
        {'paragraph': 'P.'},
      ],
      'sources': [
        {
          'name': 'S',
          'creator': 'C',
          'url': 'https://example.org/s',
          'license': 'CC-BY-SA-4.0',
        },
      ],
    },
  ],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the bundled guides', () {
    final catalogs = {
      for (final language in guideLanguages)
        language: parseGuideCatalog(
          File(guideAsset(language)).readAsStringSync(),
        ),
    };

    test('are written in the language of their file', () {
      for (final MapEntry(key: language, value: catalog) in catalogs.entries) {
        expect(catalog.language, language);
      }
    });

    test('hold the same guides with the same structure in every language '
        '(docs/SPEC.md, MVP functional scope: "Guides: translated harm '
        'reduction content")', () {
      for (final language in guideLanguages.skip(1)) {
        expect(
          guideStructureMismatches(catalogs['en']!, catalogs[language]!),
          isEmpty,
        );
      }
    });

    test('cover the six topics of the spec, in its order (docs/SPEC.md, MVP '
        'functional scope, Guides)', () {
      expect(
        [for (final guide in catalogs['en']!.guides) guide.id],
        [
          'researching-a-substance',
          'drug-checking',
          'volumetric-dosing',
          'routes-of-administration',
          'set-and-setting',
          'emergency',
        ],
      );
    });

    test('credit a source under a license the app can ship', () {
      for (final catalog in catalogs.values) {
        for (final guide in catalog.guides) {
          for (final source in guide.sources) {
            expect(source.license, isIn(['CC-BY-SA-4.0', 'GPL-3.0-or-later']));
          }
        }
      }
    });

    test('are listed in pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final language in guideLanguages) {
        expect(pubspec, contains('- ${guideAsset(language)}'));
      }
    });
  });

  group('GuideRepository', () {
    test('reads the bundled guides through the asset bundle', () async {
      final catalog = await GuideRepository(rootBundle).load('es');
      expect(catalog.language, 'es');
      expect(catalog.guides, hasLength(6));
    });

    test('falls back to English for a language without guides', () async {
      final bundle = MapAssetBundle({guideAsset('en'): catalogText('en')});
      final catalog = await GuideRepository(bundle).load('fr');
      expect(catalog.language, 'en');
      expect(GuideRepository.languageFor('es'), 'es');
      expect(GuideRepository.languageFor('pt'), 'en');
    });

    test('refuses a file written in another language than its name', () {
      final bundle = MapAssetBundle({guideAsset('es'): catalogText('en')});
      expect(
        GuideRepository(bundle).load('es'),
        throwsA(
          isA<GuideFormatException>().having(
            (e) => e.message,
            'message',
            'assets/guides/guides_es.json is written in "en"',
          ),
        ),
      );
    });

    test('refuses a malformed file', () {
      final bundle = MapAssetBundle({guideAsset('en'): '{"language": "en"}'});
      expect(
        GuideRepository(bundle).load('en'),
        throwsA(isA<GuideFormatException>()),
      );
    });
  });
}
