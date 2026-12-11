// SPDX-License-Identifier: GPL-3.0-or-later

/// The history of one substance with the time between doses (docs/SPEC.md,
/// "Stats"; docs/adr/0022-stats.md). A record, not a redose timer.
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';

/// One ingestion of a history.
@immutable
final class DoseHistoryEntry {
  /// Creates the entry.
  const new(this.ingestion, this.sincePrevious);

  /// The ingestion.
  final Ingestion ingestion;

  /// The time from the previous ingestion's start to this one's, or null
  /// for the first.
  final Duration? sincePrevious;
}

/// Every real ingestion of [substanceRef] by [consumerName] (null for the
/// user), oldest first by start, then by identifier.
List<DoseHistoryEntry> doseHistory(
  Iterable<Ingestion> ingestions, {
  required String substanceRef,
  String? consumerName,
}) {
  final filter = StatsFilter(
    consumerName: consumerName,
    substanceRef: substanceRef,
  );
  final kept = ingestions.where(filter.keeps).toList()
    ..sort((a, b) {
      final byStart = a.startAt.compareTo(b.startAt);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });
  return List.unmodifiable([
    for (final (index, ingestion) in kept.indexed)
      DoseHistoryEntry(
        ingestion,
        index == 0
            ? null
            : ingestion.startAt.difference(kept[index - 1].startAt),
      ),
  ]);
}
