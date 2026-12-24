// SPDX-License-Identifier: GPL-3.0-or-later

/// Planning a redose and marking a planned dose as taken (UC-04,
/// docs/adr/0036-plan-redose.md).
library;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/substances/domain/curve/intensity_curve.dart';
import 'package:zadrya/features/substances/domain/interactions/active_window.dart';
import 'package:zadrya/features/substances/domain/interactions/logging_check.dart';

/// Where a suggested redose time comes from.
enum RedoseBasis {
  /// The latest start of the offset of the earlier doses, with every phase
  /// at its maximum.
  offset,

  /// An approximate curve, which has no offset: the end of the longest
  /// total, later than any real offset start.
  total,

  /// Every earlier dose is past that point already: now.
  now,
}

/// Why there is no suggested redose time.
enum RedoseGap {
  /// The consumer has no dose of the substance to follow.
  noEarlierDose,

  /// The dataset has no entry for the route of an earlier dose (a custom
  /// substance or route included).
  noRouteData,

  /// The route of an earlier dose has no durations.
  noDurationData,

  /// The durations of an earlier dose shape no curve, or do not say when
  /// its effects end ([IntensityCurve.isEndKnown]).
  incompleteDurationData,
}

/// The time a redose form starts with, or why it starts with none.
@immutable
sealed class RedoseSuggestion {
  const new();
}

/// The earliest time a redose is suggested at, late rather than early.
final class SuggestedRedoseTime extends RedoseSuggestion {
  /// Creates the result.
  const new({required this.at, required this.basis, this.dose});

  /// The suggested time, in UTC.
  final DateTime at;

  /// Where [at] comes from.
  final RedoseBasis basis;

  /// The dose whose redose time [at] is, the latest one when several share
  /// it; null for [RedoseBasis.now].
  final Ingestion? dose;
}

/// No suggested time: the form starts without one and says [reason].
final class NoRedoseTime extends RedoseSuggestion {
  /// Creates the result.
  const new(this.reason);

  /// Why.
  final RedoseGap reason;
}

/// The earliest sensible time to redose [substanceRef] for [consumerName]
/// (null for the user), from [ingestions] and [roas], the dataset routes of
/// the substance (empty when it is not in the dataset), at [now].
///
/// Only the ingestions of that substance and consumer count, planned ones
/// included, so a second plan follows the first. One whose effects and
/// after effects ended before [now] ([activeEndOf], which never takes known
/// phases for the end when others are missing) is left out; so is one
/// without duration data that was taken more than [defaultInteractionWindow]
/// before [now]. Each route of the rest is built as a curve: when one has
/// none, or one without a redose time (its end is not known), there is no
/// suggestion ([NoRedoseTime]), never an invented one. When every dose was
/// left out, one of them like that also leaves no suggestion, since only a
/// redose time can be past, unless it was left out already when the last
/// dose that has one was taken. Otherwise the time is the latest `redoseAt`
/// of every dose (the latest offset start, or the end of the longest total
/// for an approximate curve), or [now] when that is before it, rounded up to
/// the next whole minute.
///
/// A planned dose with a redose time sets a time to come, but never turns
/// silence into [now], since it may not have been taken: when the other
/// doses alone give no suggestion, neither does this.
RedoseSuggestion suggestRedoseTime({
  required String substanceRef,
  required String? consumerName,
  required Iterable<Ingestion> ingestions,
  required List<Roa> roas,
  required DateTime now,
}) {
  final own = [
    for (final ingestion in ingestions)
      if (ingestion.substanceRef == substanceRef &&
          sameConsumer(ingestion.consumerName, consumerName))
        ingestion,
  ]..sort(_byStart);
  if (own.isEmpty) return const NoRedoseTime(RedoseGap.noEarlierDose);
  final byRoute = <IngestionRoute, List<Ingestion>>{};
  final leftOut = <Ingestion>[];
  for (final ingestion in own) {
    if (_counts(ingestion, roas, now)) {
      byRoute.putIfAbsent(ingestion.route, () => []).add(ingestion);
    } else {
      leftOut.add(ingestion);
    }
  }
  // "Now" says the earlier doses are past their redose time. One without
  // such a time leaves no suggestion, unless it was left out already when
  // the last dose that has one was taken.
  if (byRoute.isEmpty) {
    final gaps = {
      for (final ingestion in leftOut) ingestion: _gapOf(ingestion, roas),
    };
    final known = leftOut.where((i) => gaps[i] == null).lastOrNull;
    for (final MapEntry(key: ingestion, value: gap) in gaps.entries) {
      if (gap != null &&
          (known == null || _counts(ingestion, roas, known.startAt))) {
        return NoRedoseTime(gap);
      }
    }
  }
  DateTime? latest;
  Ingestion? setBy;
  var approximate = false;
  for (final group in byRoute.values) {
    switch (_timeline(group, roas)) {
      case MissingDurationData(:final reason):
        return NoRedoseTime(_gap(reason));
      case IntensityCurve(:final effects):
        for (final effect in effects) {
          final at = effect.redoseAt;
          if (at == null) {
            return const NoRedoseTime(RedoseGap.incompleteDurationData);
          }
          if (latest == null || at.isAfter(latest)) {
            latest = at;
            setBy = effect.ingestion;
            approximate = effect.isApproximate;
          } else if (at == latest) {
            if (_byStart(effect.ingestion, setBy!) > 0) {
              setBy = effect.ingestion;
            }
            approximate = approximate || effect.isApproximate;
          }
        }
    }
  }
  if (latest == null || latest.isBefore(now)) {
    // A plan whose redose time is past says nothing about the other doses,
    // since it may never have been taken: they decide without it.
    final others = [
      for (final ingestion in own)
        if (!ingestion.isPlanned || _gapOf(ingestion, roas) != null) ingestion,
    ];
    if (others.isNotEmpty && others.length < own.length) {
      final without = suggestRedoseTime(
        substanceRef: substanceRef,
        consumerName: consumerName,
        ingestions: others,
        roas: roas,
        now: now,
      );
      if (without is NoRedoseTime) return without;
    }
    return SuggestedRedoseTime(at: _upToMinute(now), basis: RedoseBasis.now);
  }
  return SuggestedRedoseTime(
    at: _upToMinute(latest),
    basis: approximate ? RedoseBasis.total : RedoseBasis.offset,
    dose: setBy,
  );
}

