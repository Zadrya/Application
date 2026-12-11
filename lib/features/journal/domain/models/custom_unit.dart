// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// A custom unit of a substance, such as "one blue pill" of a known dose;
/// field for field the `custom_unit` table of schema v1.
@immutable
final class CustomUnit {
  /// Creates a unit. Throws an [ArgumentError] naming the field when [id] is
  /// not a UUIDv7, [createdAt] is not whole UTC milliseconds, [substanceRef],
  /// [name] or [unit] is blank, or [dosePerUnit] is negative or not finite.
  new({
    required this.id,
    required this.substanceRef,
    required this.name,
    required this.unit,
    required this.createdAt,
    this.dosePerUnit,
    this.isEstimate = false,
    this.archived = false,
  }) {
    checkUuidV7(id, 'id');
    checkNotBlank(substanceRef, 'substanceRef');
    checkNotBlank(name, 'name');
    checkNotBlank(unit, 'unit');
    if (dosePerUnit case final dose?) checkNonNegative(dose, 'dosePerUnit');
    checkInstant(createdAt, 'createdAt');
  }

  /// UUIDv7.
  final String id;

  /// Canonical substance name or custom substance id.
  final String substanceRef;

  /// The unit's name, such as "blue pill".
  final String name;

  /// The unit itself, such as "pill".
  final String unit;

  /// The dose of one unit in the substance's units, null when unknown.
  final double? dosePerUnit;

  /// Whether [dosePerUnit] is an estimate.
  final bool isEstimate;

  /// Hidden from new ingestions but kept for the ones that use it.
  final bool archived;

  /// When the unit was created, in UTC.
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is CustomUnit &&
      other.id == id &&
      other.substanceRef == substanceRef &&
      other.name == name &&
      other.unit == unit &&
      other.dosePerUnit == dosePerUnit &&
      other.isEstimate == isEstimate &&
      other.archived == archived &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    substanceRef,
    name,
    unit,
    dosePerUnit,
    isEstimate,
    archived,
    createdAt,
  );
}
