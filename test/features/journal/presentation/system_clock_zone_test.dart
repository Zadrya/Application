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

  test('each offset keeps the abbreviation the system clock had then', () {
    final before = change.subtract(const Duration(hours: 3));
    final after = change.add(const Duration(hours: 3));
    final zone = systemClockZone(
      [before, after],
      name: 'CET',
      offsetAt: clockChangingAt(change),
      nameAt: (at) => at.isBefore(change) ? 'CET' : 'CEST',
    );

    expect(zone.name, 'CET');
    expect(zoneLabelAt(zone, before), 'CET');
    expect(zoneLabelAt(zone, after), 'CEST');
  });

  test('another zone is labelled by its name', () {
    final zone = tz.Location('Europe/Somewhere', [tz.minTime], [0], [
      const tz.TimeZone(Duration.zero, isDst: false, abbreviation: 'X'),
    ]);

    expect(zoneLabelAt(zone, change), 'Europe/Somewhere');
  });

  test('the zone is built once per set of instants', () {
    final a = DateTime.utc(2026, 7, 1, 12);
    final b = DateTime.utc(2026, 7, 1, 14);
    final first = cachedSystemClockZone([a, b], name: 'local');

    expect(cachedSystemClockZone([b, a, a], name: 'local'), same(first));
    expect(cachedSystemClockZone([a], name: 'local'), isNot(same(first)));
    expect(
      cachedSystemClockZone([a], name: 'other'),
      isNot(same(cachedSystemClockZone([a], name: 'local'))),
    );
  });

  test('the zone is built again when the system offset changes', () {
    final a = DateTime.utc(2026, 7, 1, 12);
    var offset = const Duration(hours: 2);
    Duration offsetAt(DateTime _) => offset;
    final first = cachedSystemClockZone(
      [a],
      name: 'x',
      now: a,
      offsetAt: offsetAt,
    );

    expect(
      cachedSystemClockZone([a], name: 'x', now: a, offsetAt: offsetAt),
      same(first),
    );
    offset = const Duration(hours: 1);
    final second = cachedSystemClockZone(
      [a],
      name: 'x',
      now: a,
      offsetAt: offsetAt,
    );
    expect(second, isNot(same(first)));
    expect(tz.TZDateTime.from(a, second).timeZoneOffset, offset);
  });
}
