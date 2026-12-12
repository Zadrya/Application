// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/domain/update_schedule.dart';

/// The reference cases (test/fixtures/README.md).
final Map<String, Object?> fixture = jsonDecode(
  File('test/fixtures/dataset/update_schedule.json').readAsStringSync(),
) as Map<String, Object?>;

void main() {
  group('isCheckDue reference cases', () {
    for (final raw in fixture['cases']! as List<Object?>) {
      final entry = raw! as Map<String, Object?>;
      test('${entry['name']} (${entry['source']})', () {
        final last = entry['lastCheckAt'] as String?;
        expect(
          isCheckDue(
            last == null ? null : DateTime.parse(last),
            DateTime.parse(entry['now']! as String),
          ),
          entry['expect'],
        );
      });
    }
  });

  test('the interval is 7 days', () {
    expect(updateCheckInterval, const Duration(days: 7));
  });

  test('a local and a UTC time of the same instant give the same answer', () {
    final now = DateTime.utc(2026, 12, 12, 9);
    final last = now.subtract(updateCheckInterval);
    expect(isCheckDue(last.toLocal(), now), isTrue);
    expect(isCheckDue(last, now.toLocal()), isTrue);
  });
}
