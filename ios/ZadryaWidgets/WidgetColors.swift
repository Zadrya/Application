// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The colors of the widget and of the Live Activity, for the look of the
/// system. They are those of
/// lib/core/theme/night_palette.dart, by the same names, which
/// test/core/theme/ios_widget_resources_test.dart checks. In the tinted look the
/// system keeps only their opacity, so all of them are opaque.
struct WidgetColors {
  let background: Color
  let text: Color
  let secondaryText: Color
  let curve: Color
  let now: Color

  init(_ scheme: ColorScheme) {
    self = scheme == .dark ? Self.dark : Self.light
  }

  /// The Dynamic Island is always black.
  static let island = dark

  private static let dark = WidgetColors(
    background: Palette.night, text: Palette.text, secondaryText: Palette.textSecondary,
    curve: Palette.gold, now: Palette.nowDark)
  private static let light = WidgetColors(
    background: Palette.dawn, text: Palette.ink, secondaryText: Palette.inkSecondary,
    curve: Palette.ochre, now: Palette.nowLight)

  private init(background: Color, text: Color, secondaryText: Color, curve: Color, now: Color) {
    self.background = background
    self.text = text
    self.secondaryText = secondaryText
    self.curve = curve
    self.now = now
  }
}

private enum Palette {
  static let night = Color(rgb: 0x0B1026)
  static let text = Color(rgb: 0xECEAF4)
  static let textSecondary = Color(rgb: 0x9AA0BF)
  static let gold = Color(rgb: 0xD4A84A)
  static let nowDark = Color(rgb: 0x6FD8B8)
  static let dawn = Color(rgb: 0xF4EEDF)
  static let ink = Color(rgb: 0x1A1A2E)
  static let inkSecondary = Color(rgb: 0x4E4C5E)
  static let ochre = Color(rgb: 0xA8742A)
  static let nowLight = Color(rgb: 0x17594A)
}

extension Color {
  fileprivate init(rgb: UInt32) {
    self.init(
      .sRGB, red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255,
      blue: Double(rgb & 0xFF) / 255)
  }
}
