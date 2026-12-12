// SPDX-License-Identifier: GPL-3.0-or-later

/// What the stats screens show, built from the journal and the dataset with
/// the stats and tolerance domains (docs/SPEC.md, "Stats" and "Tolerance";
/// UC-08; docs/adr/0033-stats-and-tolerance-screens.md).
library;

import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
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

/// The `timezone` database's location of [zoneId], or null when the
/// database does not know it. Throws a [StateError] when the database was
/// not initialized (`main` does it before the app starts).
tz.Location? locateZone(String zoneId) {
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
  final zone = (locate ?? locateZone)(zoneId);
  final local = zone == null
      ? instant.toUtc()
      : tz.TZDateTime.from(instant, zone);
  return (
    date: DateTime.utc(local.year, local.month, local.day),
    resolved: zone != null,
  );
}

/// The companions' names by the one consumer name rule
/// (docs/adr/0038-consumer-names.md): blank names left out, white space
/// trimmed and collapsed, and names that differ only in case shown once,
/// with the spelling `normalizeConsumerName` picks for them; sorted. [also]
/// are more stored names (the consumers of ingestions) to fold with.
List<String> foldCompanionNames(
  Iterable<String> stored, {
  Iterable<String> also = const [],
}) {
  // Each spelling counts once, as in the companion list logging folds
  // against, so the stats show the spelling logging stores.
  final known = {
    ...cleanConsumerNames([...stored, ...also]),
  };
  return ({for (final name in stored) ?normalizeConsumerName(name, known)}
      .toList()
    ..sort());
}

/// [names] with white space trimmed and collapsed, blank ones left out.
List<String> cleanConsumerNames(Iterable<String> names) => [
  for (final name in names) ?cleanConsumerName(name),
];

/// The journal and the dataset the stats screens read, loaded together so
/// that the screens show either all of it or a read error, never a part.
@immutable
final class StatsJournal {
  /// Creates the journal view. Each ingestion's companion name is folded
  /// as logging folds it (`normalizeConsumerName`), so the consumer filter
  /// and the companions list agree with what logging stores.
  new({
    required this.ingestions,
    required this.customSubstances,
    required this.customUnits,
    required List<String> companions,
    required this.catalog,
  }) : companions = List.unmodifiable(
         foldCompanionNames(
           companions,
           also: [for (final i in ingestions.items) ?i.consumerName],
         ),
       ),
       tolerance = ToleranceCatalog.of(catalog.dataset),
       items = List.unmodifiable(_folded(ingestions.items, companions));

  /// Every ingestion as read, with the rows that could not be read.
  final JournalRead<Ingestion> ingestions;

  /// The ingestions the screens count: [ingestions] with folded companion
  /// names.
  final List<Ingestion> items;

  /// The custom substances, with their read problems.
  final JournalRead<CustomSubstance> customSubstances;

  /// The custom units, archived ones included, with their read problems.
  final JournalRead<CustomUnit> customUnits;

  /// The companions, folded, for the consumer filter.
  final List<String> companions;

  /// The active dataset.
  final SubstanceCatalog catalog;

  /// The tolerance model's view of [catalog].
  final ToleranceCatalog tolerance;

  /// How many rows of the journal were skipped or changed while reading.
  int get problemCount =>
      ingestions.problems.length +
      customSubstances.problems.length +
      customUnits.problems.length;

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

  static Iterable<Ingestion> _folded(
    List<Ingestion> ingestions,
    List<String> companions,
  ) sync* {
    final known = {
      ...cleanConsumerNames({
        ...companions,
        for (final i in ingestions) ?i.consumerName,
      }),
    };
    final folded = {
      for (final name in {for (final i in ingestions) ?i.consumerName})
        name: normalizeConsumerName(name, known),
    };
    for (final i in ingestions) {
      final name = i.consumerName;
      final consumer = name == null ? null : folded[name];
      yield consumer == name ? i : _withConsumer(i, consumer);
    }
  }

  static Ingestion _withConsumer(Ingestion i, String? consumer) => Ingestion(
    id: i.id,
    experienceId: i.experienceId,
    substanceRef: i.substanceRef,
    route: i.route,
    units: i.units,
    startAt: i.startAt,
    zoneId: i.zoneId,
    dose: i.dose,
    isEstimate: i.isEstimate,
    estimateDeviation: i.estimateDeviation,
    endAt: i.endAt,
    stomach: i.stomach,
    consumerName: consumer,
    notes: i.notes,
    isPlanned: i.isPlanned,
    customUnitId: i.customUnitId,
  );
}

/// The journal at one instant in the device's zone: what every stats
/// screen builds from. The instant is read apart from the journal, so it
/// moves while the tab stays open.
@immutable
final class StatsSources {
  /// Creates the sources.
  const new({
    required this.journal,
    required this.now,
    required this.deviceZoneId,
    required this.deviceZoneIsFallback,
  });

