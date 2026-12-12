// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/calendar_aggregation.dart';
import 'package:zadrya/features/journal/domain/calendar_screen_rules.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

export 'package:zadrya/features/journal/domain/calendar_aggregation.dart';

part 'calendar_providers.g.dart';

/// Every ingestion the calendar reads, with its end of activity, built once
/// per change of the journal or the dataset
/// (docs/adr/0032-calendar-screen.md).
@immutable
final class CalendarSource {
  /// Creates the source.
  new({
    required List<Ingestion> ingestions,
    required Map<String, DateTime> activeUntil,
    required List<ReadProblem> problems,
    required this.durationsUnavailable,
    List<String> journalCompanions = const [],
  }) : ingestions = List.unmodifiable(ingestions),
       zoneUnreadable = Set.unmodifiable({
         for (final p in problems.whereType<ZoneReadAsUtc>()) p.rowId,
       }),
       _activeUntil = Map.unmodifiable(activeUntil),
       problems = List.unmodifiable(problems),
       substances = List.unmodifiable(
         {for (final i in ingestions) i.substanceRef}.toList()..sort(),
       ),
       companions = List.unmodifiable(
         companionsWith(journalCompanions, [
           for (final i in ingestions) i.consumerName,
         ]),
       );

  /// The ingestions that could be read, oldest first.
  final List<Ingestion> ingestions;

  final Map<String, DateTime> _activeUntil;

  /// The rows the journal skipped or changed while reading them.
  final List<ReadProblem> problems;

  /// The ingestions whose stored zone could not be read: the data layer
  /// read it as `UTC`, so their days are flagged and their times are not
  /// shown as UTC facts.
  final Set<String> zoneUnreadable;

  /// Whether the dataset could not be read, so every ingestion is active
  /// only until its end or start.
  final bool durationsUnavailable;

  /// Every substance in the journal, by reference, for the filter.
  final List<String> substances;

  /// Every companion in the journal, for the filter: the journal's
  /// companions list (one spelling per person, counted over every row,
  /// docs/adr/0038-consumer-names.md), and any person it lacks.
  final List<String> companions;

  /// The end of activity of [ingestion] (`calendarActiveUntil`).
  DateTime activeUntil(Ingestion ingestion) =>
      _activeUntil[ingestion.id] ?? ingestion.endAt ?? ingestion.startAt;
}

/// The calendar's ingestions. Fails when the journal cannot be read, so the
/// screen never shows an empty month for a read that failed; a dataset that
/// cannot be read only shortens activity, and says so. A companions list
/// that cannot be read never hides the month: the filter then lists the
/// spellings of the calendar's own rows (docs/adr/0038-consumer-names.md).
@riverpod
Future<CalendarSource> calendarSource(Ref ref) async {
  final read = await ref.watch(allIngestionsProvider.future);
  List<String> companions;
  try {
    companions = await ref.watch(companionNamesProvider.future);
  } on Object {
    companions = const [];
  }
  SubstanceCatalog? catalog;
  var durationsUnavailable = false;
  try {
    catalog = await ref.watch(substanceCatalogProvider.future);
  } on Object {
    durationsUnavailable = true;
  }
  return CalendarSource(
    ingestions: read.items,
    activeUntil: {
      for (final ingestion in read.items)
        ingestion.id: calendarActiveUntil(
          ingestion,
          catalog?.substance(ingestion.substanceRef)?.roas,
        ),
    },
    problems: read.problems,
    durationsUnavailable: durationsUnavailable,
    journalCompanions: companions,
  );
}

/// The grid of one month, computed once per month, week start and filter,
/// not in `build` (docs/SPEC.md, Non-functional requirements: 120 Hz). It
/// is synchronous over a loaded [calendarSource] (the screen watches it
/// only then), so a new page never shows a loading frame; the screen keeps
/// the neighbouring months built, which computes them before a swipe.
/// Throws when the source is not loaded.
@riverpod
CalendarMonth calendarMonthGrid(
  Ref ref, {
  required int year,
  required int month,
  required int firstWeekday,
  required CalendarFilter filter,
}) {
  final source = ref.watch(calendarSourceProvider).requireValue;
  return calendarMonth(
    year: year,
    month: month,
    firstWeekday: firstWeekday,
    ingestions: source.ingestions,
    activeUntil: source.activeUntil,
    filter: filter,
    zoneUnreadable: source.zoneUnreadable,
  );
}

/// Today's date in the device's zone, as midnight UTC of that date (the
/// form of `CalendarDay.date`). Until the zone is read, when the channel
/// could only give its UTC fallback (`DeviceZone.isFallback`), or when the
/// time zone database does not know the zone, the system's local time gives
/// the date: the fallback is not the device's zone, and the calendar never
/// waits on the platform channel.
@riverpod
DateTime calendarToday(Ref ref) {
  final now = ref.watch(clockProvider).now();
  final zone = ref.watch(currentDeviceZoneProvider).value;
  final location =
      zone == null || zone.isFallback || !tz.timeZoneDatabase.isInitialized
      ? null
      : tz.timeZoneDatabase.locations[zone.id];
  final local = location == null
      ? now.toLocal()
      : tz.TZDateTime.from(now, location);
  return DateTime.utc(local.year, local.month, local.day);
}

/// Reads the journal again for the calendar after a failure: the stream,
/// the gathered source and every month computed from it.
void retryCalendarReads(WidgetRef ref) {
  ref
    ..invalidate(allIngestionsProvider)
    ..invalidate(calendarSourceProvider)
    ..invalidate(calendarMonthGridProvider);
}

/// Values by id, and whether every row could be read.
typedef CalendarLookup<T> = ({Map<String, T> byId, bool isComplete});

/// The experiences by id, for the day sheet's titles.
@riverpod
Future<CalendarLookup<Experience>> calendarExperiences(Ref ref) async {
  final read = await ref.watch(experiencesProvider.future);
  return (
    byId: {for (final e in read.items) e.id: e},
    isComplete: read.isComplete,
  );
}

/// The names of the custom substances by id. A name that cannot be read is
/// named as unavailable, and the screen says so.
@riverpod
Future<CalendarLookup<String>> calendarCustomNames(Ref ref) async {
  final read = await ref.watch(customSubstancesProvider.future);
  return (
    byId: {for (final s in read.items) s.id: s.name},
    isComplete: read.isComplete,
  );
}
