// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

import 'features/onboarding/fake_initialization_ports.dart';

/// Pumps the whole app in a fresh ProviderScope, with the system language,
/// brightness and text scale given, and restores the defaults after the test.
///
/// The app starts on [ports] (a [FakeInitializationPorts]), by default over a
/// device whose onboarding is complete, so it opens on the tabs. Pass a
/// fresh [FakeDevice] to go through the first launch.
Future<void> pumpApp(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  FakeInitializationPorts? ports,
  bool settle = true,
}) async {
  final dispatcher = tester.platformDispatcher
    ..localesTestValue = [locale]
    ..platformBrightnessTestValue = brightness
    ..textScaleFactorTestValue = textScale;
  addTearDown(dispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        initializationPortsProvider.overrideWithValue(
          ports ?? FakeInitializationPorts(FakeDevice.onboarded()),
        ),
      ],
      child: const ZadryaApp(),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}
