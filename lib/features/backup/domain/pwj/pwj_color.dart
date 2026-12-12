// SPDX-License-Identifier: GPL-3.0-or-later

/// The 51 colors of PsychonautWiki Journal v11.11 (`AdaptiveColor`, in
/// `data/room/experiences/entities/AdaptiveColor.kt`), written in its export
/// by constant name. Each has a light and a dark RGB value upstream; Zadrya
/// stores one color, and the import keeps the dark one
/// (docs/adr/0042-pwj-import-mapping.md, Colors).
enum PwjColor {
  /// `RED`.
  red('RED', 0xFFFF453A),

  /// `ORANGE`.
  orange('ORANGE', 0xFFFF9F0A),

  /// `YELLOW`.
  yellow('YELLOW', 0xFFFFD60A),

  /// `GREEN`.
  green('GREEN', 0xFF30D158),

  /// `MINT`.
  mint('MINT', 0xFF66D4CF),

  /// `TEAL`.
  teal('TEAL', 0xFF40C8E0),

  /// `CYAN`.
  cyan('CYAN', 0xFF64D2FF),

  /// `BLUE`.
  blue('BLUE', 0xFF0A84FF),

  /// `INDIGO`.
  indigo('INDIGO', 0xFF5E5CE6),

  /// `PURPLE`.
  purple('PURPLE', 0xFFBF5AF2),

  /// `PINK`.
  pink('PINK', 0xFFFF375F),

  /// `BROWN`.
  brown('BROWN', 0xFFAC8E68),

  /// `FIRE_ENGINE_RED`.
  fireEngineRed('FIRE_ENGINE_RED', 0xFFED2B2A),

  /// `CORAL`.
  coral('CORAL', 0xFFFF8379),

  /// `TOMATO`.
  tomato('TOMATO', 0xFFFF6347),

  /// `CINNABAR`.
  cinnabar('CINNABAR', 0xFFE32400),

  /// `RUST`.
  rust('RUST', 0xFFC7513A),

  /// `ORANGE_RED`.
  orangeRed('ORANGE_RED', 0xFFFF4500),

  /// `AUBURN`.
  auburn('AUBURN', 0xFFD95000),

  /// `SADDLE_BROWN`.
  saddleBrown('SADDLE_BROWN', 0xFFBF5F19),

  /// `DARK_ORANGE`.
  darkOrange('DARK_ORANGE', 0xFFFF8C00),

  /// `DARK_GOLD`.
  darkGold('DARK_GOLD', 0xFFA96800),

  /// `KHAKI`.
  khaki('KHAKI', 0xFFCBB789),

  /// `BRONZE`.
  bronze('BRONZE', 0xFFA77B00),

  /// `GOLD`.
  gold('GOLD', 0xFFFFD700),

  /// `OLIVE`.
  olive('OLIVE', 0xFF8D8600),

  /// `OLIVE_DRAB`.
  oliveDrab('OLIVE_DRAB', 0xFF9AA60E),

  /// `DARK_OLIVE_GREEN`.
  darkOliveGreen('DARK_OLIVE_GREEN', 0xFF69853A),

  /// `MOSS_GREEN`.
  mossGreen('MOSS_GREEN', 0xFF669C35),

  /// `LIME_GREEN`.
  limeGreen('LIME_GREEN', 0xFF00FF00),

  /// `LIME`.
  lime('LIME', 0xFF32CD32),

  /// `FOREST_GREEN`.
  forestGreen('FOREST_GREEN', 0xFF228B22),

  /// `SEA_GREEN`.
  seaGreen('SEA_GREEN', 0xFF2E8B57),

  /// `JUNGLE_GREEN`.
  jungleGreen('JUNGLE_GREEN', 0xFF038858),

  /// `LIGHT_SEA_GREEN`.
  lightSeaGreen('LIGHT_SEA_GREEN', 0xFF20B2AA),

  /// `DARK_TURQUOISE`.
  darkTurquoise('DARK_TURQUOISE', 0xFF00CED1),

  /// `DODGER_BLUE`.
  dodgerBlue('DODGER_BLUE', 0xFF1E90FF),

  /// `ROYAL_BLUE`.
  royalBlue('ROYAL_BLUE', 0xFF4875FB),

  /// `DEEP_LAVENDER`.
  deepLavender('DEEP_LAVENDER', 0xFF874EFE),

  /// `BLUE_VIOLET`.
  blueViolet('BLUE_VIOLET', 0xFFA649FC),

  /// `DARK_VIOLET`.
  darkViolet('DARK_VIOLET', 0xFFA24CD2),

  /// `HELIOTROPE`.
  heliotrope('HELIOTROPE', 0xFF975DAF),

  /// `BYZANTIUM`.
  byzantium('BYZANTIUM', 0xFFBE38F3),

  /// `MAGENTA`.
  magenta('MAGENTA', 0xFFFF00FF),

  /// `DARK_MAGENTA`.
  darkMagenta('DARK_MAGENTA', 0xFFD900D9),

  /// `FUCHSIA`.
  fuchsia('FUCHSIA', 0xFFD64492),

  /// `DEEP_PINK`.
  deepPink('DEEP_PINK', 0xFFFF1493),

  /// `GRAYISH_MAGENTA`.
  grayishMagenta('GRAYISH_MAGENTA', 0xFFA16080),

  /// `HOT_PINK`.
  hotPink('HOT_PINK', 0xFFFF69B4),

  /// `JAZZBERRY_JAM`.
  jazzberryJam('JAZZBERRY_JAM', 0xFFE63B7A),

  /// `MAROON`.
  maroon('MAROON', 0xFFBB5263);

  new(this.constantName, this.argb);

  /// The name v11.11 writes.
  final String constantName;

  /// The dark-theme value of v11.11, as 0xAARRGGBB.
  final int argb;

  /// The color written as [name], or null when v11.11 does not know it.
  static PwjColor? parse(String name) {
    for (final color in values) {
      if (color.constantName == name) return color;
    }
    return null;
  }
}
