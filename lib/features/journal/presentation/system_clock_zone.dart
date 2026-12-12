// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:timezone/timezone.dart' as tz;

/// The offset of the system's local time at [instant], daylight saving
/// included: what [DateTime.toLocal] applies.
Duration systemOffsetAt(DateTime instant) =>
    instant.toUtc().toLocal().timeZoneOffset;

/// The system's local time as a zone, for when neither the experience's nor
/// the device's zone could be read (docs/adr/0034-experience-screen.md,
/// Zones). Its offset at every instant from a day before the earliest of
/// [instants] to a day after the latest is [offsetAt] there, as
/// [DateTime.toLocal] gives it, so a daylight saving change inside an
/// experience is applied to each time, never one offset to all. [name] is
/// the zone's name as shown.
tz.Location systemClockZone(
  Iterable<DateTime> instants, {
  required String name,
  Duration Function(DateTime instant) offsetAt = systemOffsetAt,
}) {
  final millis = [for (final at in instants) at.millisecondsSinceEpoch]..sort();
  const margin = Duration.millisecondsPerDay;
  const step = Duration.millisecondsPerHour;
  final from = (millis.isEmpty ? 0 : millis.first) - margin;
  final to = (millis.isEmpty ? 0 : millis.last) + margin;
  Duration offset(int ms) =>
      offsetAt(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));

  final zones = <tz.TimeZone>[];
  final transitionAt = <int>[];
  final transitionZone = <int>[];
  void begin(int at, Duration value) {
    var index = zones.indexWhere((zone) => zone.offset == value);
    if (index < 0) {
      index = zones.length;
      zones.add(tz.TimeZone(value, isDst: false, abbreviation: name));
    }
    transitionAt.add(at);
    transitionZone.add(index);
  }

  var current = offset(from);
  begin(tz.minTime, current);
  for (var at = from; at < to;) {
    final next = at + step > to ? to : at + step;
    final value = offset(next);
    if (value != current) {
      // The first millisecond with the new offset, found by bisection.
      var low = at;
      var high = next;
      while (high - low > 1) {
        final middle = low + (high - low) ~/ 2;
        if (offset(middle) == current) {
          low = middle;
        } else {
          high = middle;
        }
      }
      current = offset(high);
      begin(high, current);
    }
    at = next;
  }
  return tz.Location(name, transitionAt, transitionZone, zones);
}
