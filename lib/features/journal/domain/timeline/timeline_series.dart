// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';

/// The curves of one substance by one route on the timeline: the real
/// ingestions, drawn solid, and with the planned ones, drawn dashed
/// (docs/adr/0031-timeline-painter.md, Series; docs/adr/0017-curve-model.md,
/// Planned ingestions).
@immutable
final class TimelineSeries {
  /// Creates the series; at least one of [actual] and [withPlanned] is
  /// given.
  new({
    required this.substanceRef,
    required this.route,
    required this.actual,
    required this.withPlanned,
  }) {
    if (actual == null && withPlanned == null) {
      throw ArgumentError.value(actual, 'actual', 'no timeline');
    }
  }

  /// The substance, as in [Ingestion.substanceRef].
  final String substanceRef;

  /// The route.
  final IngestionRoute route;

  /// The timeline of the real ingestions; null when every one is planned.
  final SubstanceTimeline? actual;

  /// The timeline of every ingestion, planned ones included; null when none
  /// is planned.
  final SubstanceTimeline? withPlanned;

  /// Every ingestion of the series, by start.
  List<Ingestion> get ingestions => (withPlanned ?? actual)!.ingestions;

  /// The earliest start of the series.
  DateTime get firstStart => ingestions.first.startAt;

  /// The first planned start, or null when none is planned.
  DateTime? get firstPlannedStart {
    for (final ingestion in ingestions) {
      if (ingestion.isPlanned) return ingestion.startAt;
    }
    return null;
  }

  /// Why there is no curve, or null when there is one.
  MissingDurationReason? get missingReason => switch (withPlanned ?? actual) {
    MissingDurationData(:final reason) => reason,
    _ => null,
  };

  /// The curves the series draws: the actual one first.
  Iterable<IntensityCurve> get curves =>
      [actual, withPlanned].whereType<IntensityCurve>();
}

/// The series of [ingestions], one per substance and route, in the order of
/// their earliest start, then by substance and route; the ingestions of each
/// by start, then by id. [roaOf] gives the dataset entry of a substance and
/// route, or null when the dataset has none.
///
/// Build once when the ingestions or the dataset change, never per frame.
List<TimelineSeries> buildTimelineSeries(
  Iterable<Ingestion> ingestions,
  Roa? Function(String substanceRef, IngestionRoute route) roaOf,
) {
  final groups = <(String, IngestionRoute), List<Ingestion>>{};
  for (final ingestion in ingestions) {
    groups
        .putIfAbsent((ingestion.substanceRef, ingestion.route), () => [])
        .add(ingestion);
  }
  final series = <TimelineSeries>[];
  for (final MapEntry(key: (substance, route), value: group)
      in groups.entries) {
    group.sort((a, b) {
      final byStart = a.startAt.compareTo(b.startAt);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });
    final roa = roaOf(substance, route);
    final real = [
      for (final i in group)
        if (!i.isPlanned) i,
    ];
    final hasPlanned = real.length != group.length;
    series.add(
      TimelineSeries(
        substanceRef: substance,
        route: route,
        actual: real.isEmpty
            ? null
            : SubstanceTimeline.build(ingestions: real, roa: roa),
        withPlanned: hasPlanned
            ? SubstanceTimeline.build(ingestions: group, roa: roa)
            : null,
      ),
    );
  }
  series.sort((a, b) {
    final byStart = a.firstStart.compareTo(b.firstStart);
    if (byStart != 0) return byStart;
    final bySubstance = a.substanceRef.compareTo(b.substanceRef);
    return bySubstance != 0
        ? bySubstance
        : a.route.name.compareTo(b.route.name);
  });
  return series;
}