  /// The journal and the dataset.
  final StatsJournal journal;

  /// The current instant, in UTC.
  final DateTime now;

  /// The device's zone, which gives today's date.
  final String deviceZoneId;

  /// Whether [deviceZoneId] is UTC only because the zone could not be read.
  final bool deviceZoneIsFallback;

  /// See [StatsJournal.items].
  List<Ingestion> get items => journal.items;

  /// See [StatsJournal.companions].
  List<String> get companions => journal.companions;

  /// See [StatsJournal.catalog].
  SubstanceCatalog get catalog => journal.catalog;

  /// See [StatsJournal.tolerance].
  ToleranceCatalog get tolerance => journal.tolerance;

  /// See [StatsJournal.problemCount].
  int get problemCount => journal.problemCount;

  /// See [StatsJournal.customSubstance].
  CustomSubstance? customSubstance(String id) => journal.customSubstance(id);

  /// See [StatsJournal.customUnit].
  CustomUnit? customUnit(String id) => journal.customUnit(id);

  /// Whether today and the times are taken in the device's real zone: false
  /// when it could not be read, or the time zone database does not know it;
  /// UTC is used then, and the screens say so.
  bool deviceZoneResolved({ZoneLocator? locate}) =>
      !deviceZoneIsFallback && (locate ?? locateZone)(deviceZoneId) != null;

  /// Today, the civil date of [now] in the device's zone (UTC when it is not
  /// resolved, see [deviceZoneResolved]).
  DateTime today({ZoneLocator? locate}) =>
      civilDateIn(now, deviceZoneId, locate: locate).date;

  /// The real (not planned) ingestions of [consumer].
  Iterable<Ingestion> takenBy(String? consumer) => items.where(
    (i) => !i.isPlanned && sameConsumer(i.consumerName, consumer),
  );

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
    required this.barCount,
    required this.unresolvedZoneCount,
    required this.year,
    required List<int> years,
  }) : substances = List.unmodifiable(substances),
       years = List.unmodifiable(years);

  /// The period and its bars.
  final StatsPeriod period;

  /// The substances with an ingestion in the period, by frequency.
  final List<SubstanceStats> substances;

  /// The bar still in progress (it holds today), or null when the period is
  /// a past calendar year.
  final int? partialBar;

  /// How many bars the charts show: every bar, except in the current
  /// calendar year, which ends at the current month (the months after it
  /// have not happened).
  final int barCount;

  /// How many counted ingestions were placed by their UTC date because their
  /// zone is not known.
  final int unresolvedZoneCount;

  /// The calendar year shown (the current one for the other periods).
  final int year;

  /// The years the calendar-year period can show, newest first.
  final List<int> years;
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

