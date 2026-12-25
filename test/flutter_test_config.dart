// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/features/surfaces/data/android_live_display.dart';
import 'package:zadrya/features/surfaces/data/live_activity_channel.dart';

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

/// The channels of the live display (docs/adr/0062-live-display.md). A test
/// reaches one only when it sets a handler of its own.
const List<String> liveDisplayChannels = [
  LiveActivityChannel.channelName,
  AndroidLiveDisplay.channelName,
];

/// Fails each test that asked the system for a live display by accident: the
/// port gives any failure as an answer, so nothing else would tell. A test
/// that starts the app overrides `liveDisplayPortProvider`. A call in a
/// `setUpAll` goes unnoticed: it runs before the guard is there.
void _guardLiveDisplay() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <String>[];
  setUp(() {
    calls.clear();
    for (final name in liveDisplayChannels) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        calls.add('$name: ${call.method}');
        return null;
      });
    }
  });
  tearDown(() => expect(calls, isEmpty, reason: 'the real live display'));
}

/// Loads the bundled Inter and the Material icons before the tests run, and
/// guards the live display.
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
  _guardLiveDisplay();
  await testMain();
}
