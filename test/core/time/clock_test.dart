// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/time/clock.dart';

void main() {
  test('the system clock is UTC, in whole milliseconds', () {
    final before = DateTime.now().toUtc();
    final now = const SystemClock().now();
    expect(now.isUtc, isTrue);
    expect(now.microsecond, 0);
    expect(
      now.difference(before).inSeconds.abs(),
      lessThan(5),
      reason: 'it reads the device clock',
    );
  });

  test('truncation drops the microseconds and converts to UTC', () {
    final local = DateTime(2026, 12, 1, 10, 0, 0, 1, 999);
    final truncated = truncateToMilliseconds(local);
    expect(truncated.isUtc, isTrue);
    expect(truncated.microsecond, 0);
    expect(truncated.millisecondsSinceEpoch, local.millisecondsSinceEpoch);
  });

  test('a fixed clock stays put until set or advanced', () {
    final clock = FixedClock(DateTime.utc(2026, 12, 1, 0, 0, 0, 0, 500));
    expect(clock.now(), DateTime.utc(2026, 12));
    expect(clock.now(), DateTime.utc(2026, 12));
    clock.advance(const Duration(minutes: 5));
    expect(clock.now(), DateTime.utc(2026, 12, 1, 0, 5));
    clock.set(DateTime.utc(2027, 1, 1, 0, 0, 0, 0, 1));
    expect(clock.now(), DateTime.utc(2027));
  });
}
