// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

/// The estimated tolerance of a substance or a cross-tolerance group
/// (docs/adr/0020-tolerance-model.md). It is an estimate from the dataset's
/// recovery times, never a measurement.
sealed class ToleranceEstimate {
  const new();
}

/// Why there is no estimate.
enum NoToleranceDataReason {
  /// A custom substance, a substance a dataset update removed, or an
  /// unknown group.
  notInDataset,

  /// The dataset gives no usable time back to zero tolerance.
  noTimes,
}

/// No estimate can be made; the screen says "no data".
@immutable
final class NoToleranceData extends ToleranceEstimate {
  /// Creates the result for [reason].
  const new(this.reason);

  /// Why there is no estimate.
  final NoToleranceDataReason reason;

  @override
  bool operator ==(Object other) =>
      other is NoToleranceData && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}

/// The kind of a recovery window, from the least to the most recovered.
///
/// The kinds describe recovery from whatever tolerance an ingestion built,
/// never how much was built: one dose of a substance whose tolerance needs
/// repeated use may build little or none (docs/adr/0020-tolerance-model.md).
enum ToleranceWindowKind {
  /// Not yet halfway recovered.
  recovering,

  /// Not yet fully recovered, and the dataset does not say when halfway is
  /// reached.
  recoveringHalfUnknown,

  /// Halfway recovered, not yet fully.
  partlyRecovered,

  /// Between the dataset's shortest and longest zero times, where it is
  /// uncertain when recovery ends. The unrecovered share is 0 here: assume
  /// no tolerance. It is a hint to space ingestions, never about a dose.
  recoveryTimeUncertain,
}

/// A span of time with one window kind, from [start] (included) to [end]
/// (excluded).
@immutable
final class ToleranceWindow {
  /// Creates a window.
  const new(this.kind, this.start, this.end);

  /// The kind of recovery in the window.
  final ToleranceWindowKind kind;

  /// When the window starts, in UTC.
  final DateTime start;

  /// When the window ends, in UTC.
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is ToleranceWindow &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);

  @override
  String toString() => 'ToleranceWindow($kind, $start, $end)';
}

/// What one counted ingestion adds to an estimate.
@immutable
final class ToleranceContribution {
  /// Creates a contribution; [halfAt], when given, is after [recoveryFrom]
  /// and before [zeroAt], and [slowestZeroAt] is not before [zeroAt].
  const new({
    required this.ingestion,
    required this.isCross,
    required this.start,
    required this.recoveryFrom,
    required this.halfAt,
    required this.zeroAt,
    required this.slowestZeroAt,
    this.buildUp,
  });

  /// The ingestion.
  final Ingestion ingestion;

  /// Whether it comes from another member of the substance's cross-tolerance
  /// groups.
  final bool isCross;

  /// When the window starts: the start of the ingestion.
  final DateTime start;

  /// When recovery starts: the end of the ingestion.
  final DateTime recoveryFrom;

  /// When it is estimated halfway recovered, by the dataset's shortest half
  /// time; null when the dataset does not say.
  final DateTime? halfAt;

  /// When it is estimated fully recovered, by the dataset's shortest zero
  /// time: tolerance is assumed lost sooner, never kept longer.
  final DateTime zeroAt;

  /// When it is fully recovered by the dataset's longest zero time; between
  /// [zeroAt] and this instant the dataset is uncertain about recovery.
  final DateTime slowestZeroAt;

  /// The dataset's wording of when tolerance to the ingested substance
  /// develops (its `full` text), shown as is; null when it has none.
  final String? buildUp;

  /// The share of whatever tolerance this ingestion built that is not yet
  /// recovered at [instant], from 1 to 0: straight lines through 1 at
  /// [recoveryFrom], 0.5 at [halfAt] and 0 at [zeroAt]. It does not say how
  /// much tolerance was built.
  double unrecoveredAt(DateTime instant) {
    if (instant.isBefore(start) || !instant.isBefore(zeroAt)) return 0;
    if (!instant.isAfter(recoveryFrom)) return 1;
    final half = halfAt;
    if (half == null) return 1 - _fraction(recoveryFrom, instant, zeroAt);
    if (instant.isBefore(half)) {
      return 1 - 0.5 * _fraction(recoveryFrom, instant, half);
    }
    return 0.5 - 0.5 * _fraction(half, instant, zeroAt);
  }

  /// The window kind at [instant], null when there is no estimated
  /// tolerance left.
  ToleranceWindowKind? kindAt(DateTime instant) {
    if (instant.isBefore(start) || !instant.isBefore(slowestZeroAt)) {
      return null;
    }
    if (!instant.isBefore(zeroAt)) {
      return ToleranceWindowKind.recoveryTimeUncertain;
    }
    final half = halfAt;
    if (half == null) return ToleranceWindowKind.recoveringHalfUnknown;
    return instant.isBefore(half)
        ? ToleranceWindowKind.recovering
        : ToleranceWindowKind.partlyRecovered;
  }

  static double _fraction(DateTime from, DateTime instant, DateTime to) =>
      instant.difference(from).inMicroseconds /
      to.difference(from).inMicroseconds;
}

/// An estimated tolerance recovery timeline. Each query can leave out the
/// cross contributions, so the chart can draw them apart.
@immutable
final class ToleranceTimeline extends ToleranceEstimate {
  /// Creates a timeline.
  new({
    required List<ToleranceContribution> contributions,
    required List<Ingestion> uncounted,
    this.buildUp,
  }) : contributions = List.unmodifiable(contributions),
       uncounted = List.unmodifiable(uncounted);

  /// The counted ingestions, by start, then by identifier.
  final List<ToleranceContribution> contributions;

  /// Ingestions of group members the dataset has no usable times for, by
  /// start, then by identifier.
  final List<Ingestion> uncounted;

  /// The dataset's wording of when tolerance to the asked substance develops
  /// (its `full` text); null for a group or when it has none.
  final String? buildUp;

  Iterable<ToleranceContribution> _counted({required bool includeCross}) =>
      includeCross ? contributions : contributions.where((c) => !c.isCross);

  /// The highest unrecovered share of all contributions at [instant]; 0 is
  /// "no estimated tolerance", never "safe".
  double unrecoveredAt(DateTime instant, {bool includeCross = true}) {
    var level = 0.0;
    for (final c in _counted(includeCross: includeCross)) {
      final value = c.unrecoveredAt(instant);
      if (value > level) level = value;
    }
    return level;
  }

  /// The windows, each with the least recovered kind active in it, merged
  /// when they touch and have the same kind; a gap is "no estimated
  /// tolerance", never "safe".
  List<ToleranceWindow> windows({bool includeCross = true}) {
    final counted = _counted(includeCross: includeCross).toList();
    final bounds = <DateTime>{
      for (final c in counted) ...[
        c.start,
        ?c.halfAt,
        c.zeroAt,
        c.slowestZeroAt,
      ],
    }.toList()..sort();
    final windows = <ToleranceWindow>[];
    for (var i = 0; i + 1 < bounds.length; i++) {
      ToleranceWindowKind? kind;
      for (final c in counted) {
        final k = c.kindAt(bounds[i]);
        if (k != null && (kind == null || k.index < kind.index)) kind = k;
      }
      if (kind == null) continue;
      final last = windows.lastOrNull;
      if (last != null && last.kind == kind && last.end == bounds[i]) {
        windows.last = ToleranceWindow(kind, last.start, bounds[i + 1]);
      } else {
        windows.add(ToleranceWindow(kind, bounds[i], bounds[i + 1]));
      }
    }
    return List.unmodifiable(windows);
  }
}