/// The overview of [kind] (of [year] for a calendar year, the newest year
/// with data when [year] is null or not one of them) for [consumer] (null
/// is the user). [firstWeekday] is the locale's week start.
StatsOverview statsOverview(
  StatsSources sources, {
  required StatsPeriodKind kind,
  required int firstWeekday,
  int? year,
  String? consumer,
  ZoneLocator? locate,
}) {
  final today = sources.today(locate: locate);
  final years = sources.years(consumer, locate: locate);
  final shownYear = years.contains(year) ? year! : years.first;
  final period = periodOf(
    kind,
    today: today,
    firstWeekday: firstWeekday,
    year: shownYear,
  );
  final unresolved = <String>{};
  final stats = substanceStats(
    sources.items,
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
  final partial = period.bucketOf(today);
  return StatsOverview(
    period: period,
    substances: stats,
    partialBar: partial,
    barCount: kind == StatsPeriodKind.calendarYear && partial != null
        ? partial + 1
        : period.bucketStarts.length,
    unresolvedZoneCount: unresolved.length,
    year: shownYear,
    years: years,
  );
}

/// The history of [substanceRef] for [consumer], newest first, each entry
/// with the time since the previous dose.
List<DoseHistoryEntry> historyNewestFirst(
  StatsSources sources,
  String substanceRef, {
  String? consumer,
}) => doseHistory(
  sources.items,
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
/// evenly spaced samples. Each point is the model's own value at that
/// instant; between points the chart draws a straight line.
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

/// Everything a tolerance chart and its text show, computed once per
/// estimate and instant.
@immutable
final class ToleranceView {
  const new _({
    required this.estimate,
    required this.isClass,
    this.hasCross = false,
    this.ownNow = 0,
    this.crossNow = 0,
    this.range,
    this.ownPoints = const [],
    this.crossPoints = const [],
    this.ownWindows = const [],
    this.crossWindows = const [],
    this.uncertain = const [],
    this.buildUps = const [],
    this.uncountedCount = 0,
  });

  /// The estimate as the model gives it, all contributions included.
  final ToleranceEstimate estimate;

  /// Whether it is a cross-tolerance class's estimate.
  final bool isClass;

  /// Whether a substance's estimate has cross contributions in the range.
  final bool hasCross;

  /// The unrecovered share now from the substance's own doses (a class's:
  /// every member's doses).
  final double ownNow;

  /// The unrecovered share now with the cross contributions too.
  final double crossNow;

  /// The chart's range; null when there is no timeline.
  final ({DateTime from, DateTime to})? range;

  /// The points of the own (or class) line.
  final List<(DateTime, double)> ownPoints;

  /// The points of the line with cross-tolerance, empty without it.
  final List<(DateTime, double)> crossPoints;

  /// The windows of the own (or class) doses that end after the range
  /// starts.
  final List<ToleranceWindow> ownWindows;

  /// The windows with cross-tolerance that end after the range starts,
  /// empty without it.
  final List<ToleranceWindow> crossWindows;

  /// The spans where the recovery time is uncertain, from the own windows
  /// and those with cross-tolerance, merged, so own-dose uncertainty is
  /// never hidden under a cross window.
  final List<({DateTime start, DateTime end})> uncertain;

  /// The dataset's build-up wording of each counted substance, by name:
  /// the asked substance first, then the others by name.
  final List<({String substance, String text})> buildUps;

  /// How many doses of class members were not counted (no times).
  final int uncountedCount;
}

/// The tolerance view of [estimate] at [now]. Contributions fully recovered
/// before the chart's range starts are left out of the chart and windows,
/// so the work grows with the recent doses only.
ToleranceView toleranceView(
  ToleranceEstimate estimate, {
  required DateTime now,
  required bool isClass,
  String? substance,
}) {
  if (estimate is! ToleranceTimeline) {
    return ToleranceView._(estimate: estimate, isClass: isClass);
  }
  final range = toleranceRange(estimate, now);
  final relevant = ToleranceTimeline(
    contributions: [
      for (final c in estimate.contributions)
        if (!c.slowestZeroAt.isBefore(range.from)) c,
    ],
    uncounted: estimate.uncounted,
    buildUp: estimate.buildUp,
  );
  final hasCross = !isClass && relevant.contributions.any((c) => c.isCross);
  List<ToleranceWindow> recent(List<ToleranceWindow> windows) => [
    for (final w in windows)
      if (w.end.isAfter(range.from)) w,
  ];
  final ownWindows = recent(relevant.windows(includeCross: false));
  final crossWindows = hasCross
      ? recent(relevant.windows())
      : <ToleranceWindow>[];
  final uncertain = _merge([
    for (final w in [...ownWindows, ...crossWindows])
      if (w.kind == ToleranceWindowKind.recoveryTimeUncertain)
        (start: w.start, end: w.end),
  ]);
  final texts = <String, String>{
    for (final c in estimate.contributions)
      c.ingestion.substanceRef: ?c.buildUp,
  };
  final ownText = estimate.buildUp;
  final others = texts.keys.where((s) => s != substance).toList()..sort();
  return ToleranceView._(
    estimate: estimate,
    isClass: isClass,
    hasCross: hasCross,
    ownNow: relevant.unrecoveredAt(now, includeCross: false),
    crossNow: hasCross ? relevant.unrecoveredAt(now) : 0,
    range: range,
    ownPoints: tolerancePoints(
      relevant,
      from: range.from,
      to: range.to,
      includeCross: false,
    ),
    crossPoints: hasCross
        ? tolerancePoints(
            relevant,
            from: range.from,
            to: range.to,
            includeCross: true,
          )
        : const [],
    ownWindows: ownWindows,
    crossWindows: crossWindows,
    uncertain: uncertain,
    buildUps: [
      if (substance != null && ownText != null)
        (substance: substance, text: ownText),
      // A substance's own wording is enough when no cross line is drawn.
      if (isClass || hasCross)
        for (final name in others) (substance: name, text: texts[name]!),
    ],
    uncountedCount: estimate.uncounted.length,
  );
}

List<({DateTime start, DateTime end})> _merge(
  List<({DateTime start, DateTime end})> spans,
) {
  spans.sort((a, b) => a.start.compareTo(b.start));
  final merged = <({DateTime start, DateTime end})>[];
  for (final span in spans) {
    final last = merged.lastOrNull;
    if (last != null && !span.start.isAfter(last.end)) {
      merged.last = (
        start: last.start,
        end: span.end.isAfter(last.end) ? span.end : last.end,
      );
    } else {
      merged.add(span);
    }
  }
  return merged;
}
