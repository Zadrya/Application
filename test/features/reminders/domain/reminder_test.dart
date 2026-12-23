// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

const _id = '019ad2a0-0000-7000-8000-0000000000d1';
const _other = '019ad2a0-0000-7000-8000-0000000000d2';

FrequencyAlert _alert({String substance = 'MDMA', int uses = 3}) =>
    FrequencyAlert(id: _id, substanceRef: substance, uses: uses, windowDays: 7);

void main() {
  group('a stored reminder', () {
    final fixture = jsonDecode(
      File('test/fixtures/reminders/reminder.json').readAsStringSync(),
    ) as Map<String, Object?>;
    for (final raw in fixture['cases']! as List<Object?>) {
      final c = raw! as Map<String, Object?>;
      test('${c['name']} (${c['source']})', () {
        final kind = ReminderKind.parse(c['kind']! as String)!;
        Reminder read({bool enabled = false}) => Reminder.fromJson(
          id: _id,
          kind: kind,
          enabled: enabled,
          schedule: c['schedule']! as Map<String, Object?>,
          params: c['params']! as Map<String, Object?>,
        );
        if (c['expect'] != 'valid') {
          expect(
            read,
            throwsA(
              isA<ArgumentError>().having((e) => e.name, 'name', c['expect']),
            ),
          );
          return;
        }
        final reminder = read();
        expect(reminder.kind, kind);
        expect(reminder.schedule, c['schedule']);
        expect(reminder.params, c['params']);
        expect(reminder, read());
        expect(reminder.hashCode, read().hashCode);
        final on = reminder.withEnabled(enabled: true);
        expect(on, read(enabled: true));
        expect(on, isNot(reminder));
        expect(on.withEnabled(enabled: false), reminder);
      });
    }
  });

  test('every reminder is off unless it says otherwise', () {
    for (final reminder in [
      HydrationReminder(id: _id),
      SupplementReminder(id: _id, minuteOfDay: 540),
      RedoseAlert(id: _id),
      _alert(),
    ]) {
      expect(reminder.enabled, isFalse);
    }
    expect(HydrationReminder(id: _id).everyMinutes, 60);
  });

  test('an id that is not a UUIDv7 is refused', () {
    expect(() => RedoseAlert(id: 'redose'), throwsArgumentError);
  });

  test('reminders differ by kind, id and values', () {
    expect(RedoseAlert(id: _id), isNot(HydrationReminder(id: _id)));
    expect(RedoseAlert(id: _id), isNot(RedoseAlert(id: _other)));
    expect(_alert(), isNot(_alert(uses: 4)));
    expect(_alert().withSubstance('LSD'), _alert(substance: 'LSD'));
  });

  test('one slot per kind, and per substance for the frequency', () {
    expect(HydrationReminder(id: _id).slot, HydrationReminder(id: _other).slot);
    expect(RedoseAlert(id: _id).slot, RedoseAlert(id: _other).slot);
    expect(RedoseAlert(id: _id).slot, isNot(HydrationReminder(id: _id).slot));
    expect(_alert().slot, _alert(uses: 4).slot);
    expect(_alert().slot, isNot(_alert(substance: 'LSD').slot));
    expect(SupplementReminder(id: _id, minuteOfDay: 0).slot, isNull);
  });

  test('a kind is read by its name only', () {
    expect(ReminderKind.parse('redose'), ReminderKind.redose);
    expect(ReminderKind.parse('sleep'), isNull);
  });
}
