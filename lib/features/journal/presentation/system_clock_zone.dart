// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:timezone/timezone.dart' as tz;

/// The offset of the system's local time at [instant], daylight saving
/// included: what [DateTime.toLocal] applies.
Duration systemOffsetAt(DateTime instant) =>
    instant.toUtc().toLocal().timeZoneOffset;

/// The abbreviation of the system's local time at [instant] ("CET" in
/// winter, "CEST" in summer): what [DateTime.timeZoneName] gives there.
String systemNameAt(DateTime instant) => instant.toUtc().toLocal().timeZoneName;

/// The system's local time as a zone ([systemClockZone]).
final class SystemClockLocation extends tz.Location {
  /// Creates the zone.
  new(super.name, super.transitionAt, super.transitionZone, super.zones);
}

/// The zone name shown next to [instant] in [zone]: for the system's local
/// time, the abbreviation it had at that instant, so a summer time never
/// reads as winter time; otherwise the zone's name.
String zoneLabelAt(tz.Location zone, DateTime instant) =>
    zone is SystemClockLocation
    ? tz.TZDateTime.from(instant, zone).timeZoneName
    : zone.name;

(String, tz.Location)? _cached;

/// [systemClockZone] over [instants] with [name], built again only when the
/// set of instants, [name] or the system's current offset ([offsetAt] at
/// [now]) changes, not at every build of a screen: a change of the system's
/// zone or of its rules while the app runs builds it again.
tz.Location cachedSystemClockZone(
  Iterable<DateTime> instants, {
  required String name,
  DateTime? now,
  Duration Function(DateTime instant) offsetAt = systemOffsetAt,
}) {
  final millis = {for (final at in instants) at.millisecondsSinceEpoch}.toList()
    ..sort();
  final offset = offsetAt(now ?? DateTime.now());
  final key = '$name|${offset.inMinutes}|${millis.join(',')}';
  if (_cached case (final cachedKey, final zone) when cachedKey == key) {
    return zone;
  }
  final zone = systemClockZone(instants, name: name, offsetAt: offsetAt);
  _cached = (key, zone);
  return zone;
}

/// The system's local time as a zone, for when neither the experience's nor
/// the device's zone could be read (docs/adr/0034-experience-screen.md,
/// Zones). Its offset at every instant from a day before the earliest of
/// [instants] to a day after the latest is [offsetAt] there, as
/// [DateTime.toLocal] gives it, so a daylight saving change inside an
/// experience is applied to each time, never one offset to all; each offset
/// has the abbreviation [nameAt] gives where it starts. [name] is the zone's
/// name as shown.
SystemClockLocation systemClockZone(
  Iterable<DateTime> instants, {
  required String name,
  Duration Function(DateTime instant) offsetAt = systemOffsetAt,
  String Function(DateTime instant) nameAt = systemNameAt,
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
    final abbreviation = nameAt(
      DateTime.fromMillisecondsSinceEpoch(
        at == tz.minTime ? from : at,
        isUtc: true,
      ),
    );
    var index = zones.indexWhere(
      (zone) => zone.offset == value && zone.abbreviation == abbreviation,
    );
    if (index < 0) {
      index = zones.length;
      zones.add(tz.TimeZone(value, isDst: false, abbreviation: abbreviation));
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
  return SystemClockLocation(name, transitionAt, transitionZone, zones);
}
