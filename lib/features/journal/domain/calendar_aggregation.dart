// SPDX-License-Identifier: GPL-3.0-or-later

/// Calendar aggregation: the days of a month grid with the substances and
/// experiences of each day (docs/adr/0021-calendar-aggregation.md).
library;

import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

/// Which ingestions the calendar shows; null shows all.
@immutable
final class CalendarFilter {
  /// Creates a filter.
  const new({this.substances, this.consumers});

  /// The substances to show.
  final Set<String>? substances;

  /// The consumers to show, with null for the user.
  final Set<String?>? consumers;

  bool _shows(Ingestion ingestion) =>
      (substances?.contains(ingestion.substanceRef) ?? true) &&
      (consumers?.contains(ingestion.consumerName) ?? true);
}

/// An experience on one day of the calendar.
@immutable
final class CalendarExperience {
  /// Creates the entry.
  const new({required this.experienceId, required this.isContinuation});

  /// The experience.
  final String experienceId;

  /// Whether it started on an earlier day.
  final bool isContinuation;

  @override
  bool operator ==(Object other) =>
      other is CalendarExperience &&
      other.experienceId == experienceId &&
      other.isContinuation == isContinuation;

  @override
  int get hashCode => Object.hash(experienceId, isContinuation);

  @override
  String toString() => 'CalendarExperience($experienceId, $isContinuation)';
}

/// One cell of the month grid.
@immutable
final class CalendarDay {
  /// Creates the day.
  const new({
    required this.date,
    required this.isInMonth,
    required this.substances,
    required this.experiences,
    required this.intensity,
  });

  /// The civil date, as midnight UTC of that date.
  final DateTime date;

  /// Whether the day belongs to the month, not to the weeks around it.
  final bool isInMonth;

  /// Every substance active on the day, by the start of its first active
  /// ingestion; the screen shows a few and "+N".
  final List<String> substances;

  /// The experiences active on the day, by their first ingestion.
  final List<CalendarExperience> experiences;

  /// How many ingestions started on the day.
  final int intensity;
}

/// The grid of [month] of [year], in whole weeks starting on [firstWeekday]
/// (`DateTime.monday` to `DateTime.sunday`, from the locale).
///
/// An ingestion is active from its start to [activeUntil] (by default its
/// end, or its start), and each instant is placed on a date in the zone it
/// was logged in, found by [locate] (by default the `timezone` database,
/// with UTC for a zone it does not know). Planned ingestions and those the
/// [filter] hides are left out. Throws an [ArgumentError] for a month or
/// weekday out of range, and a [StateError] when [locate] is the default and
/// the time zone database was not initialized.
List<CalendarDay> calendarMonth({
  required int year,
  required int month,
  required int firstWeekday,
  required Iterable<Ingestion> ingestions,
  CalendarFilter filter = const CalendarFilter(),
  DateTime Function(Ingestion)? activeUntil,
  tz.Location Function(String zoneId)? locate,
}) {
  RangeError.checkValueInInterval(month, 1, 12, 'month');
  RangeError.checkValueInInterval(firstWeekday, 1, 7, 'firstWeekday');
  final zoneOf = locate ?? _locate;
  final until =
      activeUntil ?? (ingestion) => ingestion.endAt ?? ingestion.startAt;
  final firstOfMonth = DateTime.utc(year, month);
  final first = _addDays(
    firstOfMonth,
    -((firstOfMonth.weekday - firstWeekday) % 7),
  );
  final lastOfMonth = DateTime.utc(year, month + 1, 0);
  final last = _addDays(
    lastOfMonth,
    (firstWeekday + 6 - lastOfMonth.weekday) % 7,
  );
  final happened =
      ingestions.where((ingestion) => !ingestion.isPlanned).toList()
        ..sort((a, b) {
          final byStart = a.startAt.compareTo(b.startAt);
          return byStart != 0 ? byStart : a.id.compareTo(b.id);
        });
  DateTime dateOf(DateTime instant, Ingestion ingestion) {
    final local = tz.TZDateTime.from(instant, zoneOf(ingestion.zoneId));
    return DateTime.utc(local.year, local.month, local.day);
  }

  final experienceStart = <String, DateTime>{};
  for (final ingestion in happened) {
    final date = dateOf(ingestion.startAt, ingestion);
    final known = experienceStart[ingestion.experienceId];
    if (known == null || date.isBefore(known)) {
      experienceStart[ingestion.experienceId] = date;
    }
  }
  final substances = <DateTime, Set<String>>{};
  final experiences = <DateTime, Set<String>>{};
  final intensity = <DateTime, int>{};
  for (final ingestion in happened.where(filter._shows)) {
    final start = dateOf(ingestion.startAt, ingestion);
    final end = dateOf(_latest(until(ingestion), ingestion.startAt), ingestion);
    intensity[start] = (intensity[start] ?? 0) + 1;
    for (
      var day = start.isBefore(first) ? first : start;
      !day.isAfter(end) && !day.isAfter(last);
      day = _addDays(day, 1)
    ) {
      (substances[day] ??= {}).add(ingestion.substanceRef);
      (experiences[day] ??= {}).add(ingestion.experienceId);
    }
  }
  return [
    for (var day = first; !day.isAfter(last); day = _addDays(day, 1))
      CalendarDay(
        date: day,
        isInMonth: day.month == month,
        substances: List.unmodifiable(substances[day] ?? const <String>{}),
        experiences: List.unmodifiable([
          for (final id in experiences[day] ?? const <String>{})
            CalendarExperience(
              experienceId: id,
              isContinuation: experienceStart[id]!.isBefore(day),
            ),
        ]),
        intensity: intensity[day] ?? 0,
      ),
  ];
}

DateTime _addDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

tz.Location _locate(String zoneId) {
  if (!tz.timeZoneDatabase.isInitialized) {
    throw StateError('the time zone database is not initialized');
  }
  try {
    return tz.getLocation(zoneId);
  } on tz.LocationNotFoundException {
    return tz.UTC;
  }
}
