// SPDX-License-Identifier: GPL-3.0-or-later

/// Calendar aggregation: the days of a month grid with the substances and
/// experiences of each day (docs/adr/0021-calendar-aggregation.md).
library;

import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

/// Which ingestions the calendar shows; null shows all.
@immutable
final class CalendarFilter {
  /// Creates a filter, with unmodifiable copies of the sets.
  new({Set<String>? substances, Set<String?>? consumers})
    : substances = substances == null ? null : Set.unmodifiable(substances),
      consumers = consumers == null ? null : Set.unmodifiable(consumers);

  /// The substances to show.
  final Set<String>? substances;

  /// The consumers to show, with null for the user, compared by
  /// [sameConsumer].
  final Set<String?>? consumers;

  /// Whether [ingestion] passes the filter (planned or not).
  bool shows(Ingestion ingestion) =>
      (substances?.contains(ingestion.substanceRef) ?? true) &&
      (consumers?.any((c) => sameConsumer(c, ingestion.consumerName)) ?? true);

  @override
  bool operator ==(Object other) =>
      other is CalendarFilter &&
      _sameSet(other.substances, substances) &&
      _sameSet(other.consumers, consumers);

  @override
  int get hashCode => Object.hash(_setHash(substances), _setHash(consumers));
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
  /// Creates the day, with unmodifiable copies of the lists.
  new({
    required this.date,
    required this.isInMonth,
    required List<String> substances,
    required List<CalendarExperience> experiences,
    required this.intensity,
    required this.hasUnresolvedZone,
  }) : substances = List.unmodifiable(substances),
       experiences = List.unmodifiable(experiences);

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

  /// Whether an ingestion on the day, or the first ingestion of an
  /// experience on the day, was logged in a zone the time zone database does
  /// not know, so it was placed by its UTC date.
  final bool hasUnresolvedZone;

  @override
  bool operator ==(Object other) =>
      other is CalendarDay &&
      other.date == date &&
      other.isInMonth == isInMonth &&
      _sameList(other.substances, substances) &&
      _sameList(other.experiences, experiences) &&
      other.intensity == intensity &&
      other.hasUnresolvedZone == hasUnresolvedZone;

  @override
  int get hashCode => Object.hash(
    date,
    isInMonth,
    Object.hashAll(substances),
    Object.hashAll(experiences),
    intensity,
    hasUnresolvedZone,
  );

  @override
  String toString() =>
      'CalendarDay($date, in month $isInMonth, $substances, $experiences, '
      'intensity $intensity, unresolved zone $hasUnresolvedZone)';
}

/// A month grid and the zones it could not resolve.
@immutable
final class CalendarMonth {
  /// Creates the month, with unmodifiable copies of the collections.
  new({required List<CalendarDay> days, required Set<String> unresolvedZones})
    : days = List.unmodifiable(days),
      unresolvedZones = Set.unmodifiable(unresolvedZones);

  /// Whole weeks covering the month.
  final List<CalendarDay> days;

  /// The zone identifiers the time zone database does not know, of shown
  /// ingestions and of the first ingestion of each shown experience; their
  /// ingestions are placed by their UTC date.
  final Set<String> unresolvedZones;

  @override
  bool operator ==(Object other) =>
      other is CalendarMonth &&
      _sameList(other.days, days) &&
      _sameSet(other.unresolvedZones, unresolvedZones);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(days), _setHash(unresolvedZones));
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameSet<T>(Set<T>? a, Set<T>? b) =>
    a == null || b == null ? a == b : a.length == b.length && a.containsAll(b);

int _setHash(Set<Object?>? set) =>
    set == null ? null.hashCode : Object.hashAllUnordered(set);

