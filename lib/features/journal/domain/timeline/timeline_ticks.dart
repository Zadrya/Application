// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/timeline/timeline_layout.dart';

/// How the timeline labels time (docs/SPEC.md, Timeline: clock time or
/// relative time mode).
enum TimelineTimeMode {
  /// The wall-clock time in the experience's zone.
  clock,

  /// The time since the first ingestion.
  relative,
}

/// The steps between ticks, in minutes, from the smallest: 15 and 30
/// minutes; 1, 2, 3, 4, 6 and 12 hours; 1, 2, 3 and 7 days.
const tickSteps = [
  15,
  30,
  60,
  120,
  180,
  240,
  360,
  720,
  1440,
  2880,
  4320,
  10080,
];

/// One tick of the time axis.
@immutable
final class TimelineTick {
  /// Creates the tick.
  const new({
    required this.at,
    required this.sinceOrigin,
    required this.local,
    required this.repeated,
  });

  /// The instant, in UTC.
  final DateTime at;

  /// The time since the origin (negative before it): the relative label.
  final Duration sinceOrigin;

  /// The wall-clock time in the zone: the clock label.
  final tz.TZDateTime local;

  /// Whether [local]'s wall time happens twice in the zone (the hour a
  /// daylight saving change repeats): its clock label needs the offset.
  final bool repeated;
}

/// The ticks of a window, and the step between them in minutes.
@immutable
final class TimelineTicks {
  /// Creates the ticks.
  const new(this.step, this.ticks);

  /// Minutes between ticks.
  final int step;

  /// The ticks, in order.
  final List<TimelineTick> ticks;

  /// The shortest time between two consecutive ticks, or null for fewer
  /// than two: shorter than [step] around a daylight saving change, where
  /// labels need the most room.
  Duration? get smallestGap {
    Duration? gap;
    for (var i = 1; i < ticks.length; i++) {
      final next = ticks[i].at.difference(ticks[i - 1].at);
      if (gap == null || next < gap) gap = next;
    }
    return gap;
  }
}

/// The ticks of [window] with the smallest of [tickSteps] that gives at
/// most [maxTicks] of them (a limit below one counts as one; the largest
/// step when none fits). In [TimelineTimeMode.relative] they fall on whole
/// steps from [origin]; in [TimelineTimeMode.clock] on whole steps of the
/// wall clock in [zone] from local midnight (for steps of a day or more,
/// on the first instant of every so many local days, counted from the
/// first day that starts in the window; a day whose midnight is skipped
/// starts when the gap ends). A wall time that does not exist (a daylight
/// saving gap) gets no tick, and one that happens twice gets one each time,
/// flagged [TimelineTick.repeated].
///
/// A given [step], one of [tickSteps], is used whatever the count, so that
/// the caller can try each step against the room its labels need. Throws an
/// [ArgumentError] for a [step] outside [tickSteps].
TimelineTicks timelineTicks(
  TimelineWindow window, {
  required TimelineTimeMode mode,
  required tz.Location zone,
  required DateTime origin,
  int maxTicks = 1,
  int? step,
}) {
  if (step != null && !tickSteps.contains(step)) {
    throw ArgumentError.value(step, 'step', 'not one of tickSteps');
  }
  final limit = step != null
      ? 1 << 30
      : maxTicks < 1
      ? 1
      : maxTicks;
  late List<DateTime> instants;
  var chosen = tickSteps.last;
  for (final step in step == null ? tickSteps : [step]) {
    instants = switch (mode) {
      TimelineTimeMode.relative => _relative(window, origin, step),
      TimelineTimeMode.clock => _clock(window, zone, step),
    };
    chosen = step;
    if (instants.length <= limit) break;
  }
  return TimelineTicks(chosen, [
    for (final at in instants) _tick(at, origin, zone),
  ]);
}

TimelineTick _tick(DateTime at, DateTime origin, tz.Location zone) {
  final local = tz.TZDateTime.from(at, zone);
  return TimelineTick(
    at: at,
    sinceOrigin: at.difference(origin),
    local: local,
    repeated:
        _wallInstants(
          zone,
          DateTime.utc(local.year, local.month, local.day),
          local.hour,
          local.minute,
        ).length >
        1,
  );
}

