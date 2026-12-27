// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/painting.dart';

/// The colors of the "Night" visual direction (docs/SPEC.md, "Identity").
///
/// The first group holds the spec's values exactly. The second group is
/// derived from them for the Material color roles the spec does not name; each
/// derived value says why it exists, and docs/adr/0007-night-theme-tokens.md
/// records the choices. `test/core/theme/contrast_test.dart` checks every text
/// and background pair the themes use against WCAG AA.
abstract final class NightPalette {
  // Spec values: dark palette (primary).

  /// Dark background.
  static const night = Color(0xFF0B1026);

  /// First dark surface.
  static const surface1 = Color(0xFF141B3A);

  /// Second dark surface.
  static const surface2 = Color(0xFF1C2550);

  /// Text on the dark palette.
  static const text = Color(0xFFECEAF4);

  /// Secondary text on the dark palette.
  static const textSecondary = Color(0xFF9AA0BF);

  /// Gold accent.
  static const gold = Color(0xFFD4A84A);

  /// Blue accent. As text it reaches AA only on [night] and [surface1], so the
  /// themes use it for fills and graphics (3.53:1 or more on every dark
  /// surface), never for text on surfaces.
  static const blue = Color(0xFF4C7DFF);

  // Spec values: light palette.

  /// Light background.
  static const dawn = Color(0xFFF4EEDF);

  /// Ink (text) on the light palette.
  static const ink = Color(0xFF1A1A2E);

  /// Ochre accent, for graphics and large shapes only (WCAG 1.4.11, 3:1), never
  /// for text, which uses [ochreText]. It reaches 3:1 on [dawn], [dawnBright],
  /// [dawnLow] and [dawnContainer] (3.10:1 to 3.78:1), but not on [dawnHigh]
  /// or [dawnHighest] (2.90:1 and 2.72:1), so it is never drawn on those.
  static const ochre = Color(0xFFA8742A);

  // Derived values: dark palette.

  /// The lowest dark surface, one step below [night].
  static const surface0 = Color(0xFF070B1C);

  /// Between [night] and [surface1].
  static const surfaceLow = Color(0xFF0F1530);

  /// The highest dark surface, one step above [surface2].
  static const surface3 = Color(0xFF232D5E);

  /// Container of the gold accent (filled tonal elements).
  static const goldContainer = Color(0xFF3D3215);

  /// Text on [goldContainer].
  static const onGoldContainer = Color(0xFFF3DDA6);

  /// Container of the blue accent (selected navigation destination).
  static const blueContainer = Color(0xFF1F3270);

  /// Text on [blueContainer].
  static const onBlueContainer = Color(0xFFDCE4FF);

  /// Borders on the dark palette: 3:1 or more on every dark surface.
  static const outlineDark = Color(0xFF7A80A0);

  /// Dividers on the dark palette (decorative, no contrast requirement).
  static const outlineVariantDark = Color(0xFF2A3466);

  /// Error on the dark palette (Material baseline tone 80).
  static const errorDark = Color(0xFFFFB4AB);

  /// Text on [errorDark].
  static const onErrorDark = Color(0xFF690005);

  /// Error container on the dark palette.
  static const errorContainerDark = Color(0xFF93000A);

  /// Text on [errorContainerDark].
  static const onErrorContainerDark = Color(0xFFFFDAD6);

  // Derived values: light palette.

  /// Ochre darkened at the same hue until it reaches AA as text on every
  /// light surface and under white text: the light theme's primary color.
  static const ochreText = Color(0xFF7A5218);

  /// The lightest light surface, above [dawn].
  static const dawnBright = Color(0xFFFBF7EE);

  /// Light surfaces below [dawn], from low to highest.
  static const dawnLow = Color(0xFFEFE8D6);

  /// See [dawnLow].
  static const dawnContainer = Color(0xFFE9E1CD);

  /// See [dawnLow].
  static const dawnHigh = Color(0xFFE3DAC4);

  /// See [dawnLow].
  static const dawnHighest = Color(0xFFDDD3BB);

  /// Secondary text on the light palette.
  static const inkSecondary = Color(0xFF4E4C5E);

  /// Container of the ochre accent.
  static const ochreContainer = Color(0xFFF3DDB0);

  /// Text on [ochreContainer].
  static const onOchreContainer = Color(0xFF3A2608);

  /// The blue accent darkened for the light palette, where [blue] would not
  /// reach AA under white text.
  static const blueLight = Color(0xFF2F4FB8);

  /// Container of [blueLight] (selected navigation destination).
  static const blueLightContainer = Color(0xFFDCE2F7);

  /// Borders on the light palette: 3:1 or more on every light surface.
  static const outlineLight = Color(0xFF6E6A5A);

  /// Dividers on the light palette (decorative, no contrast requirement).
  static const outlineVariantLight = Color(0xFFCFC6B0);

  /// Error on the light palette: the Material baseline red, darkened until it
  /// reaches AA as text on the darkest light surface.
  static const errorLight = Color(0xFFA8171A);

  /// Error container on the light palette.
  static const errorContainerLight = Color(0xFFFFDAD6);

  /// Text on [errorContainerLight].
  static const onErrorContainerLight = Color(0xFF410002);

  // Derived values: the now line of the iOS widget, whose curve is gold
  // (ios/ZadryaWidgets/WidgetColors.swift). In the app it is the text color:
  // a teal would look like a substance (docs/adr/0066-substance-colors.md).

  /// The now line of the widget on the dark palette, 7.58:1 or more on every
  /// dark surface.
  static const nowDark = Color(0xFF6FD8B8);

  /// The now line of the widget on the light palette: the same teal,
  /// darkened to 5.50:1 or more on every light surface.
  static const nowLight = Color(0xFF17594A);

  /// White, text on the light palette's filled accents.
  static const white = Color(0xFFFFFFFF);

  /// Black, for shadows and scrims.
  static const black = Color(0xFF000000);
}
