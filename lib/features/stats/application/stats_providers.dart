// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/stats/application/stats_view.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

export 'package:zadrya/features/stats/application/stats_view.dart';

part 'stats_providers.g.dart';

/// Everything the stats screens read, through the journal's data layer
/// (docs/adr/0026-journal-data-layer.md). Any read that fails makes the
/// whole result an error, so the screens never show stats or tolerance
/// built from part of the journal (docs/adr/0033-stats-and-tolerance-screens.md).
@riverpod
Future<StatsSources> statsSources(Ref ref) async {
  final ingestions = await ref.watch(allIngestionsProvider.future);
  final substances = await ref.watch(customSubstancesProvider.future);
  final units = await ref.watch(customUnitsProvider.future);
  final companions = await ref.watch(companionNamesProvider.future);
  final catalog = await ref.watch(substanceCatalogProvider.future);
  final zone = await ref.watch(currentDeviceZoneProvider.future);
  return StatsSources(
    ingestions: ingestions,
    customSubstances: substances,
    customUnits: units,
    companions: companions,
    catalog: catalog,
    now: ref.watch(clockProvider).now(),
    deviceZoneId: zone.id,
    deviceZoneIsFallback: zone.isFallback,
  );
}
