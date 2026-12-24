// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/night_palette.dart';

/// The systems draw the launch screens without Dart, so their colors are
/// written again in the native files (ADR 0059).
void main() {
  const res = 'android/app/src/main/res';
  const looks = {'': NightPalette.dawn, '-night': NightPalette.night};

  /// What [values] sets [item] to in the theme of the launch.
  String? launchItem(String values, String item) {
    final styles = File('$res/$values/styles.xml').readAsStringSync();
    final launch = RegExp(
      '<style name="LaunchTheme".*?</style>',
      dotAll: true,
    ).firstMatch(styles)![0]!;
    return RegExp('"android:$item">(.*?)<').firstMatch(launch)?[1];
  }

  for (final MapEntry(key: look, value: color) in looks.entries) {
    test('Android launches on the background of the app (values$look)', () {
      // The splash of Android 12 does not see a literal.
      const reference = '@color/launch_background';
      expect(launchItem('values$look', 'windowBackground'), reference);
      for (final item in ['windowBackground', 'windowSplashScreenBackground']) {
        expect(launchItem('values$look-v31', item), reference);
      }
      final defined = RegExp(
        '<color name="launch_background">#([0-9A-F]{8})</color>',
      ).firstMatch(File('$res/values$look/launch.xml').readAsStringSync());
      expect(Color(int.parse(defined![1]!, radix: 16)), color);
    });
  }

  test('nothing else defines the color or the theme on Android', () {
    List<String> defining(String text) => [
      for (final file in Directory(res).listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.xml') &&
            file.readAsStringSync().contains(text))
          file.path.replaceAll(r'\', '/'),
    ]..sort();
    expect(defining('<color name="launch_background"'), [
      '$res/values-night/launch.xml',
      '$res/values/launch.xml',
    ]);
    expect(defining('<style name="LaunchTheme"'), [
      '$res/values-night-v31/styles.xml',
      '$res/values-night/styles.xml',
      '$res/values-v31/styles.xml',
      '$res/values/styles.xml',
    ]);
  });

  test('iOS launches on the background of the app', () {
    expect(
      File('ios/Runner/Base.lproj/LaunchScreen.storyboard').readAsStringSync(),
      contains('<color key="backgroundColor" name="LaunchBackground"/>'),
    );
    final contents = jsonDecode(
      File(
        'ios/Runner/Assets.xcassets/LaunchBackground.colorset/'
        'Contents.json',
      ).readAsStringSync(),
    ) as Map<String, Object?>;
    final colors = {
      for (final entry
          in (contents['colors']! as List).cast<Map<String, Object?>>())
        switch (entry['appearances']) {
          [{'appearance': 'luminosity', 'value': final String look}] => look,
          _ => 'any',
        }: entry['color']! as Map<String, Object?>,
    };
    Color color(String look) {
      expect(colors[look]!['color-space'], 'srgb');
      final parts = colors[look]!['components']! as Map<String, Object?>;
      int part(String name) => int.parse(parts[name]! as String);
      expect(parts['alpha'], '1.000');
      return Color.fromARGB(255, part('red'), part('green'), part('blue'));
    }

    expect(colors.keys, {'any', 'dark'});
    expect(color('any'), NightPalette.dawn);
    expect(color('dark'), NightPalette.night);
  });
}
