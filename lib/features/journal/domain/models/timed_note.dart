// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// A timed note of an experience, a marker on the timeline; field for field
/// the `timed_note` table of schema v1.
@immutable
final class TimedNote {
  /// Creates a note. Throws an [ArgumentError] naming the field when an
  /// identifier is not a UUIDv7, [at] is not whole UTC milliseconds or
  /// [colorArgb] is not a 32-bit color.
  new({
    required this.id,
    required this.experienceId,
    required this.at,
    required this.text,
    required this.colorArgb,
    this.showInTimeline = true,
  }) {
    checkUuidV7(id, 'id');
    checkUuidV7(experienceId, 'experienceId');
    checkInstant(at, 'at');
    checkColor(colorArgb, 'colorArgb');
  }

  /// UUIDv7.
  final String id;

  /// The experience it belongs to.
  final String experienceId;

  /// When the note applies, in UTC.
  final DateTime at;

  /// The note.
  final String text;

  /// The marker color as 0xAARRGGBB.
  final int colorArgb;

  /// Whether the note is drawn on the timeline.
  final bool showInTimeline;

  @override
  bool operator ==(Object other) =>
      other is TimedNote &&
      other.id == id &&
      other.experienceId == experienceId &&
      other.at == at &&
      other.text == text &&
      other.colorArgb == colorArgb &&
      other.showInTimeline == showInTimeline;

  @override
  int get hashCode =>
      Object.hash(id, experienceId, at, text, colorArgb, showInTimeline);
}