List<DateTime> _relative(TimelineWindow window, DateTime origin, int step) {
  final stepMicros = step * Duration.microsecondsPerMinute;
  final fromStart = window.start.difference(origin).inMicroseconds;
  final fromEnd = window.end.difference(origin).inMicroseconds;
  final firstK = -_floorDiv(-fromStart, stepMicros);
  final lastK = _floorDiv(fromEnd, stepMicros);
  return [
    for (var k = firstK; k <= lastK; k++)
      origin.add(Duration(microseconds: k * stepMicros)),
  ];
}

List<DateTime> _clock(TimelineWindow window, tz.Location zone, int step) {
  final startLocal = tz.TZDateTime.from(window.start, zone);
  final endLocal = tz.TZDateTime.from(window.end, zone);
  final days = <DateTime>[];
  for (
    var day = DateTime.utc(startLocal.year, startLocal.month, startLocal.day);
    !day.isAfter(DateTime.utc(endLocal.year, endLocal.month, endLocal.day));
    day = DateTime.utc(day.year, day.month, day.day + 1)
  ) {
    days.add(day);
  }
  final result = <DateTime>[];
  void addWall(DateTime day, int minuteOfDay) {
    final hour = minuteOfDay ~/ 60;
    final minute = minuteOfDay % 60;
    for (final at in _wallInstants(zone, day, hour, minute)) {
      if (window.contains(at)) result.add(at);
    }
  }

  if (step < Duration.minutesPerDay) {
    for (final day in days) {
      for (var m = 0; m < Duration.minutesPerDay; m += step) {
        addWall(day, m);
      }
    }
  } else {
    final every = step ~/ Duration.minutesPerDay;
    var index = 0;
    for (final day in days) {
      final first = _firstInstantOf(zone, day);
      if (first == null || !window.contains(first)) continue;
      if (index % every == 0) result.add(first);
      index++;
    }
  }
  result.sort();
  return result;
}

/// The instants whose wall time in [zone] is [hour]:[minute] of [day]: none
/// in a gap, two in a repeated hour.
List<DateTime> _wallInstants(
  tz.Location zone,
  DateTime day,
  int hour,
  int minute,
) {
  final wall = DateTime.utc(day.year, day.month, day.day, hour, minute);
  final found = <DateTime>{};
  for (final hours in _probeHours) {
    final probe = wall.add(Duration(hours: hours));
    final offset = zone.timeZone(probe.millisecondsSinceEpoch).offset;
    final candidate = wall.subtract(
      Duration(milliseconds: offset.inMilliseconds),
    );
    final local = tz.TZDateTime.from(candidate, zone);
    if (local.year == day.year &&
        local.month == day.month &&
        local.day == day.day &&
        local.hour == hour &&
        local.minute == minute) {
      found.add(candidate);
    }
  }
  return found.toList()..sort();
}

/// The first instant of [day] in [zone]: its midnight (the earlier one when
/// it happens twice), the end of the gap when midnight is skipped, or null
/// when the zone skipped the whole day (Pacific/Apia, 2011-12-30).
DateTime? _firstInstantOf(tz.Location zone, DateTime day) {
  final midnights = _wallInstants(zone, day, 0, 0);
  if (midnights.isNotEmpty) return midnights.first;
  final wall = DateTime.utc(day.year, day.month, day.day);
  final candidates = [
    for (final hours in _probeHours)
      wall.subtract(
        zone
            .timeZone(wall.add(Duration(hours: hours)).millisecondsSinceEpoch)
            .offset,
      ),
  ]..sort();
  for (final candidate in candidates) {
    final local = tz.TZDateTime.from(candidate, zone);
    if (local.year == day.year &&
        local.month == day.month &&
        local.day == day.day) {
      return candidate;
    }
  }
  return null;
}

/// Hours around a wall time at which to read the zone's offset: every
/// offset the zone could have around that day.
const _probeHours = [-26, -14, -2, 2, 14, 26];

/// [a] divided by the positive [b], rounded down.
int _floorDiv(int a, int b) => a >= 0 ? a ~/ b : -((-a + b - 1) ~/ b);
