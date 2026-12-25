// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_choices.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/reminders/reminder_choices.json').readAsStringSync(),
) as Map<String, Object?>;

List<Map<String, Object?>> casesOf(String section) =>
    (fixture[section]! as List<Object?>).cast();

String idOf(Object? n) => '0197a2b0-0000-7000-8000-00000000000$n';

void main() {
  group('hydrationIntervalOptions reference cases', () {
    for (final entry in casesOf('intervals')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          hydrationIntervalOptions(entry['current']! as int),
          entry['expect'],
        );
      });
    }

    test('every preset is a valid interval', () {
      for (final minutes in hydrationPresets) {
        HydrationReminder(id: idOf(1), everyMinutes: minutes);
      }
      expect(hydrationPresets.first, HydrationReminder.minMinutes);
      expect(hydrationPresets.last, HydrationReminder.maxMinutes);
    });
  });

  group('parseWholeNumber reference cases', () {
    for (final entry in casesOf('wholeNumbers')) {
      test('${entry['name']} (${entry['source']})', () {
        expect(
          parseWholeNumber(entry['text']! as String, max: entry['max']! as int),
          entry['expect'],
        );
      });
    }
  });

  group('reminderInUse reference cases', () {
    for (final entry in casesOf('inUse')) {
      test('${entry['name']} (${entry['source']})', () {
        final rows = [
          for (final row
              in (entry['rows']! as List).cast<Map<String, Object?>>())
            if (row['kind'] == 'hydration')
              HydrationReminder(
                id: idOf(row['id']),
                enabled: row['enabled']! as bool,
              )
            else
              RedoseAlert(
                id: idOf(row['id']),
                enabled: row['enabled']! as bool,
              ),
        ];
        expect(
          reminderInUse<HydrationReminder>(rows)?.id,
          entry['expect'] == null ? null : idOf(entry['expect']),
        );
      });
    }
  });
}
