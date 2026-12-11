// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/app_theme.dart';

/// The Inter files declared in pubspec.yaml, loaded before every test file.
const interFonts = [
  'assets/fonts/inter/Inter-Regular.ttf',
  'assets/fonts/inter/Inter-Medium.ttf',
  'assets/fonts/inter/Inter-SemiBold.ttf',
  'assets/fonts/inter/Inter-Bold.ttf',
];

/// The Material icon font the Flutter tool bundles with the app
/// (`uses-material-design: true`), as listed in its FontManifest.
const materialIconsFont = 'fonts/MaterialIcons-Regular.otf';

/// Loads the bundled Inter and the Material icons before the tests run.
///
/// Without them, `flutter test` draws every glyph with its square test font.
/// The golden tests need the real typeface and icons, and only the bundled
/// ones: no system font is ever used, so the images do not depend on the
/// machine's fonts.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader(appFontFamily);
  for (final font in interFonts) {
    loader.addFont(rootBundle.load(font));
  }
  await loader.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load(materialIconsFont))).load();
  await testMain();
}
