// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/night_palette.dart';

import 'contrast_test.dart' show contrast, graphicsMinimum, textMinimum;

/// The iOS widget and the Live Activity are drawn by Swift, which cannot use
/// the tokens and texts of the app (docs/adr/0057-ios-widget-extension.md).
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

  test('what it draws can be told from the background', () {
    final source = File('ios/ZadryaWidgets/WidgetColors.swift')
        .readAsStringSync();
    // The colors by role, as the Swift source gives them to each look.
    Map<String, String> roles(String look) => {
      for (final match in RegExp(r'(\w+): Palette\.(\w+)').allMatches(
        RegExp('static let $look = WidgetColors\\(([^)]*)\\)')
            .firstMatch(source)![1]!,
      ))
        match[1]!: match[2]!,
    };
    for (final look in ['light', 'dark']) {
      final colors = roles(look);
      expect(colors.keys, {
        'background',
        'text',
        'secondaryText',
        'curve',
        'now',
      });
      final background = palette[colors['background']]!;
      for (final MapEntry(key: role, value: name) in colors.entries) {
        if (role == 'background') continue;
        expect(
          contrast(palette[name]!, background),
          greaterThanOrEqualTo(
            role.toLowerCase().endsWith('text') ? textMinimum : graphicsMinimum,
          ),
          reason: '$role in the $look look',
        );
      }
    }
  });

  test('what the Dynamic Island draws can be told from its black', () {
    final source = File('ios/ZadryaWidgets/WidgetColors.swift')
        .readAsStringSync();
    expect(source, contains('static let island = dark\n'));
    const black = Color(0xFF000000);
    for (final text in [NightPalette.text, NightPalette.textSecondary]) {
      expect(contrast(text, black), greaterThanOrEqualTo(textMinimum));
    }
    for (final line in [NightPalette.gold, NightPalette.nowDark]) {
      expect(contrast(line, black), greaterThanOrEqualTo(graphicsMinimum));
    }
  });

  test('the Live Activity has no link, and no name outside of what the widget '
      'draws', () {
    final code = File('ios/ZadryaWidgets/ActiveExperienceLiveActivity.swift')
        .readAsStringSync()
        .replaceAll(RegExp('//.*'), '');
    expect(
      RegExp(
        r'widgetURL|Link\(|Button\(|Toggle\(|\bsubstance\b|\.stroke|\.fill',
      ).allMatches(code).map((match) => match[0]),
      isEmpty,
    );
    // Every look goes through the content that knows when it is out of date.
    expect(
      RegExp(r'context\.(\w+)')
          .allMatches(code)
          .map((match) => match[1])
          .toSet(),
      {'shown'},
    );
    expect(code, contains('state.content(isStale: isStale, at: .now)'));
  });

  test('nothing is drawn weaker than its color, and the tint of the user is '
      'never the color of the curve', () {
    final views = File('ios/ZadryaWidgets/ActiveExperienceView.swift')
        .readAsStringSync();
    final code = [
      views,
      File('ios/ZadryaWidgets/ActiveExperienceWidget.swift').readAsStringSync(),
      File('ios/ZadryaWidgets/ActiveExperienceLiveActivity.swift')
          .readAsStringSync(),
      File('ios/ZadryaWidgets/WidgetColors.swift').readAsStringSync(),
    ].join().replaceAll(RegExp('//.*'), '');

    expect(
      RegExp(
        'opacity|blendMode|brightness|saturation|blur|mask|colorMultiply|'
        r'\.(primary|secondary|tertiary|quaternary)\b',
      ).allMatches(code).map((match) => match[0]),
      isEmpty,
    );
    // Each stroke and fill, in order: the marker, then the four of the curve.
    expect(
      [
        for (final match in RegExp(
          r'\.(?:stroke|fill)\(\s*([\w.]+)',
        ).allMatches(views))
          match[1],
      ],
      ['colors.now', for (var i = 0; i < 4; i++) 'colors.curve'],
    );
    expect(
      RegExp(r'\.stroke\(colors\.now, lineWidth: 1\)\s*\.widgetAccentable\(\)')
          .allMatches(code.replaceAll(RegExp(r'\n\s*\n'), '\n')),
      hasLength(1),
    );
    expect('widgetAccentable'.allMatches(code), hasLength(1));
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
