// SPDX-License-Identifier: GPL-3.0-or-later

/// How the logging form reads a typed dose, which units it offers, and how a
/// dose counted in a custom unit becomes a dose in the substance's unit
/// (docs/adr/0027-logging-an-ingestion.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// Why a typed dose is refused (docs/adr/0027-logging-an-ingestion.md).
enum DoseInputError {
  /// Not digits with at most one decimal separator between digits.
  notANumber,

  /// A separator followed by exactly three digits after a whole part that
  /// is not zero, such as `1.500` or `1,500` in either language: it could
  /// mean one and a half or fifteen hundred.
  ambiguous,

  /// More than [maxDoseSignificantDigits] significant digits: storing it
  /// would round it.
  tooPrecise,

  /// Outside [minTypedDose] to [maxTypedDose], zero included.
  outOfRange,
}

/// What the dose field holds.
@immutable
sealed class DoseInput {
  const new();
}

/// Nothing typed yet: no dose, never zero.
final class DoseInputEmpty extends DoseInput {
  /// Creates the result.
  const new();

  @override
  bool operator ==(Object other) => other is DoseInputEmpty;

  @override
  int get hashCode => (DoseInputEmpty).hashCode;
}

/// Text that is not a dose the form can read.
final class DoseInputInvalid extends DoseInput {
  /// Creates the result.
  const new(this.error);

  /// Why.
  final DoseInputError error;

  @override
  bool operator ==(Object other) =>
      other is DoseInputInvalid && other.error == error;

  @override
  int get hashCode => Object.hash(DoseInputInvalid, error);

  @override
  String toString() => 'DoseInputInvalid(${error.name})';
}

/// A dose from [minTypedDose] to [maxTypedDose].
final class DoseInputValue extends DoseInput {
  /// Creates the result.
  const new(this.value);

  /// The number typed.
  final double value;

  @override
  bool operator ==(Object other) =>
      other is DoseInputValue && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'DoseInputValue($value)';
}

/// The smallest dose (or deviation) the form accepts, in any unit.
const minTypedDose = 0.000001;

/// The largest dose (or deviation) the form accepts, in any unit.
const maxTypedDose = 1000000.0;

/// The most significant digits a typed dose may have. Any decimal with at
/// most 15 significant digits reads back from the nearest double as the
/// same text, so a dose is never rounded when it is stored.
const maxDoseSignificantDigits = 15;

/// Reads [text] as a dose typed in a language whose decimal separator is
/// [decimalSeparator] (`.` or `,`), the rule of the custom units of the
/// Settings slice (ADR 0029):
///
/// - empty (or white space) is no dose yet, never zero;
/// - otherwise ASCII digits with at most one separator, `.` or `,`, with
///   digits on both sides: a decimal keypad follows the device region, not
///   the app's language, so either is read as the decimal separator;
/// - a separator followed by exactly three digits could group thousands in
///   either language (`1.000` is one thousand to a European habit, one to
///   an English one), so it is refused rather than guessed, whatever the
///   language, unless the whole part is zero (`0.125` groups nothing);
/// - more than [maxDoseSignificantDigits] significant digits are refused
///   because storing them would round them, and so is a value outside
///   [minTypedDose] to [maxTypedDose] (zero included: an unknown dose is
///   switched on instead).
DoseInput parseDoseInput(String text, {required String decimalSeparator}) {
  if (decimalSeparator != '.' && decimalSeparator != ',') {
    throw ArgumentError.value(
      decimalSeparator,
      'decimalSeparator',
      'not a point or a comma',
    );
  }
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const DoseInputEmpty();
  final match = RegExp(r'^([0-9]+)(?:([.,])([0-9]+))?$').firstMatch(trimmed);
  if (match == null) return const DoseInputInvalid(DoseInputError.notANumber);
  final whole = match.group(1)!;
  final separator = match.group(2);
  final fraction = match.group(3) ?? '';
  if (separator != null &&
      fraction.length == 3 &&
      !RegExp(r'^0+$').hasMatch(whole)) {
    return const DoseInputInvalid(DoseInputError.ambiguous);
  }
  final significant = '$whole${fraction.replaceFirst(RegExp(r'0+$'), '')}'
      .replaceFirst(RegExp('^0+'), '');
  if (significant.length > maxDoseSignificantDigits) {
    return const DoseInputInvalid(DoseInputError.tooPrecise);
  }
  final value = double.parse(fraction.isEmpty ? whole : '$whole.$fraction');
  if (value < minTypedDose || value > maxTypedDose) {
    return const DoseInputInvalid(DoseInputError.outOfRange);
  }
  return DoseInputValue(value);
}

