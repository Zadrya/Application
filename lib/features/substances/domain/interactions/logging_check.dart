// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';

/// The default reach of the interaction window around the logging time
/// (docs/SPEC.md, Confirmed defaults: active effects or the last 24 h).
const defaultInteractionWindow = Duration(hours: 24);

/// A substance in the interaction window and what the dataset says about it
/// with the substance being logged.
@immutable
final class WindowEntry {
  /// Creates the entry.
  const new({
    required this.interaction,
    required this.ingestions,
    required this.stillActive,
  });

  /// The pair: the logged substance first, this one second.
  final PairInteraction interaction;

  /// Its ingestions in the window, latest first.
  final List<Ingestion> ingestions;

  /// Whether at least one of [ingestions] has effects or after effects that
  /// are still running at the logging time, by its curve.
  final bool stillActive;
}

/// The interaction check of UC-02 (docs/adr/0019-interaction-engine.md).
@immutable
final class LoggingCheck {
  /// Creates the result.
  const new(this.entries);

  /// Checks [substanceRef], being logged at [at], against [ingestions].
  ///
  /// Only real ingestions of other substances by the same consumer
  /// ([consumerName], null for the user; every consumer when [allConsumers])
  /// count. One is in the window when it was taken (from its start to its
  /// end, for a time range) within [window] before or after [at], bounds
  /// included, or when [at] falls after its start and before the end of its
  /// interaction window by the curve model (`afterglowEndAt`). Without
  /// duration data for its route, only the first rule applies.
  factory run({
    required InteractionIndex index,
    required String substanceRef,
    required DateTime at,
    required Iterable<Ingestion> ingestions,
    String? consumerName,
    bool allConsumers = false,
    Duration window = defaultInteractionWindow,
  }) {
    final inWindow = <String, List<Ingestion>>{};
    final active = <String>{};
    final logged = index.substance(substanceRef);
    for (final ingestion in ingestions) {
      final other = index.substance(ingestion.substanceRef);
      if (ingestion.isPlanned ||
          ingestion.substanceRef == substanceRef ||
          (other != null && identical(other, logged)) ||
          (!allConsumers && ingestion.consumerName != consumerName)) {
        continue;
      }
      final start = ingestion.startAt;
      final last = ingestion.endAt ?? start;
      final recent =
          !start.isAfter(at.add(window)) && !last.isBefore(at.subtract(window));
      final activeEnd = _activeEnd(index, ingestion);
      final isActive =
          !start.isAfter(at) && activeEnd != null && at.isBefore(activeEnd);
      if (recent || isActive) {
        inWindow.putIfAbsent(ingestion.substanceRef, () => []).add(ingestion);
        if (isActive) active.add(ingestion.substanceRef);
      }
    }
    final entries = [
      for (final MapEntry(key: ref, value: taken) in inWindow.entries)
        WindowEntry(
          interaction: index.pair(substanceRef, ref),
          ingestions: List.unmodifiable(taken..sort(_latestFirst)),
          stillActive: active.contains(ref),
        ),
    ]..sort(_entryOrder);
    return LoggingCheck(List.unmodifiable(entries));
  }

  /// Every other substance in the window, highest level first, then the one
  /// taken most recently, then by ref. Entries with no known interaction or
  /// no data are kept: the warning screen shows them as such, never as safe.
  final List<WindowEntry> entries;

  /// Whether the warning screen requires explicit confirmation (dangerous).
  bool get requiresConfirmation =>
      entries.any((e) => e.interaction.level.requiresConfirmation);

  static DateTime? _activeEnd(InteractionIndex index, Ingestion ingestion) {
    final route = ingestion.route;
    if (route is! DatasetRoute) return null;
    final roas = index.substance(ingestion.substanceRef)?.roas ?? const [];
    final roa = roas.where((r) => r.route == route.route).firstOrNull;
    final timeline = SubstanceTimeline.build(ingestions: [ingestion], roa: roa);
    return timeline is IntensityCurve ? timeline.afterglowEndAt : null;
  }

  static int _latestFirst(Ingestion a, Ingestion b) {
    final byTime = (b.endAt ?? b.startAt).compareTo(a.endAt ?? a.startAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  static DateTime _lastTaken(WindowEntry e) =>
      e.ingestions.first.endAt ?? e.ingestions.first.startAt;

  static int _entryOrder(WindowEntry a, WindowEntry b) {
    final byLevel = b.interaction.level.index - a.interaction.level.index;
    if (byLevel != 0) return byLevel;
    final byTime = _lastTaken(b).compareTo(_lastTaken(a));
    if (byTime != 0) return byTime;
    return a.interaction.second.compareTo(b.interaction.second);
  }
}
