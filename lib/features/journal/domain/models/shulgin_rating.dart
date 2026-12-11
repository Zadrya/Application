// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// The Shulgin rating scale, from minus to four plus (docs/SPEC.md,
/// "Experiences"), in the order of the scale.
enum ShulginOption {
  /// "−": no effect.
  minus('minus'),

  /// "±": a change that may not be the substance.
  plusMinus('plus_minus'),

  /// "+": a noticeable effect.
  plus('plus'),

  /// "++": a clear effect, with its duration.
  twoPlus('two_plus'),

  /// "+++": the full effect.
  threePlus('three_plus'),

  /// "++++": a rare, transcendent state.
  fourPlus('four_plus');

  new(this.storedName);

  /// The value of `shulgin_rating.option` (schema v1).
  final String storedName;

  /// The option stored as [name], or null when schema v1 does not know it.
  static ShulginOption? parse(String name) {
    for (final option in values) {
      if (option.storedName == name) return option;
    }
    return null;
  }
}

/// A Shulgin rating of an experience at a given time, field for field the
/// `shulgin_rating` table of schema v1.
@immutable
final class ShulginRating {
  /// Creates a rating. Throws an [ArgumentError] naming the field when an
  /// identifier is not a UUIDv7 or [at] is not whole UTC milliseconds.
  new({
    required this.id,
    required this.experienceId,
    required this.at,
    required this.option,
  }) {
    checkUuidV7(id, 'id');
    checkUuidV7(experienceId, 'experienceId');
    checkInstant(at, 'at');
  }

  /// UUIDv7.
  final String id;

  /// The experience it rates.
  final String experienceId;

  /// When the rating applies, in UTC.
  final DateTime at;

  /// The rating.
  final ShulginOption option;

  @override
  bool operator ==(Object other) =>
      other is ShulginRating &&
      other.id == id &&
      other.experienceId == experienceId &&
      other.at == at &&
      other.option == option;

  @override
  int get hashCode => Object.hash(id, experienceId, at, option);
}
