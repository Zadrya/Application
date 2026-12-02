// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/dose/mass_unit.dart';

/// The class of a dose, in increasing order
/// (docs/adr/0016-dose-classification-and-units.md).
enum DoseClass {
  /// Below the threshold boundary.
  belowThreshold,

  /// From the threshold boundary.
  threshold,

  /// From the light boundary.
  light,

  /// From the common boundary.
  common,

  /// From the strong boundary.
  strong,

  /// From the heavy boundary.
  heavy,
}

/// Why a dose has no class.
enum UnclassifiedReason {
  /// The dose is unknown.
  unknownDose,

  /// The route has no dose boundaries in the dataset.
  noDoseRanges,

  /// The boundaries break the dataset's invariant: one is below zero or
  /// below an earlier one.
  invalidDoseRanges,

  /// The dose's unit is not the dataset's and does not convert to it.
  incompatibleUnits,
}

/// The outcome of [classifyDose].
@immutable
sealed class DoseClassification {
  const new();
}

/// A dose that falls in one of the classes from [lowest] to [highest]. They
/// differ when a boundary is missing or the dose is an estimate with a
/// deviation.
final class ClassifiedDose extends DoseClassification {
  /// Creates the result; throws an [ArgumentError] when [lowest] is above
  /// [highest].
  new({required this.lowest, required this.highest}) {
    if (lowest.index > highest.index) {
      throw ArgumentError.value(lowest, 'lowest', 'above highest');
    }
  }

  /// The lowest class the dose may be in.
  final DoseClass lowest;

  /// The highest class the dose may be in.
  final DoseClass highest;

  /// Whether the class is certain.
  bool get isExact => lowest == highest;

  @override
  bool operator ==(Object other) =>
      other is ClassifiedDose &&
      other.lowest == lowest &&
      other.highest == highest;

  @override
  int get hashCode => Object.hash(lowest, highest);
}

/// A dose that cannot be classified, and why.
final class UnclassifiedDose extends DoseClassification {
  /// Creates the result.
  const new(this.reason);

  /// Why.
  final UnclassifiedReason reason;

  @override
  bool operator ==(Object other) =>
      other is UnclassifiedDose && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}

/// Classifies [amount] in [units] against [ranges], the dose boundaries of
/// the route (null when the dataset has none).
///
/// An [amount] in another unit is converted to the dataset's only between
/// masses ([convertDose]). An estimate's [deviation], one standard
/// deviation in [units], classifies the interval from `amount - deviation`
/// (at least zero) to `amount + deviation`. Throws an [ArgumentError] when
/// [amount] or [deviation] is negative or not finite.
DoseClassification classifyDose({
  required Dose? ranges,
  required double? amount,
  required String units,
  double? deviation,
}) {
  _checkNonNegative(amount, 'amount');
  _checkNonNegative(deviation, 'deviation');
  if (amount == null) {
    return const UnclassifiedDose(UnclassifiedReason.unknownDose);
  }
  final boundaries = ranges == null ? null : _boundaries(ranges);
  if (boundaries == null) {
    return const UnclassifiedDose(UnclassifiedReason.noDoseRanges);
  }
  if (!_nonDecreasing(boundaries)) {
    return const UnclassifiedDose(UnclassifiedReason.invalidDoseRanges);
  }
  final spread = deviation ?? 0;
  final low = convertDose(
    math.max(0, amount - spread),
    from: units,
    to: ranges!.units,
  );
  final high = convertDose(amount + spread, from: units, to: ranges.units);
  if (low == null || high == null) {
    return const UnclassifiedDose(UnclassifiedReason.incompatibleUnits);
  }
  return ClassifiedDose(
    lowest: _lowestClass(boundaries, low),
    highest: _highestClass(boundaries, high),
  );
}

void _checkNonNegative(double? value, String name) {
  if (value != null && (!value.isFinite || value < 0)) {
    throw ArgumentError.value(value, name, 'not a finite, non-negative number');
  }
}

/// The lowest dose of each [DoseClass], by index: zero for
/// [DoseClass.belowThreshold], null where the dataset has no boundary. Null
/// when no boundary is known at all.
List<num?>? _boundaries(Dose ranges) {
  final known = [
    ranges.thresholdMin,
    ranges.lightMin,
    ranges.commonMin,
    ranges.strongMin,
    ranges.heavyMin,
  ];
  if (known.every((boundary) => boundary == null)) return null;
  return [0, ...known];
}

/// Whether the known [boundaries], from the zero of
/// [DoseClass.belowThreshold], never decrease (equal neighbours allowed).
bool _nonDecreasing(List<num?> boundaries) {
  num previous = 0;
  for (final boundary in boundaries.nonNulls) {
    if (boundary < previous) return false;
    previous = boundary;
  }
  return true;
}

/// The highest class whose known boundary is at or below [dose]. With equal
/// neighbours the higher class wins, since the lower one is empty.
DoseClass _lowestClass(List<num?> boundaries, double dose) {
  var index = 0;
  for (var i = 0; i < boundaries.length; i++) {
    if (boundaries[i] case final boundary? when boundary <= dose) index = i;
  }
  return DoseClass.values[index];
}

/// The class just below the first known boundary above [dose], or
/// [DoseClass.heavy] when no known boundary is above it.
DoseClass _highestClass(List<num?> boundaries, double dose) {
  for (var i = 0; i < boundaries.length; i++) {
    if (boundaries[i] case final boundary? when boundary > dose) {
      return DoseClass.values[i - 1];
    }
  }
  return DoseClass.heavy;
}
