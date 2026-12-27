// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/custom_substance_input.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/journal/custom_substance_input.json').readAsStringSync(),
) as Map<String, Object?>;

Map<String, Object?> section(String name) =>
    fixture[name]! as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String name) =>
    (section(name)['cases']! as List<Object?>).cast();

String typedOf(Map<String, Object?> entry) => switch (entry['repeat']) {
  [final String text, final int times] => text * times,
  _ => entry['typed']! as String,
};

Substance substance(Map<String, Object?> json) => Substance(
  name: json['name']! as String,
  aliases: (json['aliases']! as List<Object?>).cast(),
  url: 'https://psychonautwiki.org/wiki/X',
  categories: const [],
  classes: const SubstanceClasses(psychoactive: [], chemical: []),
  roas: const [],
  crossTolerances: const [],
  interactions: const Interactions(dangerous: [], unsafe: [], uncertain: []),
  toxicities: const [],
);

void main() {
  for (final (name, max, clean, error) in [
    (
      'line',
      maxOwnNameLength,
      cleanOwnLine,
      (String typed, String? stored) =>
          ownLineError(typed, max: maxOwnNameLength, stored: stored),
    ),
    (
      'unit',
      maxOwnUnitLength,
      cleanOwnLine,
      (String typed, String? stored) => ownUnitError(typed, stored: stored),
    ),
    (
      'description',
      maxOwnDescriptionLength,
      cleanOwnDescription,
      (String typed, String? stored) =>
          ownDescriptionError(typed, stored: stored),
    ),
  ]) {
    group('$name reference cases', () {
      test('the limit', () => expect(max, section(name)['max']));

      for (final entry in casesOf(name)) {
        test('${entry['name']} (${entry['source']})', () {
          final typed = typedOf(entry);
          final stored = entry['storedIsTyped'] == true
              ? typed
              : entry['stored'] as String?;
          expect(error(typed, stored)?.name, entry['error']);
          if (entry['cleaned'] case final String cleaned) {
            expect(clean(typed), cleaned);
          }
        });
      }
    });
  }

  test('a name that can be saved is never cut outside the app', () {
    expect(maxOwnNameLength, lessThanOrEqualTo(maxSurfaceNameLength));
  });

  group('ownNamesake reference cases', () {
    final ids = UuidV7();
    final own = [
      for (final name in section('ownNamesake')['own']! as List<Object?>)
        CustomSubstance(id: ids.next(), name: name! as String, units: 'g'),
    ];
    for (final entry in casesOf('ownNamesake')) {
      test('${entry['name']} (${entry['source']})', () {
        final except = entry['exceptIndex'] as int?;
        final found = ownNamesake(
          typedOf(entry),
          own,
          exceptId: except == null ? null : own[except].id,
        );
        expect(found == null ? null : own.indexOf(found), entry['expect']);
      });
    }
  });

  group('catalogNamesakes reference cases', () {
    final catalog = [
      for (final raw
          in section('catalogNamesakes')['catalog']! as List<Object?>)
        substance(raw! as Map<String, Object?>),
    ];
    for (final entry in casesOf('catalogNamesakes')) {
      test('${entry['name']} (${entry['source']})', () {
        final found = catalogNamesakes(typedOf(entry), catalog);
        expect([for (final s in found) s.name], entry['expect']);
      });
    }
  });
}
