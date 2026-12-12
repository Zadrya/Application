// SPDX-License-Identifier: GPL-3.0-or-later

/// The custom unit form's text rules (docs/adr/0029-settings-screen.md).
/// A dose per unit is read with `parseDoseText`
/// (`substances/domain/dose/dose_text.dart`), the logging form's rule.
library;

/// [value] as the shortest text that reads back as the same double, with
/// [decimalSeparator]: `150.2`, never `150.199999999999989`, and never
/// rounded to look exact. A whole number has no decimal part, no digit is
/// grouped (a grouping separator could read as a decimal one), and a value
/// outside the accepted range, from an import, keeps its exponent rather
/// than becoming 0 or overflowing.
String formatDosePerUnit(double value, {required String decimalSeparator}) {
  var text = value.toString();
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return text.replaceFirst('.', decimalSeparator);
}

/// [text] trimmed, with every run of white space made one space; null when
/// nothing is left (a custom unit needs a name and a unit).
String? cleanUnitLabel(String text) {
  final cleaned = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.isEmpty ? null : cleaned;
}
