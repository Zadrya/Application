// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/domain/live_display_record.dart';
import 'package:zadrya/features/surfaces/domain/live_display_rule.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

import '../surface_fixtures.dart';

void main() {
  final fixture = surfaceFixture('live_display_steps.json');
  final contents = {
    for (final MapEntry(:key, :value)
        in (fixture['contents']! as Map<String, Object?>).entries)
      key: _content(value as Map<String, Object?>?),
  };
  final cases = entriesOf(fixture, 'cases');

  test('every state of the system, answer and state of the names has a '
      'case', () {
    expect(
      {for (final c in cases) c['state']},
      {for (final s in LiveDisplayState.values) s.name},
    );
    expect(
      {for (final c in cases) c['wanted']},
      {'yes', 'no', 'none', 'unread'},
    );
    expect(
      {for (final c in cases) c['names']},
      {'visible', 'hidden', 'undecided'},
    );
  });

  group('liveDisplayPlanFor reference cases', () {
    for (final entry in cases) {
      test('${entry['name']} (${entry['source']})', () {
        final plan = liveDisplayPlanFor(
          now: _instant(entry['now'])!,
          wish: LiveDisplayWish.values.byName(entry['wanted']! as String),
          namesVisible: _choice(entry['names'], yes: 'visible', no: 'hidden'),
          content: switch (entry['content']) {
            null => null,
            final name => contents[name]!,
          },
          state: LiveDisplayState.values.byName(entry['state']! as String),
          held: switch (entry['held']) {
            'unknown' => const HeldUnknown(),
            'nothing' => const HeldNothing(),
            final name => HeldContent(contents[name]! as ActiveContent),
          },
          record: LiveDisplayRecord(
            shown: _shown(entry['shown'], contents),
            endedFor: _instant(entry['endedFor']),
          ),
          maxLife: switch (entry['maxLifeHours']) {
            final int hours => Duration(hours: hours),
            _ => null,
          },
          isInForeground: entry['foreground']! as bool,
        );
        final (step, content) = switch (plan.step) {
          KeepDisplay() => ('keep', null),
          EndDisplay() => ('end', null),
          StartDisplay(:final content) => ('start', content),
          UpdateDisplay(:final content) => ('update', content),
        };
        final expected = (entry['expect']! as String).split(' ');
        expect(step, expected.first);
        if (expected.length > 1) expect(content, contents[expected.last]);
        if (entry.containsKey('expectShown')) {
          expect(plan.record.shown, _shown(entry['expectShown'], contents));
        }
        if (entry.containsKey('expectEndedFor')) {
          expect(plan.record.endedFor, _instant(entry['expectEndedFor']));
        }
      });
    }
  });
}

SurfaceContent _content(Map<String, Object?>? fields) {
  if (fields == null) return const NothingActive();
  final lastTakenAt = _instant(fields['lastTakenAt'])!;
  final showUntil = _instant(fields['showUntil'])!;
  return switch (fields['substance']) {
    final String substance => ActiveWithNames(
      lastTakenAt: lastTakenAt,
      showUntil: showUntil,
      substance: substance,
      isEndKnown: fields['isEndKnown']! as bool,
    ),
    _ => ActiveWithoutNames(lastTakenAt: lastTakenAt, showUntil: showUntil),
  };
}

ShownDisplay? _shown(Object? json, Map<String, SurfaceContent> contents) =>
    switch (json) {
      {'content': final String name, 'startedAt': final String at} =>
        ShownDisplay.of(
          contents[name]! as ActiveContent,
          startedAt: _instant(at)!,
        ),
      _ => null,
    };

DateTime? _instant(Object? json) =>
    json == null ? null : DateTime.parse(json as String);

bool? _choice(Object? json, {required String yes, required String no}) =>
    json == yes ? true : (json == no ? false : null);
