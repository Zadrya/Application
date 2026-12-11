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
  const new({required this.at, required this.sinceOrigin, required this.local});

  /// The instant, in UTC.
  final DateTime at;

  /// The time since the origin (negative before it): the relative label.
  final Duration sinceOrigin;

  /// The wall-clock time in the zone: the clock label.
  final tz.TZDateTime local;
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
}

/// The ticks of [window] with the smallest of [tickSteps] that gives at
/// most [maxTicks] of them (a limit below one counts as one; the largest
/// step when none fits). In [TimelineTimeMode.relative] they fall on whole
/// steps from [origin]; in [TimelineTimeMode.clock] on whole steps of the
/// wall clock in [zone] from local midnight (for steps of a day or more,
/// on every so many local midnights from the first in the window). A wall
/// time that does not exist (a daylight saving gap) gets no tick, and one
/// that happens twice gets one each time.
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
    for (final at in instants)
      TimelineTick(
        at: at,
        sinceOrigin: at.difference(origin),
        local: tz.TZDateTime.from(at, zone),
      ),
  ]);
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
    for (final day in days) {
      addWall(day, 0);
    }
    final every = step ~/ Duration.minutesPerDay;
    return [
      for (final (i, at) in result.indexed)
        if (i % every == 0) at,
    ];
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
  // Every offset the zone could have around that day.
  for (final hours in const [-26, -14, -2, 2, 14, 26]) {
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

/// [a] divided by the positive [b], rounded down.
int _floorDiv(int a, int b) => a >= 0 ? a ~/ b : -((-a + b - 1) ~/ b);
