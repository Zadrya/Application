// SPDX-License-Identifier: GPL-3.0-or-later

/// What a surface outside the app (a widget, the iOS Live Activity, the
/// Android ongoing notification) shows
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';

/// How many points a [SurfaceCurve] has, evenly spaced.
const surfaceCurvePoints = 33;

/// The longest substance name a surface gets, in runes.
const maxSurfaceNameLength = 60;

/// [until] in whole hours after [from], rounded up: an exact length would tell
/// many substances (ADR 0053, Names hidden).
DateTime inWholeHoursAfter(DateTime from, DateTime until) {
  final hours =
      until.difference(from).inMilliseconds / Duration.millisecondsPerHour;
  return from.add(Duration(hours: hours.ceil()));
}

/// What a surface shows. Every instant is absolute, so the content stays
/// true for hours without the app running, and after a zone change.
@immutable
sealed class SurfaceContent {
  const new();

  /// What to draw at [now]: this content, or [NothingActive] once it is
  /// over, or while the clock reads earlier than the last dose (it was set
  /// back), when no elapsed time would be true.
  SurfaceContent visibleAt(DateTime now) => switch (this) {
    ActiveContent(:final lastTakenAt, :final showUntil)
        when !now.isBefore(lastTakenAt) && now.isBefore(showUntil) =>
      this,
    _ => const NothingActive(),
  };
}

/// Nothing to show.
final class NothingActive extends SurfaceContent {
  /// Creates the content.
  const new();

  @override
  bool operator ==(Object other) => other is NothingActive;

  @override
  int get hashCode => (NothingActive).hashCode;
}

/// An experience is active.
sealed class ActiveContent extends SurfaceContent {
  new({required this.lastTakenAt, required this.showUntil}) {
    checkInstant(lastTakenAt, 'lastTakenAt');
    checkInstant(showUntil, 'showUntil');
    if (!showUntil.isAfter(lastTakenAt)) {
      throw ArgumentError.value(showUntil, 'showUntil', 'not after the dose');
    }
  }

  /// The last moment the user's last dose was taken, in UTC: the surface
  /// counts the elapsed time from it.
  final DateTime lastTakenAt;

  /// From this instant, in UTC, the surface shows nothing.
  final DateTime showUntil;
}

/// An experience is active, and nothing here tells which or of what: the
/// form while names are hidden. It has no field for a name, a curve or an
/// end of effects, so none can be passed.
final class ActiveWithoutNames extends ActiveContent {
  /// Creates the content. Throws an [ArgumentError] when an instant is not
  /// whole UTC milliseconds or [showUntil] is not after [lastTakenAt].
  new({required super.lastTakenAt, required super.showUntil});

  @override
  bool operator ==(Object other) =>
      other is ActiveWithoutNames &&
      other.lastTakenAt == lastTakenAt &&
      other.showUntil == showUntil;

  @override
  int get hashCode => Object.hash(lastTakenAt, showUntil);
}

/// An experience is active, and names may be shown.
final class ActiveWithNames extends ActiveContent {
  /// Creates the content. Throws an [ArgumentError] as [ActiveWithoutNames]
  /// does, when [substance] is blank or longer than [maxSurfaceNameLength],
  /// or when a [curve] comes without a known end or starts after the dose.
  new({
    required super.lastTakenAt,
    required super.showUntil,
    required this.substance,
    required this.isEndKnown,
    this.curve,
  }) {
    checkNotBlank(substance, 'substance');
    if (substance.runes.length > maxSurfaceNameLength) {
      throw ArgumentError.value(substance, 'substance', 'too long');
    }
    if (curve case final curve?
        when !isEndKnown || curve.startAt.isAfter(lastTakenAt)) {
      throw ArgumentError.value(curve, 'curve', 'not of this content');
    }
  }

  /// The name of the substance of the last dose.
  final String substance;

  /// Whether [showUntil] is the latest end of the effects, from the
  /// dataset. When false it only says when to stop showing: a surface never
  /// shows it as an end.
  final bool isEndKnown;

  /// The mini curve, or null when a dose has no curve.
  final SurfaceCurve? curve;

  /// This content once the names are hidden: nothing here tells which it was.
  ActiveWithoutNames get withoutNames => ActiveWithoutNames(
    lastTakenAt: lastTakenAt,
    showUntil: inWholeHoursAfter(lastTakenAt, showUntil),
  );

  @override
  bool operator ==(Object other) =>
      other is ActiveWithNames &&
      other.lastTakenAt == lastTakenAt &&
      other.showUntil == showUntil &&
      other.substance == substance &&
      other.isEndKnown == isEndKnown &&
      other.curve == curve;

  @override
  int get hashCode =>
      Object.hash(lastTakenAt, showUntil, substance, isEndKnown, curve);
}

/// The mini curve: how far the effects are along, never how strong.
@immutable
final class SurfaceCurve {
  /// Creates the curve. Throws an [ArgumentError] unless [startAt] is whole
  /// UTC milliseconds, [points] are [surfaceCurvePoints] values from 0 to
  /// 100 or null that reach 100, and [partial] are indices of [points] above
  /// zero, in order.
  new({
    required this.startAt,
    required List<int?> points,
    required this.isApproximate,
    List<int> partial = const [],
  }) : points = List.unmodifiable(points),
       partial = List.unmodifiable(partial) {
    checkInstant(startAt, 'startAt');
    if (points.length != surfaceCurvePoints ||
        points.any((p) => p != null && (p < 0 || p > 100)) ||
        !points.contains(100)) {
      throw ArgumentError.value(points, 'points', 'not a normalized curve');
    }
    var previous = -1;
    for (final i in partial) {
      if (i <= previous || i >= points.length || (points[i] ?? 0) == 0) {
        throw ArgumentError.value(partial, 'partial', 'not of these points');
      }
      previous = i;
    }
  }

  /// The instant of the first point; the last one is at
  /// [ActiveContent.showUntil].
  final DateTime startAt;

  /// The heights, in percent of the highest one. Null where no height is
  /// known but the effects may last: a surface leaves a gap or a dashed
  /// stretch there, never a line at zero nor a solid one across it.
  final List<int?> points;

  /// The [points] that are not the whole, by index: they have a height, but
  /// the effects of another dose, which has none there, may last. A surface
  /// draws them dashed, as less than there may be.
  final List<int> partial;

  /// Whether a part comes from a total duration only, to be drawn as an
  /// estimate (docs/adr/0017-curve-model.md).
  final bool isApproximate;

  @override
  bool operator ==(Object other) {
    if (other is! SurfaceCurve ||
        other.startAt != startAt ||
        other.isApproximate != isApproximate) {
      return false;
    }
    return _sameList(other.points, points) && _sameList(other.partial, partial);
  }

  @override
  int get hashCode => Object.hash(
    startAt,
    isApproximate,
    Object.hashAll(points),
    Object.hashAll(partial),
  );
}

bool _sameList(List<int?> a, List<int?> b) {
  if (a.length != b.length) return false;
  for (final (i, value) in a.indexed) {
    if (b[i] != value) return false;
  }
  return true;
}
