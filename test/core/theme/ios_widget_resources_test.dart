// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/night_palette.dart';

import 'contrast_test.dart' show contrast, graphicsMinimum, textMinimum;

/// The iOS widget is drawn by Swift, which cannot use the tokens and texts of
/// the app (docs/adr/0057-ios-widget-extension.md).
void main() {
  const palette = {
    'night': NightPalette.night,
    'text': NightPalette.text,
    'textSecondary': NightPalette.textSecondary,
    'gold': NightPalette.gold,
    'nowDark': NightPalette.nowDark,
    'dawn': NightPalette.dawn,
    'ink': NightPalette.ink,
    'inkSecondary': NightPalette.inkSecondary,
    'ochre': NightPalette.ochre,
    'nowLight': NightPalette.nowLight,
  };

  test('the widget has the colors of the palette, by the same names', () {
    final source = File('ios/ZadryaWidgets/WidgetColors.swift')
        .readAsStringSync();
    expect(
      {
        for (final match in RegExp(
          r'static let (\w+) = Color\(rgb: 0x([0-9A-F]{6})\)',
        ).allMatches(source))
          match[1]!: int.parse(match[2]!, radix: 16),
      },
      {
        for (final MapEntry(:key, :value) in palette.entries)
          key: value.toARGB32() & 0xFFFFFF,
      },
    );
  });

  test('its texts and strokes can be told from the background', () {
    for (final (background, texts, strokes) in [
      (
        NightPalette.night,
        [NightPalette.text, NightPalette.textSecondary],
        [NightPalette.gold, NightPalette.nowDark],
      ),
      (
        NightPalette.dawn,
        [NightPalette.ink, NightPalette.inkSecondary],
        [NightPalette.ochre, NightPalette.nowLight],
      ),
    ]) {
      for (final text in texts) {
        expect(contrast(text, background), greaterThanOrEqualTo(textMinimum));
      }
      for (final stroke in strokes) {
        expect(
          contrast(stroke, background),
          greaterThanOrEqualTo(graphicsMinimum),
        );
      }
    }
  });

  test('every text it uses is in English and in Spanish, and none is '
      'left over', () {
    final catalog = jsonDecode(
      File('ios/ZadryaWidgets/Localizable.xcstrings').readAsStringSync(),
    ) as Map<String, Object?>;
    final strings = (catalog['strings']! as Map<String, Object?>)
        .cast<String, Map<String, Object?>>();
    final used = {
      for (final file in Directory('ios/ZadryaWidgets').listSync())
        if (file.path.endsWith('.swift'))
          for (final match in RegExp(
            r'"(widget\.\w+)',
          ).allMatches((file as File).readAsStringSync()))
            match[1]!,
    };

    expect(used, {for (final key in strings.keys) key.split(' ').first});
    for (final MapEntry(:key, :value) in strings.entries) {
      final texts = value['localizations']! as Map<String, Object?>;
      expect(texts.keys, unorderedEquals(['en', 'es']), reason: key);
      for (final text in texts.values.cast<Map<String, Object?>>()) {
        final unit = text['stringUnit']! as Map<String, Object?>;
        final shown = unit['value']! as String;
        expect(shown.trim(), isNotEmpty, reason: key);
        // The same number of values as its key.
        expect(
          RegExp(r'%(\d\$)?@').allMatches(shown).length,
          '%@'.allMatches(key).length,
          reason: key,
        );
        expect(shown.toLowerCase(), isNot(contains('consumo')), reason: key);
      }
    }
  });
}
