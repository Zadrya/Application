// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';

/// Why a typed dose per unit is refused (docs/adr/0029-settings-screen.md).
enum DosePerUnitError {
  /// Not digits with at most one decimal separator between them.
  notANumber,

  /// A separator followed by exactly three digits after a whole part other
  /// than 0, such as `1.500` or `1,500` in either language: it could mean
  /// fifteen hundred.
  ambiguous,

  /// More than [maxSignificantDigits] significant digits: storing it would
  /// round it.
  tooPrecise,

  /// Outside [minDosePerUnit] to [maxDosePerUnit].
  outOfRange,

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

/// The smallest dose of one unit accepted, in the base unit
/// (docs/adr/0029-settings-screen.md).
const minDosePerUnit = 0.000001;

/// The largest dose of one unit accepted, in the base unit.
const maxDosePerUnit = 1000000.0;

/// The most significant digits a typed dose may have. Any decimal with at
/// most 15 significant digits reads back from the nearest double as the
/// same text, so a dose is never rounded when it is stored.
const maxSignificantDigits = 15;

/// Reads [text], typed in a language whose decimal separator is
/// [decimalSeparator] (`.` or `,`) (docs/adr/0029-settings-screen.md):
///
/// - empty is unknown;
/// - otherwise digits with at most one separator, `.` or `,`, with digits
///   on both sides: a decimal keypad follows the device region, not the
///   app's language, so either is read as the decimal separator, except
///   when it is followed by exactly three digits and the whole part is not
///   0 (`1.500`, `1,500`): whatever the language, that could group
///   thousands, and reading it as 1.5 would understate a dose a thousand
///   times, so it is refused rather than guessed ([decimalSeparator] does
///   not change this rule);
/// - zero is refused because it would understate every dose counted in the
///   unit, more than [maxSignificantDigits] significant digits because
///   storing them would round them, and a value outside [minDosePerUnit] to
///   [maxDosePerUnit].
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
  final match = RegExp(r'^([0-9]+)(?:([.,])([0-9]+))?$').firstMatch(trimmed);
  if (match == null) {
    return const InvalidDosePerUnit(DosePerUnitError.notANumber);
  }
  final whole = match.group(1)!;
  final separator = match.group(2);
  final fraction = match.group(3) ?? '';
  if (separator != null &&
      fraction.length == 3 &&
      whole.replaceFirst(RegExp('^0+'), '').isNotEmpty) {
    return const InvalidDosePerUnit(DosePerUnitError.ambiguous);
  }
  final significant = '$whole${fraction.replaceFirst(RegExp(r'0+$'), '')}'
      .replaceFirst(RegExp('^0+'), '');
  if (significant.isEmpty) {
    return const InvalidDosePerUnit(DosePerUnitError.zero);
  }
  if (significant.length > maxSignificantDigits) {
    return const InvalidDosePerUnit(DosePerUnitError.tooPrecise);
  }
  final value = double.parse(fraction.isEmpty ? whole : '$whole.$fraction');
  if (value < minDosePerUnit || value > maxDosePerUnit) {
    return const InvalidDosePerUnit(DosePerUnitError.outOfRange);
  }
  return KnownDosePerUnit(value);
}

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
