// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/presentation/system_clock_zone.dart';

/// A system clock one hour ahead of UTC that moves to two at [change].
Duration Function(DateTime) clockChangingAt(DateTime change) =>
    (at) => at.isBefore(change)
    ? const Duration(hours: 1)
    : const Duration(hours: 2);

Duration offsetIn(tz.Location zone, DateTime at) =>
    tz.TZDateTime.from(at, zone).timeZoneOffset;

void main() {
  final change = DateTime.utc(2026, 3, 29, 1);

  test('each instant gets the offset the system clock gives it', () {
    final before = change.subtract(const Duration(hours: 3));
    final after = change.add(const Duration(hours: 3));
    final zone = systemClockZone(
      [before, after],
      name: 'CET',
      offsetAt: clockChangingAt(change),
    );

    expect(zone.name, 'CET');
    expect(offsetIn(zone, before), const Duration(hours: 1));
    expect(offsetIn(zone, after), const Duration(hours: 2));
    // The change is found to the millisecond.
    expect(
      offsetIn(zone, change.subtract(const Duration(milliseconds: 1))),
      const Duration(hours: 1),
    );
    expect(offsetIn(zone, change), const Duration(hours: 2));
  });

  test('a change within a day of the times is applied too', () {
    final zone = systemClockZone(
      [change.subtract(const Duration(hours: 20))],
      name: 'CET',
      offsetAt: clockChangingAt(change),
    );

    expect(offsetIn(zone, change), const Duration(hours: 2));
  });

  test('a clock without changes is one offset', () {
    final zone = systemClockZone(
      [change],
      name: 'X',
      offsetAt: (_) => const Duration(hours: -3, minutes: -30),
    );

    expect(zone.zones, hasLength(1));
    expect(
      offsetIn(zone, DateTime.utc(2000)),
      const Duration(hours: -3, minutes: -30),
    );
  });

  test('the system clock is used by default', () {
    final at = DateTime.utc(2026, 7, 1, 12);
    final zone = systemClockZone([at], name: 'local');

    expect(offsetIn(zone, at), at.toLocal().timeZoneOffset);
  });
}
