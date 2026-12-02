// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// An experience: a group of ingestions, field for field the `experience`
/// table of schema v1 (lib/core/database/tables.dart). Its ingestions,
/// ratings and timed notes refer to it by [id].
@immutable
final class Experience {
  /// Creates an experience. Throws an [ArgumentError] naming the field when
  /// [id] is not a UUIDv7 or an instant is not whole UTC milliseconds.
  new({
    required this.id,
    required this.createdAt,
    required this.sortAt,
    this.title = '',
    this.locationText = '',
    this.notes = '',
    this.isFavorite = false,
  }) {
    checkUuidV7(id, 'id');
    checkInstant(createdAt, 'createdAt');
    checkInstant(sortAt, 'sortAt');
  }

  /// UUIDv7.
  final String id;

  /// The title, empty when the user gave none.
  final String title;

  /// Free text location; there is no GPS.
  final String locationText;

  /// Free text notes.
  final String notes;

  /// Pinned on top of the journal.
  final bool isFavorite;

  /// When the experience was created, in UTC.
  final DateTime createdAt;

  /// The instant the journal sorts by, in UTC.
  final DateTime sortAt;

  @override
  bool operator ==(Object other) =>
      other is Experience &&
      other.id == id &&
      other.title == title &&
      other.locationText == locationText &&
      other.notes == notes &&
      other.isFavorite == isFavorite &&
      other.createdAt == createdAt &&
      other.sortAt == sortAt;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    locationText,
    notes,
    isFavorite,
    createdAt,
    sortAt,
  );
}
