// SPDX-License-Identifier: GPL-3.0-or-later

/// How the logging form reads a typed dose, which units it offers, and how a
/// dose counted in a custom unit becomes a dose in the substance's unit
/// (docs/adr/0027-logging-an-ingestion.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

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
  const new();

  @override
  bool operator ==(Object other) => other is DoseInputInvalid;

  @override
  int get hashCode => (DoseInputInvalid).hashCode;
}

/// A dose, not negative and finite.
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
}

/// Reads [text] as a dose written with the locale's [decimalSeparator].
///
/// White space around it is ignored. The rest must be ASCII digits with at
/// most one [decimalSeparator] and at least one digit: no sign, exponent,
/// grouping separator or the other separator, so "1,000" is never read as 1
/// in English nor "1.000" as 1 in Spanish (an understated dose).
DoseInput parseDoseInput(String text, {required String decimalSeparator}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const DoseInputEmpty();
  var digits = 0;
  var separators = 0;
  final normalized = StringBuffer();
  for (final unit in trimmed.codeUnits) {
    final char = String.fromCharCode(unit);
    if (unit >= 0x30 && unit <= 0x39) {
      digits++;
      normalized.write(char);
    } else if (char == decimalSeparator) {
      separators++;
      normalized.write('.');
    } else {
      return const DoseInputInvalid();
    }
  }
  if (digits == 0 || separators > 1) return const DoseInputInvalid();
  var number = normalized.toString();
  if (number.startsWith('.')) number = '0$number';
  if (number.endsWith('.')) number = number.substring(0, number.length - 1);
  final value = double.parse(number);
  if (!value.isFinite) return const DoseInputInvalid();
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
