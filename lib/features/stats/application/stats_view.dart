// SPDX-License-Identifier: GPL-3.0-or-later

/// What the stats screens show, built from the journal and the dataset with
/// the stats and tolerance domains (docs/SPEC.md, "Stats" and "Tolerance";
/// UC-08; docs/adr/0033-stats-and-tolerance-screens.md).
library;

import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/stats/domain/dose_history.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/tolerance/tolerance_model.dart';

/// The periods the user can pick (docs/adr/0022-stats.md, "Periods").
enum StatsPeriodKind {
  /// Today and the 29 days before it.
  last30Days,

  /// The current week and the 25 before it.
  last26Weeks,

  /// The current month and the 11 before it.
  last12Months,

  /// January to December of one year.
  calendarYear,
}

/// Places an instant on a civil date in an IANA zone; null when the zone is
/// not known (it is then placed by its UTC date and reported).
typedef ZoneLocator = tz.Location? Function(String zoneId);

tz.Location? _defaultLocate(String zoneId) {
  if (!tz.timeZoneDatabase.isInitialized) {
    throw StateError('the time zone database is not initialized');
  }
  return tz.timeZoneDatabase.locations[zoneId];
}

/// The civil date (midnight UTC of the date) of [instant] in [zoneId], and
/// whether the zone was known. An unknown zone gives the UTC date, the
/// calendar's rule (docs/adr/0021-calendar-aggregation.md).
({DateTime date, bool resolved}) civilDateIn(
  DateTime instant,
  String zoneId, {
  ZoneLocator? locate,
}) {
  final zone = (locate ?? _defaultLocate)(zoneId);
  final local = zone == null
      ? instant.toUtc()
      : tz.TZDateTime.from(instant, zone);
  return (
    date: DateTime.utc(local.year, local.month, local.day),
    resolved: zone != null,
  );
}

/// Everything the stats screens read, loaded together so that the screens
/// show either all of it or a read error, never a part.
@immutable
final class StatsSources {
  /// Creates the sources.
  new({
    required this.ingestions,
    required this.customSubstances,
    required this.customUnits,
    required List<String> companions,
    required this.catalog,
    required this.now,
    required this.deviceZoneId,
    required this.deviceZoneIsFallback,
  }) : companions = List.unmodifiable(companions),
       tolerance = ToleranceCatalog.of(catalog.dataset);

  /// Every ingestion, with the rows that could not be read.
  final JournalRead<Ingestion> ingestions;

  /// The custom substances, with their read problems.
  final JournalRead<CustomSubstance> customSubstances;

  /// The custom units, archived ones included, with their read problems.
  final JournalRead<CustomUnit> customUnits;

  /// The companions' names, for the consumer filter.
  final List<String> companions;

  /// The active dataset.
  final SubstanceCatalog catalog;

  /// The tolerance model's view of [catalog].
  final ToleranceCatalog tolerance;

  /// The current instant, in UTC.
  final DateTime now;

  /// The device's zone, which gives today's date.
  final String deviceZoneId;

  /// Whether [deviceZoneId] is UTC only because the zone could not be read.
  final bool deviceZoneIsFallback;

  /// How many rows of the journal were skipped or changed while reading.
  int get problemCount =>
      ingestions.problems.length +
      customSubstances.problems.length +
      customUnits.problems.length;

  /// Today, the civil date of [now] in the device's zone.
  DateTime today({ZoneLocator? locate}) =>
      civilDateIn(now, deviceZoneId, locate: locate).date;

  /// The custom substance [id], or null.
  CustomSubstance? customSubstance(String id) {
    for (final substance in customSubstances.items) {
      if (substance.id == id) return substance;
    }
    return null;
  }

  /// The custom unit [id], archived or not, or null.
  CustomUnit? customUnit(String id) {
    for (final unit in customUnits.items) {
      if (unit.id == id) return unit;
    }
    return null;
  }

  /// The real (not planned) ingestions of [consumer].
  Iterable<Ingestion> takenBy(String? consumer) =>
      ingestions.items.where((i) => !i.isPlanned && i.consumerName == consumer);

  /// The years the calendar-year period can show for [consumer]: from the
  /// first year with an ingestion to the current year, newest first.
  List<int> years(String? consumer, {ZoneLocator? locate}) {
    final current = today(locate: locate).year;
    var first = current;
    for (final ingestion in takenBy(consumer)) {
      final year = civilDateIn(
        ingestion.startAt,
        ingestion.zoneId,
        locate: locate,
      ).date.year;
      if (year < first) first = year;
    }
    return [for (var y = current; y >= first; y--) y];
  }
}

/// The overview of one period for one consumer.
@immutable
final class StatsOverview {
  /// Creates the overview.
  new({
    required this.period,
    required List<SubstanceStats> substances,
    required this.partialBar,
    required this.unresolvedZoneCount,
  }) : substances = List.unmodifiable(substances);

  /// The period and its bars.
  final StatsPeriod period;

  /// The substances with an ingestion in the period, by frequency.
  final List<SubstanceStats> substances;

  /// The bar still in progress (it holds today), or null when the period is
  /// a past calendar year.
  final int? partialBar;

