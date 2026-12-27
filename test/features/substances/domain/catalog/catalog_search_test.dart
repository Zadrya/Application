// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/catalog/catalog_search.dart';

final Map<String, Object?> _fixture = jsonDecode(
  File('test/fixtures/substances/catalog_search.json').readAsStringSync(),
) as Map<String, Object?>;

List<String> _strings(Object? list) => [
  for (final item in list! as List<Object?>) item! as String,
];

Substance _substance(Map<String, Object?> json) => Substance(
  name: json['name']! as String,
  aliases: _strings(json['aliases']),
  url: 'https://psychonautwiki.org/wiki/${json['name']}',
  categories: const [],
  classes: SubstanceClasses(
    psychoactive: _strings(json['psychoactive']),
    chemical: const [],
  ),
  roas: const [],
  crossTolerances: const [],
  interactions: const Interactions(dangerous: [], unsafe: [], uncertain: []),
  toxicities: const [],
);

/// A result in the fixture notation: the name, or [name, alias].
Object? _notation(CatalogMatch match) => match.matchedAlias == null
    ? match.substance.name
    : [match.substance.name, match.matchedAlias];

void main() {
  final catalog = CatalogSearch([
    for (final raw in _fixture['catalog']! as List<Object?>)
      _substance(raw! as Map<String, Object?>),
  ]);

  group('CatalogSearch.search', () {
    for (final raw in _fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final own = entry['catalog'] as List<Object?>?;
        final search = own == null
            ? catalog
            : CatalogSearch([
                for (final raw in own) _substance(raw! as Map<String, Object?>),
              ]);
        final results = search.search(
          entry['query']! as String,
          psychoactiveClass: entry['class'] as String?,
        );
        expect(results.map(_notation).toList(), entry['expect']);
      });
    }
  });

  test('classes lists the psychoactive classes in use, sorted '
      '(${(_fixture['classes']! as Map<String, Object?>)['source']})', () {
    final classes = _fixture['classes']! as Map<String, Object?>;
    expect(catalog.classes, classes['expect']);
    expect(catalog.classes.clear, throwsUnsupportedError);
  });

  group('searchSubstances over own names', () {
    final own = _fixture['ownNames']! as Map<String, Object?>;
    for (final raw in own['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final found = searchSubstances(
          entry['query']! as String,
          catalog: CatalogSearch(const []),
          own: _strings(own['names']),
          nameOf: (name) => name,
        );
        expect([...found.exactOwn, ...found.own], entry['expect']);
        expect(found.isEmpty, (entry['expect']! as List<Object?>).isEmpty);
      });
    }
  });

  group('searchSubstances over the catalog and own names', () {
    final together = _fixture['together']! as Map<String, Object?>;
    for (final raw in together['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final found = searchSubstances(
          entry['query']! as String,
          catalog: CatalogSearch([
            // A name, or [name, alias].
            for (final item in entry['catalog']! as List<Object?>)
              _substance({
                'name': item is List<Object?> ? item.first : item,
                'aliases': item is List<Object?>
                    ? item.sublist(1)
                    : <Object?>[],
                'psychoactive': <Object?>[],
              }),
          ]),
          own: _strings(entry['own']),
          nameOf: (name) => name,
        );
        expect(
          found.exactCatalog.map(_notation).toList(),
          entry['exactCatalog'],
        );
        expect(found.exactOwn, entry['exactOwn']);
        expect(found.own, entry['expectOwn']);
        expect(found.catalog.map(_notation).toList(), entry['expectCatalog']);
      });
    }
  });

  test('results are unmodifiable', () {
    expect(catalog.search('').clear, throwsUnsupportedError);
    expect(catalog.search('m').clear, throwsUnsupportedError);
  });

  group('CatalogSearch on the bundled dataset', () {
    final bundled = SubstanceDataset.fromJson(
      jsonDecode(File('assets/dataset/substances.json').readAsStringSync()),
    );
    final search = CatalogSearch(bundled.substances);

    test('an empty query lists every substance once', () {
      final names = search.search('').map((m) => m.substance.name).toList();
      expect(names, hasLength(bundled.substances.length));
      expect(names.toSet(), hasLength(names.length));
    });

    for (final raw in _fixture['bundled']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final first = entry['first']! as List<Object?>;
        final results = search.search(entry['query']! as String);
        expect(results.take(first.length).map(_notation).toList(), first);
      });
    }

    test('answers well under 50 ms on the whole catalog', () {
      // docs/SPEC.md, Non-functional requirements: catalog search result in
      // under 50 ms. A loose bound here; the reference devices are measured
      // in the release checklist.
      final watch = Stopwatch()..start();
      ['k', 'ketamien', 'methamfetamine', 'mush'].forEach(search.search);
      watch.stop();
      expect(watch.elapsedMilliseconds, lessThan(200));
    });
  });
}
