// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// Text styles for numbers that must line up and not jitter as they change:
/// doses and times (docs/SPEC.md, "Identity": Inter with tabular figures).
///
/// Each style is a text theme style with the OpenType `tnum` feature, so every
/// digit has the same advance width.
@immutable
class FigureStyles extends ThemeExtension<FigureStyles> {
  /// Creates the styles.
  const new({required this.doseLarge, required this.dose, required this.time});

  /// Derives the styles from [textTheme], adding tabular figures.
  factory from(TextTheme textTheme) {
    return FigureStyles(
      doseLarge: tabular(textTheme.headlineSmall),
      dose: tabular(textTheme.titleMedium),
      time: tabular(textTheme.bodyMedium),
    );
  }

  /// A prominent dose, such as the total of an experience.
  final TextStyle doseLarge;

  /// A dose in a list or a form.
  final TextStyle dose;

  /// A clock time or a duration.
  final TextStyle time;

  /// The OpenType feature that gives every digit the same width.
  static const tabularFigures = FontFeature.tabularFigures();

  /// [style] with [tabularFigures] added to its font features.
  static TextStyle tabular(TextStyle? style) {
    final features = style?.fontFeatures ?? const <FontFeature>[];
    return (style ?? const TextStyle()).copyWith(
      fontFeatures: [
        ...features.where((feature) => feature.feature != 'tnum'),
        tabularFigures,
      ],
    );
  }

  /// The styles of the closest [Theme].
  // The usual Flutter lookup (Theme.of), not a way to build new styles.
  // ignore: prefer_constructors_over_static_methods
  static FigureStyles of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<FigureStyles>() ??
        FigureStyles.from(theme.textTheme);
  }

  @override
  FigureStyles copyWith({
    TextStyle? doseLarge,
    TextStyle? dose,
    TextStyle? time,
  }) {
    return FigureStyles(
      doseLarge: doseLarge ?? this.doseLarge,
      dose: dose ?? this.dose,
      time: time ?? this.time,
    );
  }

  @override
  FigureStyles lerp(FigureStyles? other, double t) {
    if (other == null) return this;
    return FigureStyles(
      doseLarge: TextStyle.lerp(doseLarge, other.doseLarge, t)!,
      dose: TextStyle.lerp(dose, other.dose, t)!,
      time: TextStyle.lerp(time, other.time, t)!,
    );
  }
}
