// SPDX-License-Identifier: GPL-3.0-or-later

/// The custom unit form's text rules (docs/adr/0029-settings-screen.md).
/// A dose per unit is read with `parseDoseText`
/// (`substances/domain/dose/dose_text.dart`), the logging form's rule.
library;

/// [text] trimmed, with every run of white space made one space; null when
/// nothing is left (a custom unit needs a name and a unit).
String? cleanUnitLabel(String text) {
  final cleaned = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.isEmpty ? null : cleaned;
}
