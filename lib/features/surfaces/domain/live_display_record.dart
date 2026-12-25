// SPDX-License-Identifier: GPL-3.0-or-later

/// What the app remembers of the live display between two processes
/// (docs/adr/0062-live-display.md, "What is remembered").
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// The live display that was on show last, as this app left it.
@immutable
final class ShownDisplay {
  /// Creates the note.
  const new({
    required this.lastTakenAt,
    required this.showUntil,
    required this.startedAt,
    required this.isNamed,
  });

  /// The note of [content], on show since [startedAt].
  new of(ActiveContent content, {required this.startedAt})
    : lastTakenAt = content.lastTakenAt,
      showUntil = content.showUntil,
      isNamed = content is ActiveWithNames;

  /// The last dose it was about.
  final DateTime lastTakenAt;

  /// When it was to end.
  final DateTime showUntil;

  /// When the system began to show it: its life is counted from here.
  final DateTime startedAt;

  /// Whether it had the name of a substance, or may have got one.
  final bool isNamed;

  /// This note of one that may have a name.
  ShownDisplay withName() => ShownDisplay(
    lastTakenAt: lastTakenAt,
    showUntil: showUntil,
    startedAt: startedAt,
    isNamed: true,
  );

  @override
  bool operator ==(Object other) =>
      other is ShownDisplay &&
      other.lastTakenAt == lastTakenAt &&
      other.showUntil == showUntil &&
      other.startedAt == startedAt &&
      other.isNamed == isNamed;

  @override
  int get hashCode => Object.hash(lastTakenAt, showUntil, startedAt, isNamed);
}

/// What is remembered. It holds times that are in the journal too, and no
/// name; it stays on this device, in the encrypted database.
@immutable
final class LiveDisplayRecord {
  /// Creates the record.
  const new({this.shown, this.endedFor});

  /// Reads the JSON of [toJson]; null when it is anything else.
  static LiveDisplayRecord? fromJson(Object? json) {
    if (json is! Map<String, Object?> ||
        json.keys.any((key) => key != 'shown' && key != 'endedFor')) {
      return null;
    }
    final endedFor = _instant(json['endedFor']);
    if (endedFor == null && json['endedFor'] != null) return null;
    final shown = json['shown'];
    if (shown == null) return LiveDisplayRecord(endedFor: endedFor);
    if (shown is! Map<String, Object?> || shown.length != 4) return null;
    final lastTakenAt = _instant(shown['lastTakenAt']);
    final showUntil = _instant(shown['showUntil']);
    final startedAt = _instant(shown['startedAt']);
    final isNamed = shown['isNamed'];
    if (lastTakenAt == null ||
        showUntil == null ||
        startedAt == null ||
        isNamed is! bool) {
      return null;
    }
    return LiveDisplayRecord(
      endedFor: endedFor,
      shown: ShownDisplay(
        lastTakenAt: lastTakenAt,
        showUntil: showUntil,
        startedAt: startedAt,
        isNamed: isNamed,
      ),
    );
  }

  /// Nothing to remember.
  static const empty = LiveDisplayRecord();

  /// What was on show last, or null when nothing should be.
  final ShownDisplay? shown;

  /// The last dose of the display that the user ended by hand: one about this
  /// dose, or an older one, stays away.
  final DateTime? endedFor;

  /// This record with [shown] in its place.
  LiveDisplayRecord withShown(ShownDisplay? shown) =>
      LiveDisplayRecord(shown: shown, endedFor: endedFor);

  /// The JSON form, with instants in milliseconds since the epoch.
  Map<String, Object?> toJson() => {
    if (endedFor case final endedFor?)
      'endedFor': endedFor.millisecondsSinceEpoch,
    if (shown case final shown?)
      'shown': {
        'lastTakenAt': shown.lastTakenAt.millisecondsSinceEpoch,
        'showUntil': shown.showUntil.millisecondsSinceEpoch,
        'startedAt': shown.startedAt.millisecondsSinceEpoch,
        'isNamed': shown.isNamed,
      },
  };

  static DateTime? _instant(Object? json) =>
      json is int && json.abs() <= 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(json, isUtc: true)
      : null;

  @override
  bool operator ==(Object other) =>
      other is LiveDisplayRecord &&
      other.shown == shown &&
      other.endedFor == endedFor;

  @override
  int get hashCode => Object.hash(shown, endedFor);
}
