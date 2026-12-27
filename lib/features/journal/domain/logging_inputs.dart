// SPDX-License-Identifier: GPL-3.0-or-later

/// Which units the logging form offers, and how a dose counted in a custom
/// unit becomes a dose in the substance's unit
/// (docs/adr/0027-logging-an-ingestion.md). A typed dose is read with
/// `parseDoseText` (`substances/domain/dose/dose_text.dart`).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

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

/// The unit a number typed in [unit] keeps when the form changes to a
/// substance and route whose unit is [baseUnit]: [unit] itself when it is
/// [baseUnit] or a mass, which means the same for every substance, or null
/// when the user has to say again what the number counts ("mg THC" of one
/// substance is nothing of another). Never another unit: 2 g is never 2 mg.
String? unitKept(String unit, {required String? baseUnit}) =>
    unit == baseUnit || MassUnit.parse(unit) != null ? unit : null;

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
