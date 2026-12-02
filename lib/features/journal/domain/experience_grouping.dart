// SPDX-License-Identifier: GPL-3.0-or-later

/// Experience grouping: which experience a new ingestion joins, and the sort
/// time of an experience (docs/adr/0018-experience-grouping.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';

/// The grouping window of docs/SPEC.md, "Confirmed defaults".
const defaultGroupingWindow = Duration(hours: 12);

/// The user's choice when logging, instead of the automatic assignment.
@immutable
sealed class GroupingOverride {
  const new();
}

/// Join the experience [experienceId], whatever the window says.
final class ChooseExperience extends GroupingOverride {
  /// Creates the choice. Throws an [ArgumentError] when [experienceId] is not
  /// a UUIDv7.
  new(this.experienceId) {
    checkUuidV7(experienceId, 'experienceId');
  }

  /// The chosen experience.
  final String experienceId;
}

/// Start a new experience, whatever the window says.
final class ForceNewExperience extends GroupingOverride {
  /// Creates the choice.
  const new();
}

/// Where a new ingestion goes.
@immutable
sealed class ExperienceAssignment {
  const new();
}

/// The ingestion joins the stored experience [experienceId].
final class ExistingExperience extends ExperienceAssignment {
  /// Creates the assignment.
  const new(this.experienceId);

  /// The experience it joins.
  final String experienceId;

  @override
  bool operator ==(Object other) =>
      other is ExistingExperience && other.experienceId == experienceId;

  @override
  int get hashCode => experienceId.hashCode;

  @override
  String toString() => 'ExistingExperience($experienceId)';
}

/// The ingestion starts a new experience.
final class NewExperience extends ExperienceAssignment {
  /// Creates the assignment.
  const new();

  @override
  bool operator ==(Object other) => other is NewExperience;

  @override
  int get hashCode => (NewExperience).hashCode;

  @override
  String toString() => 'NewExperience()';
}

/// The experience a new ingestion from [startAt] to [endAt] (a single
/// instant when [endAt] is null) joins, given the [existing] ingestions. An
/// edited ingestion goes through [reassignExperience] instead.
///
/// With an [override], the user's choice wins. Otherwise it joins the
/// experience of the nearest ingestion that happened (not planned) when it
/// is at most [window] away, measured between the intervals of both
/// ingestions; ties go to the anchor that ends later, then to the larger
/// experience id. It starts a new experience when none is that near. Throws an
/// [ArgumentError] when [window] is negative, an instant is not UTC or
/// [endAt] is before [startAt].
ExperienceAssignment assignExperience({
  required DateTime startAt,
  required Iterable<Ingestion> existing,
  DateTime? endAt,
  Duration window = defaultGroupingWindow,
  GroupingOverride? override,
}) {
  if (window.isNegative) {
    throw ArgumentError.value(window, 'window', 'negative');
  }
  checkInstant(startAt, 'startAt');
  if (endAt != null) {
    checkInstant(endAt, 'endAt');
    if (endAt.isBefore(startAt)) {
      throw ArgumentError.value(endAt, 'endAt', 'before startAt');
    }
  }
  switch (override) {
    case ChooseExperience(:final experienceId):
      return ExistingExperience(experienceId);
    case ForceNewExperience():
      return const NewExperience();
    case null:
  }
  final end = endAt ?? startAt;
  Ingestion? best;
  Duration? bestDistance;
  for (final anchor in existing) {
    if (anchor.isPlanned) continue;
    final distance = _distance(startAt, end, anchor.startAt, _end(anchor));
    if (distance > window) continue;
    if (best == null || _isBetter(anchor, distance, best, bestDistance!)) {
      best = anchor;
      bestDistance = distance;
    }
  }
  return best == null
      ? const NewExperience()
      : ExistingExperience(best.experienceId);
}

/// Where an edited ingestion goes, and the experience it leaves empty.
@immutable
final class Reassignment {
  /// Creates the result.
  const new(this.assignment, {this.emptiedExperienceId});

  /// The experience the edited ingestion belongs to after the edit.
  final ExperienceAssignment assignment;

  /// The experience the move leaves without any ingestion, which UC-03
  /// deletes only after the user confirms; null when nothing is left empty.
  final String? emptiedExperienceId;

  @override
  bool operator ==(Object other) =>
      other is Reassignment &&
      other.assignment == assignment &&
      other.emptiedExperienceId == emptiedExperienceId;

  @override
  int get hashCode => Object.hash(assignment, emptiedExperienceId);

  @override
  String toString() => 'Reassignment($assignment, $emptiedExperienceId)';
}

/// Where the [edited] ingestion (its new values, with the experience it is
/// stored in) goes, given the [existing] ingestions, which include its
/// stored row.
///
/// An edit never moves an ingestion by itself, whatever its new time: it
/// stays in `edited.experienceId` unless the [override] chooses another
/// experience or forces a new one. When the move leaves the old experience
/// without any other ingestion, planned ones included, the result names it.
Reassignment reassignExperience({
  required Ingestion edited,
  required Iterable<Ingestion> existing,
  GroupingOverride? override,
}) {
  final current = edited.experienceId;
  final target = switch (override) {
    ChooseExperience(:final experienceId) => experienceId,
    ForceNewExperience() => null,
    null => current,
  };
  if (target == current) return Reassignment(ExistingExperience(current));
  final keepsOthers = existing.any(
    (other) => other.experienceId == current && other.id != edited.id,
  );
  return Reassignment(
    target == null ? const NewExperience() : ExistingExperience(target),
    emptiedExperienceId: keepsOthers ? null : current,
  );
}

/// The instant the journal sorts an experience with these [ingestions] by:
/// the earliest start of those that happened, or of the planned ones when
/// all are planned; null when there is none.
DateTime? experienceSortAt(Iterable<Ingestion> ingestions) {
  DateTime? earliest(Iterable<Ingestion> some) => some
      .map((ingestion) => ingestion.startAt)
      .fold<DateTime?>(
        null,
        (min, start) => min == null || start.isBefore(min) ? start : min,
      );
  return earliest(ingestions.where((ingestion) => !ingestion.isPlanned)) ??
      earliest(ingestions);
}

DateTime _end(Ingestion ingestion) => ingestion.endAt ?? ingestion.startAt;

/// Zero when the intervals touch or overlap, otherwise the gap between them.
Duration _distance(
  DateTime aStart,
  DateTime aEnd,
  DateTime bStart,
  DateTime bEnd,
) {
  if (aEnd.isBefore(bStart)) return bStart.difference(aEnd);
  if (bEnd.isBefore(aStart)) return aStart.difference(bEnd);
  return Duration.zero;
}

bool _isBetter(
  Ingestion anchor,
  Duration distance,
  Ingestion best,
  Duration bestDistance,
) {
  if (distance != bestDistance) return distance < bestDistance;
  final end = _end(anchor);
  final bestEnd = _end(best);
  if (end != bestEnd) return end.isAfter(bestEnd);
  return anchor.experienceId.compareTo(best.experienceId) > 0;
}
