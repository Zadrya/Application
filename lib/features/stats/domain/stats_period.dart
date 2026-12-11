// SPDX-License-Identifier: GPL-3.0-or-later

/// The periods of the stats screen and their bars (docs/SPEC.md, "Stats";
/// docs/adr/0022-stats.md).
library;

import 'package:meta/meta.dart';

/// How long one bar of a period is.
enum StatsBucketSize {
  /// One civil day.
  day,

  /// One week, from the locale's first weekday.
  week,

  /// One calendar month.
  month,
}

/// A period of whole bars, the last one holding today (still in progress)
/// or, for a calendar year, its December.
///
/// Dates are civil dates written as midnight UTC of the date, so stepping
/// through them never meets a DST gap. The period covers the dates from
/// [start], included, to [end], excluded.
@immutable
final class StatsPeriod {
  new _(this.bucketSize, List<DateTime> starts, this.end)
    : bucketStarts = List.unmodifiable(starts);

  /// Today and the 29 days before it, one bar a day. Throws an
  /// [ArgumentError] when [today] is not a civil date.
  factory last30Days({required DateTime today}) {
    checkCivilDate(today, 'today');
    return StatsPeriod._(StatsBucketSize.day, [
      for (var back = 29; back >= 0; back--) _addDays(today, -back),
    ], _addDays(today, 1));
  }

  /// The week holding today and the 25 weeks before it, each starting on
  /// [firstWeekday] (`DateTime.monday` to `DateTime.sunday`, from the
  /// locale). Throws an [ArgumentError] when [today] is not a civil date or
  /// [firstWeekday] is out of range.
  factory last26Weeks({required DateTime today, required int firstWeekday}) {
    checkCivilDate(today, 'today');
    if (firstWeekday < DateTime.monday || firstWeekday > DateTime.sunday) {
      throw ArgumentError.value(firstWeekday, 'firstWeekday', 'not a weekday');
    }
    final current = _addDays(today, -((today.weekday - firstWeekday) % 7));
    return StatsPeriod._(StatsBucketSize.week, [
      for (var back = 25; back >= 0; back--) _addDays(current, -7 * back),
    ], _addDays(current, 7));
  }

  /// The month holding today and the 11 months before it. Throws an
  /// [ArgumentError] when [today] is not a civil date.
  factory last12Months({required DateTime today}) {
    checkCivilDate(today, 'today');
    return StatsPeriod._(StatsBucketSize.month, [
      for (var back = 11; back >= 0; back--)
        DateTime.utc(today.year, today.month - back),
    ], DateTime.utc(today.year, today.month + 1));
  }

  /// January to December of [year], one bar a month.
  factory calendarYear(int year) => StatsPeriod._(StatsBucketSize.month, [
    for (var month = 1; month <= 12; month++) DateTime.utc(year, month),
  ], DateTime.utc(year + 1));

  /// How long each bar is.
  final StatsBucketSize bucketSize;

  /// The first date of each bar, in order.
  final List<DateTime> bucketStarts;

  /// The day after the last bar.
  final DateTime end;

  /// The first date of the period.
  DateTime get start => bucketStarts.first;

  /// The index of the bar holding the civil [date], or null when [date] is
  /// outside the period.
  int? bucketOf(DateTime date) {
    if (date.isBefore(start) || !date.isBefore(end)) return null;
    var index = bucketStarts.length - 1;
    while (bucketStarts[index].isAfter(date)) {
      index--;
    }
    return index;
  }
}

/// Throws an [ArgumentError] named [name] when [date] is not a civil date
/// (midnight UTC of the date).
void checkCivilDate(DateTime date, String name) {
  if (!date.isUtc || date != DateTime.utc(date.year, date.month, date.day)) {
    throw ArgumentError.value(date, name, 'not midnight UTC of a date');
  }
}

DateTime _addDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);
