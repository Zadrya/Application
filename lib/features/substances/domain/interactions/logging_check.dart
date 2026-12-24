// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/substances/domain/interactions/active_window.dart';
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
    required this.onlyFollows,
  });

  /// The pair: the logged substance first, this one second.
  final PairInteraction interaction;

  /// Its ingestions in the window, latest first.
  final List<Ingestion> ingestions;

  /// Whether at least one of [ingestions] has effects or after effects that
  /// are still running at the logging time, or may be when nobody knows when
  /// they end ([activeEndOf]).
  final bool stillActive;

  /// Whether every one of [ingestions] starts after the window following the
  /// logging time, and is here only because the logged substance's effects
  /// can still reach it (a backdated entry). None was "taken within 24 h".
  final bool onlyFollows;
}

/// The interaction check of UC-02 (docs/adr/0019-interaction-engine.md).
@immutable
final class LoggingCheck {
  /// Creates the result.
  const new(this.entries);

  /// Checks [substanceRef], being logged at [at], against [ingestions].
  ///
  /// Only real ingestions of other substances by the same consumer
  /// ([consumerName], null for the user, compared by [sameConsumer]; every
  /// consumer when [allConsumers])
  /// count. One is in the window when:
  /// - it was taken (from its start to its end, for a time range) within
  ///   [window] before or after [at], bounds included;
  /// - [at] falls after its start and before the end of its effects and
  ///   after effects ([activeEndOf]); or
  /// - it starts after [at] and before the longest the logged substance's
  ///   effects and after effects can last, by any of its routes (a backdated
  ///   entry).
  ///
  /// Without duration data, only the first rule applies.
  factory run({
    required InteractionIndex index,
    required String substanceRef,
    required DateTime at,
    required Iterable<Ingestion> ingestions,
    String? consumerName,
    bool allConsumers = false,
    Duration window = defaultInteractionWindow,
  }) {
    final logged = index.substance(substanceRef);
    double? loggedMinutes;
    for (final roa in logged?.roas ?? const <Never>[]) {
      final minutes = longestActiveMinutes(roa.duration);
      if (minutes != null && minutes > (loggedMinutes ?? -1)) {
        loggedMinutes = minutes;
      }
    }
    final loggedEnd = loggedMinutes == null
        ? null
        : at.add(Duration(milliseconds: (loggedMinutes * 60000).ceil()));
    final inWindow = <String, List<Ingestion>>{};
    final active = <String>{};
    final near = <String>{};
    for (final ingestion in ingestions) {
      final other = index.substance(ingestion.substanceRef);
      if (ingestion.isPlanned ||
          ingestion.substanceRef == substanceRef ||
          (other != null && identical(other, logged)) ||
          (!allConsumers &&
              !sameConsumer(ingestion.consumerName, consumerName))) {
        continue;
      }
      final start = ingestion.startAt;
      final last = ingestion.endAt ?? start;
      final recent =
          !start.isAfter(at.add(window)) && !last.isBefore(at.subtract(window));
      final activeEnd = activeEndOf(ingestion, other?.roas ?? const []);
      final isActive =
          !start.isAfter(at) && activeEnd != null && at.isBefore(activeEnd);
      final follows =
          start.isAfter(at) && loggedEnd != null && start.isBefore(loggedEnd);
      if (recent || isActive || follows) {
        inWindow.putIfAbsent(ingestion.substanceRef, () => []).add(ingestion);
        if (isActive) active.add(ingestion.substanceRef);
        if (recent) near.add(ingestion.substanceRef);
      }
    }
    final entries = [
      for (final MapEntry(key: ref, value: taken) in inWindow.entries)
        WindowEntry(
          interaction: index.pair(substanceRef, ref),
          ingestions: List.unmodifiable(taken..sort(_latestFirst)),
          stillActive: active.contains(ref),
          onlyFollows: !active.contains(ref) && !near.contains(ref),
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
