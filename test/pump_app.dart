// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';

/// Pumps the whole app in a fresh ProviderScope, with the system language,
/// brightness and text scale given, and restores the defaults after the test.
Future<void> pumpApp(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) async {
  final dispatcher = tester.platformDispatcher
    ..localesTestValue = [locale]
    ..platformBrightnessTestValue = brightness
    ..textScaleFactorTestValue = textScale;
  addTearDown(dispatcher.clearAllTestValues);
  await tester.pumpWidget(const ProviderScope(child: ZadryaApp()));
  await tester.pumpAndSettle();
}
