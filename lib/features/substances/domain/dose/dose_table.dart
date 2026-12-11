// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/domain/dose/dose_classification.dart';

/// One row of a route's dose table: the doses from [from] (inclusive) to
/// [to] (exclusive), which [classifyDose] puts in the classes from [lowest]
/// to [highest].
///
/// [from] is null for a first row below the lowest known boundary when the
/// threshold boundary is unknown: it also holds doses below the threshold,
/// which the table does not list. [to] is null for the last row, open at
/// the top.
@immutable
final class DoseRow {
  /// Creates the row; throws an [ArgumentError] when [lowest] is above
  /// [highest] or is [DoseClass.belowThreshold].
  new({
    required this.lowest,
    required this.highest,
    required this.from,
    required this.to,
  }) {
    if (lowest == DoseClass.belowThreshold) {
      throw ArgumentError.value(lowest, 'lowest', 'not a listed class');
    }
    if (lowest.index > highest.index) {
      throw ArgumentError.value(lowest, 'lowest', 'above highest');
    }
  }

  /// The lowest class of the row.
  final DoseClass lowest;

  /// The highest class of the row.
  final DoseClass highest;

  /// The lowest dose of the row, in the route's units.
  final num? from;

  /// The dose where the next row starts, in the route's units.
  final num? to;

  @override
  bool operator ==(Object other) =>
      other is DoseRow &&
      other.lowest == lowest &&
      other.highest == highest &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(lowest, highest, from, to);

  @override
  String toString() => 'DoseRow(${lowest.name}..${highest.name}, $from, $to)';
}

/// The dose table of a route: its [rows], or why there are none.
@immutable
final class DoseTable {
  const new _(this.rows, this.unavailable);

  /// The rows, from the lowest dose up; empty when [unavailable] is set.
  final List<DoseRow> rows;

  /// Why the route has no table: [UnclassifiedReason.noDoseRanges] or
  /// [UnclassifiedReason.invalidDoseRanges]; null when it has rows.
  final UnclassifiedReason? unavailable;
}

/// The dose table of a route with the boundaries [ranges] (null when the
/// dataset has none), consistent with [classifyDose]
/// (docs/adr/0016-dose-classification-and-units.md).
///
/// Each row runs from one known boundary to the next higher one and spans
/// the classes a dose inside it classifies as: a missing boundary merges
/// the classes it cannot separate ("threshold to light"), a class left
/// empty by equal boundaries is not listed, and the open top row reaches
/// heavy even when the heavy boundary is unknown ("strong to heavy"). When
/// the threshold boundary is unknown, a first row with no lower end spans
/// the classes below the lowest known boundary.
DoseTable doseTable(Dose? ranges) {
  DoseClassification classify(num amount) => classifyDose(
    ranges: ranges,
    amount: amount.toDouble(),
    units: ranges?.units ?? '',
  );

  if (classify(0) case UnclassifiedDose(:final reason)) {
    return DoseTable._(const [], reason);
  }
  // Valid boundaries never decrease, so the distinct ones come in order.
  final starts = {
    ranges!.thresholdMin,
    ranges.lightMin,
    ranges.commonMin,
    ranges.strongMin,
    ranges.heavyMin,
  }.nonNulls.toList();
  final rows = <DoseRow>[];
  final belowAll = classify(0) as ClassifiedDose;
  if (starts.first > 0 && belowAll.highest != DoseClass.belowThreshold) {
    rows.add(
      DoseRow(
        lowest: DoseClass.threshold,
        highest: belowAll.highest,
        from: null,
        to: starts.first,
      ),
    );
  }
  for (final (i, start) in starts.indexed) {
    final classes = classify(start) as ClassifiedDose;
    rows.add(
      DoseRow(
        lowest: classes.lowest,
        highest: classes.highest,
        from: start,
        to: i + 1 < starts.length ? starts[i + 1] : null,
      ),
    );
  }
  return DoseTable._(List.unmodifiable(rows), null);
}
