// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/stats/application/stats_view.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/substances/domain/tolerance/tolerance_model.dart';

export 'package:zadrya/features/stats/application/stats_view.dart';

part 'stats_providers.g.dart';

/// How often the stats screens read the clock again while they stay open.
const statsClockTick = Duration(minutes: 1);

/// The journal and the dataset the stats screens read, through the
/// journal's data layer (docs/adr/0026-journal-data-layer.md). Any read
/// that fails, also after data was shown, makes the whole result an error,
/// so the screens never show stats or tolerance built from part of the
/// journal (docs/adr/0033-stats-and-tolerance-screens.md).
@riverpod
Future<StatsJournal> statsJournal(Ref ref) async {
  final ingestions = await ref.watch(allIngestionsProvider.future);
  final substances = await ref.watch(customSubstancesProvider.future);
  final units = await ref.watch(customUnitsProvider.future);
  final companions = await ref.watch(companionNamesProvider.future);
  final catalog = await ref.watch(substanceCatalogProvider.future);
  return StatsJournal(
    ingestions: ingestions,
    customSubstances: substances,
    customUnits: units,
    companions: companions,
    catalog: catalog,
  );
}

/// The current instant, read now and again every [statsClockTick] while a
/// stats screen is open; the screens also invalidate it when the app
/// resumes.
@riverpod
Stream<DateTime> statsClock(Ref ref) async* {
  final clock = ref.watch(clockProvider);
  yield clock.now();
  yield* Stream.periodic(statsClockTick, (_) => clock.now());
}

/// The journal at the current instant in the device's zone.
@riverpod
Future<StatsSources> statsSources(Ref ref) async {
  final journal = await ref.watch(statsJournalProvider.future);
  final now = await ref.watch(statsClockProvider.future);
  final zone = await ref.watch(currentDeviceZoneProvider.future);
  return StatsSources(
    journal: journal,
    now: now,
    deviceZoneId: zone.id,
    deviceZoneIsFallback: zone.isFallback,
  );
}

/// The overview for one choice of period, year, consumer and week start,
/// computed once per sources; null until the sources are read.
@riverpod
StatsOverview? statsOverviewView(
  Ref ref, {
  required StatsPeriodKind kind,
  required int firstWeekday,
  int? year,
  String? consumer,
}) {
  final sources = ref.watch(statsSourcesProvider).value;
  if (sources == null) return null;
  return statsOverview(
    sources,
    kind: kind,
    firstWeekday: firstWeekday,
    year: year,
    consumer: consumer,
  );
}

/// The tolerance view of a substance ([isClass] false, [target] its
/// reference) or of a cross-tolerance class ([target] its id) for
/// [consumer], computed once per sources; null until they are read.
@riverpod
ToleranceView? statsToleranceView(
  Ref ref, {
  required String target,
  required bool isClass,
  String? consumer,
}) {
  final sources = ref.watch(statsSourcesProvider).value;
  if (sources == null) return null;
  final estimate = isClass
      ? estimateGroupTolerance(
          sources.tolerance,
          target,
          sources.items,
          consumer: consumer,
        )
      : estimateSubstanceTolerance(
          sources.tolerance,
          target,
          sources.items,
          consumer: consumer,
        );
  return toleranceView(
    estimate,
    now: sources.now,
    isClass: isClass,
    substance: isClass ? null : target,
  );
}
