// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// A substance the user defined, field for field the `custom_substance`
/// table of schema v1. Ingestions refer to it by [id] in `substanceRef`.
@immutable
final class CustomSubstance {
  /// Creates a substance. Throws an [ArgumentError] naming the field when
  /// [id] is not a UUIDv7, or [name] or [units] is blank: a substance
  /// nobody can name, or whose doses have no unit, would be shown as
  /// nothing.
  new({
    required this.id,
    required this.name,
    required this.units,
    this.description = '',
  }) {
    checkUuidV7(id, 'id');
    checkNotBlank(name, 'name');
    checkNotBlank(units, 'units');
  }

  /// UUIDv7.
  final String id;

  /// The substance's name.
  final String name;

  /// Its default units, such as "mg".
  final String units;

  /// Free text description.
  final String description;

  @override
  bool operator ==(Object other) =>
      other is CustomSubstance &&
      other.id == id &&
      other.name == name &&
      other.units == units &&
      other.description == description;

  @override
  int get hashCode => Object.hash(id, name, units, description);
}
