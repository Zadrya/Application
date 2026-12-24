// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/night_palette.dart';

/// The Android widget is drawn from XML resources, which cannot use the tokens
/// and texts of the app (docs/adr/0058-android-widget.md).
void main() {
  /// The names and values of the [type] resources in the XML [source].
  Map<String, String> resources(String type, String source) => {
    for (final match in RegExp(
      '<$type name="([^"]+)"[^>]*>([^<]*)</$type>',
    ).allMatches(source))
      match[1]!: match[2]!,
  };

  String hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}'
          .toUpperCase();

  test('the widget has the colors of the light and the dark palette', () {
    final light = File('android/app/src/main/res/values/widget.xml');
    final dark = File('android/app/src/main/res/values-night/widget.xml');

    // contrast_test.dart checks both pairs.
    expect(resources('color', light.readAsStringSync()), {
      'widget_background': hex(NightPalette.dawn),
      'widget_text': hex(NightPalette.ink),
    });
    expect(resources('color', dark.readAsStringSync()), {
      'widget_background': hex(NightPalette.night),
      'widget_text': hex(NightPalette.text),
    });
  });

  // Android 16 and later offer a widget on the lock screen, where anyone can
  // read it, unless it refuses with not_keyguard.
  test('no widget is offered on the lock screen', () {
    final providers = {
      for (final entry in Directory(
        'android/app/src',
      ).listSync(recursive: true))
        if (entry is File && entry.path.endsWith('.xml'))
          if (entry.readAsStringSync() case final source
              when source.contains('<appwidget-provider'))
            entry.uri.pathSegments.last: [
              for (final match in RegExp(
                'android:widgetCategory="([^"]*)"',
              ).allMatches(source))
                match[1],
            ],
    };
    expect(providers, {
      'experience_widget.xml': ['home_screen|not_keyguard'],
    });
  });

  test('every text but the brand is in English and in Spanish', () {
    final english = resources(
      'string',
      File('android/app/src/main/res/values/strings.xml').readAsStringSync(),
    );
    final spanish = resources(
      'string',
      File('android/app/src/main/res/values-es/strings.xml').readAsStringSync(),
    );

    expect(english.remove('app_name'), 'Zadrya');
    expect(english, contains('widget_label'));
    expect(spanish.keys, unorderedEquals(english.keys));
  });
}
