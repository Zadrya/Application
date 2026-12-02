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

/// The kind of a tolerance window, from the highest to the lowest.
enum ToleranceWindowKind {
  /// Not yet back to half tolerance.
  full,

  /// Not yet back to zero, and the dataset does not say when half is
  /// reached.
  fullOrHalf,

  /// Back to half, not yet to zero.
  half,
}

/// A span of time with one window kind, from [start] (included) to [end]
/// (excluded).
@immutable
final class ToleranceWindow {
  /// Creates a window.
  const new(this.kind, this.start, this.end);

  /// The kind of tolerance in the window.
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
  /// and before [zeroAt].
  const new({
    required this.ingestion,
    required this.isCross,
    required this.start,
    required this.recoveryFrom,
    required this.halfAt,
    required this.zeroAt,
  });

  /// The ingestion.
  final Ingestion ingestion;

  /// Whether it comes from another member of the substance's cross-tolerance
  /// groups.
  final bool isCross;

  /// When tolerance starts: the start of the ingestion.
  final DateTime start;

  /// When recovery starts: the end of the ingestion.
  final DateTime recoveryFrom;

  /// When tolerance is back to half, null when the dataset does not say.
  final DateTime? halfAt;

  /// When tolerance is back to zero.
  final DateTime zeroAt;

  /// The estimated level at [instant], from 0 (none) to 1 (full): straight
  /// lines through 1 at [recoveryFrom], 0.5 at [halfAt] and 0 at [zeroAt].
  double levelAt(DateTime instant) {
    if (instant.isBefore(start) || !instant.isBefore(zeroAt)) return 0;
    if (!instant.isAfter(recoveryFrom)) return 1;
    final half = halfAt;
    if (half == null) return 1 - _fraction(recoveryFrom, instant, zeroAt);
    if (instant.isBefore(half)) {
      return 1 - 0.5 * _fraction(recoveryFrom, instant, half);
    }
    return 0.5 - 0.5 * _fraction(half, instant, zeroAt);
  }

  /// The window kind at [instant], null when there is no tolerance.
  ToleranceWindowKind? kindAt(DateTime instant) {
    if (instant.isBefore(start) || !instant.isBefore(zeroAt)) return null;
    final half = halfAt;
    if (half == null) return ToleranceWindowKind.fullOrHalf;
    return instant.isBefore(half)
        ? ToleranceWindowKind.full
        : ToleranceWindowKind.half;
  }

  static double _fraction(DateTime from, DateTime instant, DateTime to) =>
      instant.difference(from).inMicroseconds /
      to.difference(from).inMicroseconds;
}

/// An estimated tolerance timeline. Each query can leave out the cross
/// contributions, so the chart can draw them apart.
@immutable
final class ToleranceTimeline extends ToleranceEstimate {
  /// Creates a timeline.
  new({
    required List<ToleranceContribution> contributions,
    required List<Ingestion> uncounted,
  }) : contributions = List.unmodifiable(contributions),
       uncounted = List.unmodifiable(uncounted);

  /// The counted ingestions, by start.
  final List<ToleranceContribution> contributions;

  /// Ingestions of group members the dataset has no usable times for.
  final List<Ingestion> uncounted;

  Iterable<ToleranceContribution> _counted({required bool includeCross}) =>
      includeCross ? contributions : contributions.where((c) => !c.isCross);

  /// The highest level of all contributions at [instant].
  double levelAt(DateTime instant, {bool includeCross = true}) {
    var level = 0.0;
    for (final c in _counted(includeCross: includeCross)) {
      final value = c.levelAt(instant);
      if (value > level) level = value;
    }
    return level;
  }

  /// The windows, each with the highest kind active in it, merged when they
  /// touch and have the same kind; the gaps are zero tolerance.
  List<ToleranceWindow> windows({bool includeCross = true}) {
    final counted = _counted(includeCross: includeCross).toList();
    final bounds = <DateTime>{
      for (final c in counted) ...[c.start, ?c.halfAt, c.zeroAt],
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
