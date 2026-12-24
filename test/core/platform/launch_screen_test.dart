// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/night_palette.dart';

/// The systems draw the launch screens without Dart, so their color is written
/// again in the native files (ADR 0059).
void main() {
  for (final values in ['values', 'values-night']) {
    test('Android launches on the night background ($values)', () {
      final styles = File('android/app/src/main/res/$values/styles.xml')
          .readAsStringSync();
      final launch = RegExp(
        '<style name="LaunchTheme".*?</style>',
        dotAll: true,
      ).firstMatch(styles)![0]!;
      final color = RegExp('"android:windowBackground">#([0-9A-F]{8})<')
          .firstMatch(launch)![1]!;
      expect(Color(int.parse(color, radix: 16)), NightPalette.night);
    });
  }

  test('iOS launches on the night background', () {
    final storyboard = File('ios/Runner/Base.lproj/LaunchScreen.storyboard')
        .readAsStringSync();
    final color = RegExp(
      '<color key="backgroundColor" red="(.*?)" green="(.*?)" blue="(.*?)" '
      'alpha="1" colorSpace="custom" customColorSpace="sRGB"/>',
    ).firstMatch(storyboard)!;
    int channel(int group) => (double.parse(color[group]!) * 255).round();
    expect(
      Color.fromARGB(255, channel(1), channel(2), channel(3)),
      NightPalette.night,
    );
  });
}
