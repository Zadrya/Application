// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/domain/live_display_record.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

/// What is remembered of the live display between two processes
/// (docs/adr/0062-live-display.md, "What is remembered").
void main() {
  final content = ActiveWithNames(
    lastTakenAt: DateTime.utc(2026, 12, 5, 20),
    showUntil: DateTime.utc(2026, 12, 6, 1),
    substance: 'MDMA',
    isEndKnown: true,
  );
  final shown = ShownDisplay.of(
    content,
    startedAt: DateTime.utc(2026, 12, 5, 20, 5),
  );

  test('is read back as it was written, and has no name', () {
    for (final record in [
      LiveDisplayRecord.empty,
      LiveDisplayRecord(shown: shown),
      LiveDisplayRecord(endedFor: content.lastTakenAt),
      LiveDisplayRecord(shown: shown, endedFor: content.lastTakenAt),
    ]) {
      final text = jsonEncode(record.toJson());
      final read = LiveDisplayRecord.fromJson(jsonDecode(text));
      expect(read, record);
      expect(read.hashCode, record.hashCode);
      expect(text, isNot(contains('MDMA')));
    }
    expect(shown.isNamed, isTrue);
    expect(
      ShownDisplay.of(content.withoutNames, startedAt: shown.startedAt).isNamed,
      isFalse,
    );
  });

  test('anything else reads as nothing', () {
    final good =
        LiveDisplayRecord(shown: shown).toJson()['shown']!
            as Map<String, Object?>;
    for (final json in [
      null,
      1,
      <Object?>[],
      {'other': 1},
      {'endedFor': 'now'},
      {'endedFor': 8640000000000001},
      {'shown': 1},
      {
        'shown': <String, Object?>{...good, 'name': 'MDMA'},
      },
      for (final key in good.keys)
        {
          'shown': <String, Object?>{...good, key: 'x'},
        },
    ]) {
      expect(LiveDisplayRecord.fromJson(json), isNull, reason: '$json');
    }
  });
}