/// Whether [ingestion] can still move the redose time at [at]: its effects
/// and after effects have not ended ([activeEndOf]) or, without duration
/// data, it was taken no more than [defaultInteractionWindow] before.
bool _counts(Ingestion ingestion, List<Roa> roas, DateTime at) {
  final last = ingestion.endAt ?? ingestion.startAt;
  final activeEnd = activeEndOf(ingestion, roas);
  return activeEnd == null
      ? !last.isBefore(at.subtract(defaultInteractionWindow))
      : !activeEnd.isBefore(at);
}

/// Why [ingestion] has no redose time, or null when it has one.
RedoseGap? _gapOf(Ingestion ingestion, List<Roa> roas) =>
    switch (_timeline([ingestion], roas)) {
      MissingDurationData(:final reason) => _gap(reason),
      IntensityCurve(redoseAt: null) => RedoseGap.incompleteDurationData,
      IntensityCurve() => null,
    };

/// The curve of [group], which shares one route, from that route's entry.
SubstanceTimeline _timeline(List<Ingestion> group, List<Roa> roas) {
  final route = group.first.route;
  final roa = route is DatasetRoute
      ? roas.where((r) => r.route == route.route).firstOrNull
      : null;
  return SubstanceTimeline.build(ingestions: group, roa: roa);
}

RedoseGap _gap(MissingDurationReason reason) => switch (reason) {
  MissingDurationReason.noRouteData => RedoseGap.noRouteData,
  MissingDurationReason.noDurationData => RedoseGap.noDurationData,
  MissingDurationReason.incompleteDurationData =>
    RedoseGap.incompleteDurationData,
};

/// [at] rounded up to the next whole minute, so a time picked on a clock
/// (to the minute) is never earlier than the suggestion, and the
/// suggestion is never earlier than the curve's.
DateTime _upToMinute(DateTime at) {
  const minute = Duration.microsecondsPerMinute;
  final micros = at.microsecondsSinceEpoch;
  final rest = micros % minute;
  return rest == 0
      ? at
      : DateTime.fromMicrosecondsSinceEpoch(
          micros - rest + minute,
          isUtc: true,
        );
}

/// [planned], a single dose, turned into a real ingestion taken at [now]:
/// never in the future, and as late as that allows, so its effects and the
/// interaction window never end early; the user can edit the time
/// afterwards. A time range is not marked this way: the screen asks when it
/// really started and ended (docs/adr/0036-plan-redose.md, Mark as taken).
///
/// Throws an [ArgumentError] when [planned] is not planned or is a time
/// range, or [now] is not whole UTC milliseconds.
Ingestion markTaken(Ingestion planned, DateTime now) {
  checkInstant(now, 'now');
  if (!planned.isPlanned) {
    throw ArgumentError.value(planned.id, 'planned', 'not planned');
  }
  if (planned.endAt != null) {
    throw ArgumentError.value(planned.id, 'planned', 'a time range');
  }
  return Ingestion(
    id: planned.id,
    experienceId: planned.experienceId,
    substanceRef: planned.substanceRef,
    route: planned.route,
    units: planned.units,
    startAt: now,
    zoneId: planned.zoneId,
    dose: planned.dose,
    isEstimate: planned.isEstimate,
    estimateDeviation: planned.estimateDeviation,
    stomach: planned.stomach,
    consumerName: planned.consumerName,
    notes: planned.notes,
    customUnitId: planned.customUnitId,
  );
}

/// The redoses the experience of [ingestions] offers: one per substance
/// and consumer, each the latest of its ingestions (planned ones included),
/// whose route, unit and custom unit the plan starts from; in the order of
/// each pair's first ingestion, by start, then identifier.
List<Ingestion> redoseChoices(Iterable<Ingestion> ingestions) {
  final latest = <(String, String?), Ingestion>{};
  // One person under several spellings is one choice (ADR 0038).
  for (final ingestion in [...ingestions]..sort(_byStart)) {
    latest[(ingestion.substanceRef, consumerKey(ingestion.consumerName))] =
        ingestion;
  }
  return List.unmodifiable(latest.values);
}

int _byStart(Ingestion a, Ingestion b) {
  final byStart = a.startAt.compareTo(b.startAt);
  return byStart != 0 ? byStart : a.id.compareTo(b.id);
}
