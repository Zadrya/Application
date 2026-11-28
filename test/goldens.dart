// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

/// The logical width of the golden surface: a common phone width.
const goldenWidth = 400.0;

/// Sets a phone-sized test surface at a device pixel ratio of 1, so every
/// golden is rendered at the same size on every machine, and restores the
/// default surface after the test.
void setGoldenSurface(WidgetTester tester, {required double height}) {
  tester.view
    ..physicalSize = Size(goldenWidth, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
