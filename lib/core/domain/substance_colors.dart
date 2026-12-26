// SPDX-License-Identifier: GPL-3.0-or-later

/// The colors of the substances: the palette, the family of a substance, and
/// the color Zadrya chooses (docs/adr/0066-substance-colors.md).
library;

/// The families of the palette: one for each psychoactive class of the dataset
/// that has a color, and [other].
///
/// The order is the precedence for a substance with several classes: the more
/// specific one first.
enum SubstanceFamily {
  /// Opioids, some of which are stimulants or nootropics too.
  opioid('Opioids'),

  /// Entactogens, most of which are stimulants too.
  entactogen('Entactogen'),

  /// Dissociatives.
  dissociative('Dissociatives'),

  /// Cannabinoids.
  cannabinoid('Cannabinoid'),

  /// Psychedelics.
  psychedelic('Psychedelic'),

  /// Stimulants.
  stimulant('Stimulants'),

  /// Depressants.
  depressant('Depressant'),

  /// Any other class, no class, a custom substance, or one that is not in the
  /// dataset.
  other(null);

  new(this.className);

  /// The class as the dataset writes it, null for [other].
  final String? className;

  /// The categories of the dataset that say depressant when a substance has no
  /// psychoactive class.
  static const _depressantCategories = {
    'depressant',
    'benzodiazepine',
    'barbiturate',
  };

  /// The family of a substance with these classes and categories of the
  /// dataset.
  ///
  /// Only one without a psychoactive class goes by something else: cannabis by
  /// its chemical class, "Cannabinoid", and a depressant by its category. The
  /// other categories are too doubtful for it.
  static SubstanceFamily of({
    Iterable<String> psychoactive = const [],
    Iterable<String> chemical = const [],
    Iterable<String> categories = const [],
  }) {
    if (psychoactive.isNotEmpty) {
      return values.firstWhere(
        (family) => psychoactive.contains(family.className),
        orElse: () => other,
      );
    }
    if (chemical.contains(cannabinoid.className)) return cannabinoid;
    return categories.any(_depressantCategories.contains) ? depressant : other;
  }

  /// The colors of the family, in the order Zadrya gives them out.
  List<SubstanceColor> get colors => [
    for (final color in SubstanceColor.values)
      if (color.family == this) color,
  ];
}

/// The palette: three shades of a hue for each family, each with a value for
/// either theme. Those of the light theme need the ring of `SubstanceDot`: not
/// all reach 3:1 by themselves.
///
/// A color is stored as the value of the dark theme. Its alpha says who chose
/// it: opaque for the user or a file of another app, [_assigned] for Zadrya.
/// Only [argb], [assignedArgb] and [isAssigned] know that.
enum SubstanceColor {
  /// For opioids.
  red(.opioid, 0xFA7E6B, 0xF05846),

  /// For opioids.
  lightRed(.opioid, 0xFFB3A6, 0xFF9180),

  /// For opioids.
  darkRed(.opioid, 0xE14B39, 0xC52012),

  /// For entactogens.
  pink(.entactogen, 0xEE7BB5, 0xE356A2),

  /// For entactogens.
  lightPink(.entactogen, 0xFDADD3, 0xFA8AC2),

  /// For entactogens.
  darkPink(.entactogen, 0xD44996, 0xB8217C),

  /// For dissociatives.
  teal(.dissociative, 0x0EBFC0, 0x05A7A7),

  /// For dissociatives.
  lightTeal(.dissociative, 0x6BDEDE, 0x0ECDCE),

  /// For dissociatives.
  darkTeal(.dissociative, 0x0C9999, 0x027C7C),

  /// For cannabinoids.
  green(.cannabinoid, 0x61C167, 0x2AAF3D),

  /// For cannabinoids.
  lightGreen(.cannabinoid, 0x9DDB9F, 0x71CD76),

  /// For cannabinoids.
  darkGreen(.cannabinoid, 0x11A22F, 0x028321),

  /// For psychedelics.
  violet(.psychedelic, 0xBF8CF5, 0xAE6DEE),

  /// For psychedelics.
  lightViolet(.psychedelic, 0xD8B9FE, 0xCA9BFE),

  /// For psychedelics.
  darkViolet(.psychedelic, 0xA161E0, 0x8840C6),

  /// For stimulants.
  gold(.stimulant, 0xEBAA1F, 0xD89B07),

  /// For stimulants.
  lightGold(.stimulant, 0xF7CB81, 0xF7B83D),

  /// For stimulants.
  darkGold(.stimulant, 0xC18A04, 0xAE7C02),

  /// For depressants.
  blue(.depressant, 0x77A6FF, 0x528DFF),

  /// For depressants.
  lightBlue(.depressant, 0xACCAFE, 0x8BB4FE),

  /// For depressants.
  darkBlue(.depressant, 0x427FF7, 0x2261DD),

  /// For the others.
  grey(.other, 0xA8A7AC, 0x939196),

  /// For the others.
  lightGrey(.other, 0xC9C8CD, 0xB5B3B9),

  /// For the others.
  darkGrey(.other, 0x87858A, 0x6C6B70);

  new(this.family, this._onDark, this._onLight);

  /// The family whose substances get it.
  final SubstanceFamily family;

  final int _onDark;
  final int _onLight;

  static const _chosen = 0xFF000000;
  static const _assigned = 0xFE000000;

  /// What is stored when the user chooses it.
  int get argb => _chosen | _onDark;

  /// What is stored when Zadrya chooses it.
  int get assignedArgb => _assigned | _onDark;

  /// Whether Zadrya chose the stored color [argb], and not the user or
  /// another app.
  static bool isAssigned(int argb) =>
      argb & 0xFF000000 == _assigned && of(argb) != null;

  /// The value of the light theme, opaque.
  int get onLightArgb => 0xFF000000 | _onLight;

  /// The color of the palette stored as [argb], whoever chose it, or null for
  /// another one, which came with a file.
  static SubstanceColor? of(int argb) =>
      values.where((color) => isSame(color.argb, argb)).firstOrNull;

  /// Whether two stored colors are the same, whoever chose them.
  static bool isSame(int a, int b) => a & 0xFFFFFF == b & 0xFFFFFF;

  /// The color for another substance of [family]: the one that the fewest of
  /// the [stored] ones have, whoever chose them, the first when several do.
  static SubstanceColor leastUsed(
    SubstanceFamily family,
    Iterable<int> stored,
  ) {
    int uses(SubstanceColor color) =>
        stored.where((argb) => isSame(color.argb, argb)).length;
    return family.colors.reduce((a, b) => uses(b) < uses(a) ? b : a);
  }
}
