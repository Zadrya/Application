// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';

/// Why a typed dose per unit is refused (docs/adr/0029-settings-screen.md).
enum DosePerUnitError {
  /// Not digits with at most one decimal separator of the language, or too
  /// large to store.
  notANumber,

  /// Zero: every dose counted in the unit would read as nothing. An unknown
  /// dose is left empty instead.
  zero,
}

/// What a typed dose per unit means.
@immutable
sealed class DosePerUnitInput {
  const new();
}

/// Left empty: the dose of one unit is unknown.
final class UnknownDosePerUnit extends DosePerUnitInput {
  /// Creates the result.
  const new();

  @override
  bool operator ==(Object other) => other is UnknownDosePerUnit;

  @override
  int get hashCode => (UnknownDosePerUnit).hashCode;
}

/// A dose of one unit, above zero.
final class KnownDosePerUnit extends DosePerUnitInput {
  /// Creates the result.
  const new(this.value);

  /// The dose, in the substance's units.
  final double value;

  @override
  bool operator ==(Object other) =>
      other is KnownDosePerUnit && other.value == value;

  @override
  int get hashCode => Object.hash(KnownDosePerUnit, value);

  @override
  String toString() => 'KnownDosePerUnit($value)';
}

/// A text that is not a dose per unit.
final class InvalidDosePerUnit extends DosePerUnitInput {
  /// Creates the result.
  const new(this.error);

  /// Why.
  final DosePerUnitError error;

  @override
  bool operator ==(Object other) =>
      other is InvalidDosePerUnit && other.error == error;

  @override
  int get hashCode => Object.hash(InvalidDosePerUnit, error);
}

/// Reads [text], typed in a language whose decimal separator is
/// [decimalSeparator] (`.` or `,`): empty is unknown, otherwise digits with
/// at most one [decimalSeparator] between them. The other separator is
/// refused rather than guessed, since it groups thousands in that language
/// (`1.500` in Spanish), and zero is refused because it would understate
/// every dose counted in the unit (docs/adr/0029-settings-screen.md).
DosePerUnitInput parseDosePerUnit(
  String text, {
  required String decimalSeparator,
}) {
  if (decimalSeparator != '.' && decimalSeparator != ',') {
    throw ArgumentError.value(
      decimalSeparator,
      'decimalSeparator',
      'not a point or a comma',
    );
  }
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const UnknownDosePerUnit();
  final pattern = RegExp(
    '^[0-9]+(${RegExp.escape(decimalSeparator)}[0-9]+)?\$',
  );
  if (!pattern.hasMatch(trimmed)) {
    return const InvalidDosePerUnit(DosePerUnitError.notANumber);
  }
  final value = double.parse(trimmed.replaceFirst(decimalSeparator, '.'));
  if (!value.isFinite) {
    return const InvalidDosePerUnit(DosePerUnitError.notANumber);
  }
  if (value == 0) return const InvalidDosePerUnit(DosePerUnitError.zero);
  return KnownDosePerUnit(value);
}

/// [text] trimmed, with every run of white space made one space; null when
/// nothing is left (a custom unit needs a name and a unit).
String? cleanUnitLabel(String text) {
  final cleaned = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.isEmpty ? null : cleaned;
}