/// The grid of [month] of [year], in whole weeks starting on [firstWeekday]
/// (`DateTime.monday` to `DateTime.sunday`, from the locale).
///
/// Pass every ingestion of each experience that touches the grid, not only
/// those inside it: the start date of an experience comes from its earliest
/// ingestion. An ingestion is active from its start to [activeUntil] (the
/// end of its effects from the curve model, or its end or start when there
/// is no duration data), and each instant is placed on a date in the zone it
/// was logged in, found by [locate] (by default the `timezone` database).
/// A zone that [locate] does not know (null) is placed by its UTC date and
/// reported. The ingestions named in [zoneUnreadable] (their stored zone
/// could not be read, so the data layer read it as `UTC`) are placed by
/// their UTC date and flagged the same way, but their zone is not listed in
/// `unresolvedZones`: it is not known. Planned ingestions and those the
/// [filter] hides are left out.
/// Throws an [ArgumentError] for a month or weekday out of range or an
/// [activeUntil] that is not whole UTC milliseconds, and a
/// [StateError] when [locate] is the default and the time zone database was
/// not initialized.
CalendarMonth calendarMonth({
  required int year,
  required int month,
  required int firstWeekday,
  required Iterable<Ingestion> ingestions,
  required DateTime Function(Ingestion) activeUntil,
  CalendarFilter? filter,
  tz.Location? Function(String zoneId)? locate,
  Set<String> zoneUnreadable = const {},
}) {
  RangeError.checkValueInInterval(month, 1, 12, 'month');
  RangeError.checkValueInInterval(firstWeekday, 1, 7, 'firstWeekday');
  final zoneOf = locate ?? _locate;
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
  final unresolved = <String>{};
  bool isUnresolved(Ingestion ingestion) =>
      zoneUnreadable.contains(ingestion.id) || zoneOf(ingestion.zoneId) == null;
  DateTime dateOf(DateTime instant, Ingestion ingestion) {
    final zone = zoneUnreadable.contains(ingestion.id)
        ? null
        : zoneOf(ingestion.zoneId);
    final local = zone == null ? instant : tz.TZDateTime.from(instant, zone);
    return DateTime.utc(local.year, local.month, local.day);
  }

  // The first ingestion by instant starts the experience, on its own date.
  final firstOf = <String, Ingestion>{};
  for (final ingestion in happened) {
    firstOf.putIfAbsent(ingestion.experienceId, () => ingestion);
  }
  final experienceStart = {
    for (final MapEntry(:key, :value) in firstOf.entries)
      key: dateOf(value.startAt, value),
  };
  final substances = <DateTime, Set<String>>{};
  final experiences = <DateTime, Set<String>>{};
  final intensity = <DateTime, int>{};
  final flagged = <DateTime>{};
  for (final ingestion in happened.where(filter?.shows ?? (_) => true)) {
    final unresolvedHere = isUnresolved(ingestion);
    if (zoneOf(ingestion.zoneId) == null) unresolved.add(ingestion.zoneId);
    final start = dateOf(ingestion.startAt, ingestion);
    final until = activeUntil(ingestion);
    checkInstant(until, 'activeUntil');
    final end = dateOf(_latest(until, ingestion.startAt), ingestion);
    intensity[start] = (intensity[start] ?? 0) + 1;
    for (
      var day = start.isBefore(first) ? first : start;
      !day.isAfter(end) && !day.isAfter(last);
      day = _addDays(day, 1)
    ) {
      (substances[day] ??= {}).add(ingestion.substanceRef);
      (experiences[day] ??= {}).add(ingestion.experienceId);
      if (unresolvedHere) flagged.add(day);
    }
  }
  // A continuation decided through an unknown zone is reported too, even
  // when the filter hides the first ingestion.
  for (final MapEntry(key: day, value: ids) in experiences.entries) {
    for (final id in ids) {
      final first = firstOf[id]!;
      if (isUnresolved(first)) {
        if (zoneOf(first.zoneId) == null) unresolved.add(first.zoneId);
        flagged.add(day);
      }
    }
  }
  return CalendarMonth(
    days: [
      for (var day = first; !day.isAfter(last); day = _addDays(day, 1))
        CalendarDay(
          date: day,
          isInMonth: day.month == month,
          substances: [...?substances[day]],
          experiences: [
            for (final id in experiences[day] ?? const <String>{})
              CalendarExperience(
                experienceId: id,
                isContinuation: experienceStart[id]!.isBefore(day),
              ),
          ],
          intensity: intensity[day] ?? 0,
          hasUnresolvedZone: flagged.contains(day),
        ),
    ],
    unresolvedZones: unresolved,
  );
}

DateTime _addDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

tz.Location? _locate(String zoneId) {
  if (!tz.timeZoneDatabase.isInitialized) {
    throw StateError('the time zone database is not initialized');
  }
  return tz.timeZoneDatabase.locations[zoneId];
}