  /// How many counted ingestions were placed by their UTC date because their
  /// zone is not known.
  final int unresolvedZoneCount;
}

/// The period [kind] around [today], or the calendar [year].
StatsPeriod periodOf(
  StatsPeriodKind kind, {
  required DateTime today,
  required int firstWeekday,
  required int year,
}) => switch (kind) {
  StatsPeriodKind.last30Days => StatsPeriod.last30Days(today: today),
  StatsPeriodKind.last26Weeks => StatsPeriod.last26Weeks(
    today: today,
    firstWeekday: firstWeekday,
  ),
  StatsPeriodKind.last12Months => StatsPeriod.last12Months(today: today),
  StatsPeriodKind.calendarYear => StatsPeriod.calendarYear(year),
};

/// The overview of [kind] (of [year] for a calendar year) for [consumer]
/// (null is the user). [firstWeekday] is the locale's week start.
StatsOverview statsOverview(
  StatsSources sources, {
  required StatsPeriodKind kind,
  required int firstWeekday,
  required int year,
  String? consumer,
  ZoneLocator? locate,
}) {
  final today = sources.today(locate: locate);
  final period = periodOf(
    kind,
    today: today,
    firstWeekday: firstWeekday,
    year: year,
  );
  final unresolved = <String>{};
  final stats = substanceStats(
    sources.ingestions.items,
    period: period,
    filter: StatsFilter(consumerName: consumer),
    localDateOf: (ingestion) {
      final placed = civilDateIn(
        ingestion.startAt,
        ingestion.zoneId,
        locate: locate,
      );
      if (!placed.resolved && period.bucketOf(placed.date) != null) {
        unresolved.add(ingestion.id);
      }
      return placed.date;
    },
  );
  return StatsOverview(
    period: period,
    substances: stats,
    partialBar: period.bucketOf(today),
    unresolvedZoneCount: unresolved.length,
  );
}

/// The history of [substanceRef] for [consumer], newest first, each entry
/// with the time since the previous dose.
List<DoseHistoryEntry> historyNewestFirst(
  StatsSources sources,
  String substanceRef, {
  String? consumer,
}) => doseHistory(
  sources.ingestions.items,
  substanceRef: substanceRef,
  consumerName: consumer,
).reversed.toList(growable: false);

/// The cross-tolerance groups [substanceRef] belongs to, by name.
List<({String id, String name})> crossToleranceClassesOf(
  StatsSources sources,
  String substanceRef,
) {
  final groups = [
    for (final group in sources.catalog.dataset.crossToleranceGroups)
      if (group.members.contains(substanceRef))
        (id: group.id, name: group.name),
  ]..sort((a, b) => a.name.compareTo(b.name));
  return groups;
}

/// The name of the cross-tolerance group [id], or null when the dataset
/// does not have it.
String? crossToleranceClassName(StatsSources sources, String id) {
  for (final group in sources.catalog.dataset.crossToleranceGroups) {
    if (group.id == id) return group.name;
  }
  return null;
}

/// How far back the tolerance chart starts.
const toleranceChartPast = Duration(days: 30);

/// The shortest stretch the chart shows after now.
const toleranceChartMinFuture = Duration(days: 7);

/// The longest stretch the chart shows after now; the windows list gives
/// every window in full.
const toleranceChartMaxFuture = Duration(days: 180);

/// The chart's time range around [now] for [timeline]: from 30 days ago to
/// the latest end of recovery, at least 7 days and at most 180 days ahead.
({DateTime from, DateTime to}) toleranceRange(
  ToleranceTimeline timeline,
  DateTime now,
) {
  var to = now.add(toleranceChartMinFuture);
  for (final c in timeline.contributions) {
    if (c.slowestZeroAt.isAfter(to)) to = c.slowestZeroAt;
  }
  final cap = now.add(toleranceChartMaxFuture);
  return (
    from: now.subtract(toleranceChartPast),
    to: to.isAfter(cap) ? cap : to,
  );
}

/// The points of the unrecovered share over [from] to [to]: every
/// breakpoint of the contributions (a step up just before each start) and
/// evenly spaced samples, so the maximum of the lines is drawn closely.
List<(DateTime, double)> tolerancePoints(
  ToleranceTimeline timeline, {
  required DateTime from,
  required DateTime to,
  required bool includeCross,
  int samples = 240,
}) {
  final instants = <DateTime>{from, to};
  final span = to.difference(from).inMilliseconds;
  for (var i = 1; i < samples; i++) {
    instants.add(from.add(Duration(milliseconds: span * i ~/ samples)));
  }
  for (final c in timeline.contributions) {
    if (!includeCross && c.isCross) continue;
    for (final instant in [
      c.start.subtract(const Duration(milliseconds: 1)),
      c.start,
      c.recoveryFrom,
      ?c.halfAt,
      c.zeroAt,
    ]) {
      if (!instant.isBefore(from) && !instant.isAfter(to)) {
        instants.add(instant);
      }
    }
  }
  final sorted = instants.toList()..sort();
  return [
    for (final instant in sorted)
      (instant, timeline.unrecoveredAt(instant, includeCross: includeCross)),
  ];
}