const _massUnits = ['µg', 'mg', 'g'];

/// The units the form offers for a dose of a substance whose unit on the
/// chosen route is [baseUnit] (null when unknown): [baseUnit] first, then
/// the mass units it does not already stand for. A unit other than the
/// dataset's is allowed, but converts only between masses (ADR 0016).
List<String> unitChoices(String? baseUnit) {
  final base = baseUnit == null ? null : MassUnit.parse(baseUnit);
  return [
    ?baseUnit,
    for (final unit in _massUnits)
      if (unit != baseUnit && (base == null || MassUnit.parse(unit) != base))
        unit,
  ];
}

/// The unit a custom unit's dose per unit is counted in: the units of a
/// custom substance ([customSubstanceUnits]), or else the one dose unit the
/// routes of a catalog substance use ([catalogDoseUnits], one entry per
/// route with doses, compared as written).
///
/// Null when there is none, or when the routes use different units: a dose
/// per unit would then mean different amounts on different routes, so the
/// form offers no custom unit and converts none rather than guess.
String? customUnitBaseUnit({
  required String? customSubstanceUnits,
  Iterable<String> catalogDoseUnits = const [],
}) {
  if (customSubstanceUnits != null) return customSubstanceUnits;
  final units = catalogDoseUnits.toSet();
  return units.length == 1 ? units.single : null;
}

/// A dose counted in custom units, expressed in the base unit.
@immutable
final class CustomUnitDose {
  /// Creates the result.
  const new({required this.amount, this.deviation, this.isEstimate = false});

  /// The dose in the base unit; null when the count or the dose per unit is
  /// unknown.
  final double? amount;

  /// One standard deviation of [amount], in the base unit.
  final double? deviation;

  /// Whether [amount] is an estimate.
  final bool isEstimate;

  @override
  bool operator ==(Object other) =>
      other is CustomUnitDose &&
      other.amount == amount &&
      other.deviation == deviation &&
      other.isEstimate == isEstimate;

  @override
  int get hashCode => Object.hash(amount, deviation, isEstimate);

  @override
  String toString() => 'CustomUnitDose($amount ± $deviation, $isEstimate)';
}

/// [count] units of [unit] (null when unknown), an estimate when
/// [countIsEstimate] with one standard deviation [countDeviation], in the
/// base unit ([customUnitBaseUnit]).
///
/// The amount and the deviation are multiplied by the dose per unit and
/// rounded to 15 significant digits ([roundDose]). An unknown count or dose
/// per unit gives an unknown dose, never zero. The dose is an estimate when
/// the count or the unit is. Throws an [ArgumentError] when [count] or
/// [countDeviation] is negative or not finite.
CustomUnitDose resolveCustomUnitDose({
  required double? count,
  required CustomUnit unit,
  bool countIsEstimate = false,
  double? countDeviation,
}) {
  if (count != null) checkNonNegative(count, 'count');
  if (countDeviation != null) {
    checkNonNegative(countDeviation, 'countDeviation');
  }
  final perUnit = unit.dosePerUnit;
  if (count == null || perUnit == null) {
    return const CustomUnitDose(amount: null);
  }
  return CustomUnitDose(
    amount: roundDose(count * perUnit),
    deviation: countDeviation == null
        ? null
        : roundDose(countDeviation * perUnit),
    isEstimate: countIsEstimate || unit.isEstimate,
  );
}
