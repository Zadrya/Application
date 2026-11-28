// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/core/theme/night_palette.dart';

/// The font family of the app, bundled in `assets/fonts/inter/`.
const appFontFamily = 'Inter';

/// The color schemes and themes of the "Night" visual direction.
abstract final class AppTheme {
  /// The dark scheme, the primary one (docs/SPEC.md, "Identity").
  static const darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: NightPalette.gold,
    onPrimary: NightPalette.night,
    primaryContainer: NightPalette.goldContainer,
    onPrimaryContainer: NightPalette.onGoldContainer,
    secondary: NightPalette.blue,
    onSecondary: NightPalette.night,
    secondaryContainer: NightPalette.blueContainer,
    onSecondaryContainer: NightPalette.onBlueContainer,
    tertiary: NightPalette.blue,
    onTertiary: NightPalette.night,
    tertiaryContainer: NightPalette.blueContainer,
    onTertiaryContainer: NightPalette.onBlueContainer,
    error: NightPalette.errorDark,
    onError: NightPalette.onErrorDark,
    errorContainer: NightPalette.errorContainerDark,
    onErrorContainer: NightPalette.onErrorContainerDark,
    surface: NightPalette.night,
    onSurface: NightPalette.text,
    onSurfaceVariant: NightPalette.textSecondary,
    surfaceDim: NightPalette.night,
    surfaceBright: NightPalette.surface3,
    surfaceContainerLowest: NightPalette.surface0,
    surfaceContainerLow: NightPalette.surfaceLow,
    surfaceContainer: NightPalette.surface1,
    surfaceContainerHigh: NightPalette.surface2,
    surfaceContainerHighest: NightPalette.surface3,
    outline: NightPalette.outlineDark,
    outlineVariant: NightPalette.outlineVariantDark,
    shadow: NightPalette.black,
    scrim: NightPalette.black,
    inverseSurface: NightPalette.text,
    onInverseSurface: NightPalette.surface1,
    inversePrimary: NightPalette.ochreText,
    surfaceTint: NightPalette.gold,
  );

  /// The light scheme.
  static const lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: NightPalette.ochreText,
    onPrimary: NightPalette.white,
    primaryContainer: NightPalette.ochreContainer,
    onPrimaryContainer: NightPalette.onOchreContainer,
    secondary: NightPalette.blueLight,
    onSecondary: NightPalette.white,
    secondaryContainer: NightPalette.blueLightContainer,
    onSecondaryContainer: NightPalette.ink,
    tertiary: NightPalette.blueLight,
    onTertiary: NightPalette.white,
    tertiaryContainer: NightPalette.blueLightContainer,
    onTertiaryContainer: NightPalette.ink,
    error: NightPalette.errorLight,
    onError: NightPalette.white,
    errorContainer: NightPalette.errorContainerLight,
    onErrorContainer: NightPalette.onErrorContainerLight,
    surface: NightPalette.dawn,
    onSurface: NightPalette.ink,
    onSurfaceVariant: NightPalette.inkSecondary,
    surfaceDim: NightPalette.dawnHighest,
    surfaceBright: NightPalette.dawnBright,
    surfaceContainerLowest: NightPalette.dawnBright,
    surfaceContainerLow: NightPalette.dawnLow,
    surfaceContainer: NightPalette.dawnContainer,
    surfaceContainerHigh: NightPalette.dawnHigh,
    surfaceContainerHighest: NightPalette.dawnHighest,
    outline: NightPalette.outlineLight,
    outlineVariant: NightPalette.outlineVariantLight,
    shadow: NightPalette.black,
    scrim: NightPalette.black,
    inverseSurface: NightPalette.ink,
    onInverseSurface: NightPalette.dawn,
    inversePrimary: NightPalette.gold,
    surfaceTint: NightPalette.ochreText,
  );

  /// The dark theme.
  static final ThemeData dark = _theme(darkScheme);

  /// The light theme.
  static final ThemeData light = _theme(lightScheme);

  static ThemeData _theme(ColorScheme scheme) {
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: appFontFamily,
      scaffoldBackgroundColor: scheme.surface,
      // 48 dp touch targets on every platform (docs/SPEC.md, accessibility).
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
    return base.copyWith(extensions: [FigureStyles.from(base.textTheme)]);
  }
}
