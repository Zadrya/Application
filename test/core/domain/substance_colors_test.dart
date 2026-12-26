// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/domain/substance_colors.dart';

/// The reference cases of test/fixtures/substances/substance_colors.json. Its
/// `bundled` cases are in substance_family_test.dart.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/substances/substance_colors.json').readAsStringSync(),
  ) as Map<String, Object?>;
  List<Map<String, Object?>> cases(String key) =>
      (fixture[key]! as List<Object?>).cast();
  List<String> strings(Object? list) => (list! as List<Object?>).cast();
  int hex(Object? argb) => int.parse(argb! as String, radix: 16);

  group('the family of a substance', () {
    for (final c in cases('families')) {
      test(c['name']! as String, () {
        final family = SubstanceFamily.of(
          psychoactive: strings(c['psychoactive']),
          chemical: strings(c['chemical']),
          categories: strings(c['categories']),
        );
        expect(family.name, c['expect']);
      });
    }
  });

  group('the color of the next substance', () {
    for (final c in cases('leastUsed')) {
      test(c['name']! as String, () {
        final color = SubstanceColor.leastUsed(
          SubstanceFamily.values.byName(c['family']! as String),
          strings(c['stored']).map(hex),
        );
        expect(color.name, c['expect']);
      });
    }
  });

  group('a stored color', () {
    for (final c in cases('stored')) {
      test(c['name']! as String, () {
        final argb = hex(c['argb']);
        expect(SubstanceColor.of(argb)?.name, c['color']);
        expect(SubstanceColor.isAssigned(argb), c['isAssigned']);
      });
    }
  });

  group('the colors of the curves of a timeline', () {
    for (final c in cases('curves')) {
      test(c['name']! as String, () {
        final stored = (c['stored']! as Map<String, Object?>).map(
          (substance, argb) => MapEntry(substance, hex(argb)),
        );
        final colors = SubstanceColor.ofCurves(
          strings(c['substances']),
          stored,
        );
        expect(
          colors.map((argb) => argb?.toRadixString(16).toUpperCase()),
          c['expect'],
        );
      });
    }
  });

  test('every family has three shades, all different in each theme', () {
    for (final family in SubstanceFamily.values) {
      expect(family.colors, hasLength(3), reason: family.name);
    }
    const colors = SubstanceColor.values;
    expect(colors.map((c) => c.argb).toSet(), hasLength(24));
    expect(colors.map((c) => c.onLightArgb).toSet(), hasLength(24));
    expect(colors.map((c) => c.strokeOnLightArgb).toSet(), hasLength(24));
    for (final color in colors) {
      expect(SubstanceColor.isAssigned(color.argb), isFalse);
      expect(SubstanceColor.isAssigned(color.assignedArgb), isTrue);
      expect(SubstanceColor.of(color.assignedArgb), color);
    }
  });
}
