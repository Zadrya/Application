// SPDX-License-Identifier: GPL-3.0-or-later

/// Which notifications to schedule for the reminders and alerts of
/// docs/SPEC.md (docs/adr/0054-reminder-model-and-planner.md, Planner).
library;

import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/redose_plan.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/stats/domain/stats_period.dart';
import 'package:zadrya/features/stats/domain/substance_stats.dart';
import 'package:zadrya/features/substances/domain/curve/effect_duration.dart';

/// The most notifications iOS keeps pending for one app.
const maxPendingNotifications = 64;

/// The hour from which hydration reminders are quiet, on the device's clock.
const quietHoursStart = 23;

/// The hour at which they come again.
const quietHoursEnd = 8;

/// The difference between the device's local time and UTC at an instant,
/// daylight saving included.
typedef UtcOffsetAt = Duration Function(DateTime instant);

/// A notification to schedule. It holds identifiers and no text, so that
/// whoever writes the text decides whether a substance is named.
@immutable
final class PlannedNotification {
  /// Creates the notification.
  const new({
    required this.at,
    required this.kind,
    required this.reminderId,
    this.experienceId,
    this.ingestionId,
    this.substanceRef,
    this.isEstimate = false,
  });

  /// When it fires at the earliest, in UTC.
  final DateTime at;

  /// The kind of its reminder.
  final ReminderKind kind;

  /// The reminder it comes from.
  final String reminderId;

  /// The experience it is about; null for a supplement.
  final String? experienceId;

  /// The planned dose it is about; null for any other kind.
  final String? ingestionId;

  /// The substance of an alert, as `Ingestion.substanceRef`: a dataset name
  /// is in clear here, so it is never shown without asking the setting that
  /// hides names. Null for a reminder.
  final String? substanceRef;

  /// Whether [at] comes from an approximate curve (the longest total).
  final bool isEstimate;

  @override
  bool operator ==(Object other) =>
      other is PlannedNotification &&
      other.at == at &&
      other.kind == kind &&
      other.reminderId == reminderId &&
      other.experienceId == experienceId &&
      other.ingestionId == ingestionId &&
      other.substanceRef == substanceRef &&
      other.isEstimate == isEstimate;

  @override
  int get hashCode => Object.hash(
    at,
    kind,
    reminderId,
    experienceId,
    ingestionId,
    substanceRef,
    isEstimate,
  );
}

/// The notifications to have pending at [now] for the enabled [reminders],
/// nearest first, at most [limit]. When there are more, the alerts keep their
/// places first, and supplements and hydration share the others.
///
/// Only the user's own ingestions count, whatever is in [ingestions]: the
/// planned ones for [PlannedDoseReminder], and the others for every other
/// kind. Hydration and frequency also leave out one that starts after [now],
/// redose never does. [roasOf] gives the dataset's routes of a
/// substance (null when it is not in the dataset), [localDateOf] the date of
/// an ingestion in the zone it was logged in, as Stats counts it, and
/// [offsetAt] the device's local time. [justLogged] holds the ingestions the
/// user logged, or marked as taken, since the last plan: only they can set
/// off a frequency alert, so that planning again never repeats one.
List<PlannedNotification> planNotifications({
  required Iterable<Reminder> reminders,
  required Iterable<Ingestion> ingestions,
  required DateTime now,
  required UtcOffsetAt offsetAt,
  required List<Roa>? Function(String substanceRef) roasOf,
  required LocalDateOf localDateOf,
  Set<String> justLogged = const {},
  int limit = maxPendingNotifications,
}) {
  final own = [
    for (final ingestion in ingestions)
      if (const StatsFilter().keeps(ingestion)) ingestion,
  ];
  // Never for redose: a dose dated after now was taken all the same (the
  // clock was set back), and without it the alert would come early.
  final started = [
    for (final ingestion in own)
      if (!ingestion.startAt.isAfter(now)) ingestion,
  ];
  final notPassed = [
    for (final ingestion in ingestions)
      if (ingestion.isPlanned &&
          sameConsumer(ingestion.consumerName, null) &&
          ingestion.startAt.isAfter(now))
        ingestion,
  ];
  final planned = <PlannedNotification>[
    for (final reminder in _onePerSlot(reminders))
      ...switch (reminder) {
        HydrationReminder() => _hydration(
          reminder,
          started,
          now,
          offsetAt,
          roasOf,
        ),
        SupplementReminder() => _supplement(reminder, now, offsetAt, limit),
        RedoseAlert() => _redose(reminder, own, now, roasOf),
        FrequencyAlert() => _frequency(
          reminder,
          started,
          now,
          _civilDate(now, offsetAt),
          localDateOf,
          justLogged,
        ),
        PlannedDoseReminder() => _planned(reminder, notPassed),
      },
  ]..sort(_nearestFirst);
  return List.unmodifiable(_withinLimit(planned, limit));
}

/// At most [limit] of [planned], which is nearest first, in its order.
///
/// The alerts come first: there is one for each substance or planned dose, and
/// another reminder must never take its place. Of the places left, supplements
/// have half, so that weeks of them and a long experience leave room for each
/// other; what one of the two does not need goes to the other.
List<PlannedNotification> _withinLimit(
  List<PlannedNotification> planned,
  int limit,
) {
  if (planned.length <= limit) return planned;
  int count(bool Function(ReminderKind kind) has) =>
      planned.where((n) => has(n.kind)).length;
  final alerts = math.min(limit, count(_isAlert));
  final left = limit - alerts;
  final hydration = count((kind) => kind == ReminderKind.hydration);
  final supplements = math.min(
    count((kind) => kind == ReminderKind.supplement),
    math.max((left + 1) ~/ 2, left - hydration),
  );
  Iterable<PlannedNotification> nearest(
    int places,
    bool Function(ReminderKind kind) has,
  ) => planned.where((n) => has(n.kind)).take(places);
  return [
    ...nearest(alerts, _isAlert),
    ...nearest(supplements, (kind) => kind == ReminderKind.supplement),
    ...nearest(left - supplements, (kind) => kind == ReminderKind.hydration),
  ]..sort(_nearestFirst);
}

bool _isAlert(ReminderKind kind) => switch (kind) {
  ReminderKind.frequency || ReminderKind.redose || ReminderKind.planned => true,
  ReminderKind.supplement || ReminderKind.hydration => false,
};

/// The enabled reminders, the oldest (smallest id) of each slot. The
/// repository keeps one enabled per slot; a row changed outside it must not
/// notify twice.
Iterable<Reminder> _onePerSlot(Iterable<Reminder> reminders) {
  final slots = <Object>{};
  return [
    for (final reminder
        in reminders.where((r) => r.enabled).toList()
          ..sort((a, b) => a.id.compareTo(b.id)))
      if (reminder.slot == null || slots.add(reminder.slot!)) reminder,
  ];
}

/// The order at the same moment.
const List<ReminderKind> _byImportance = [
  ReminderKind.frequency,
  ReminderKind.planned,
  ReminderKind.redose,
  ReminderKind.supplement,
  ReminderKind.hydration,
];

int _nearestFirst(PlannedNotification a, PlannedNotification b) {
  final byTime = a.at.compareTo(b.at);
  if (byTime != 0) return byTime;
  final byKind = _byImportance
      .indexOf(a.kind)
      .compareTo(_byImportance.indexOf(b.kind));
  if (byKind != 0) return byKind;
  final byReminder = a.reminderId.compareTo(b.reminderId);
  if (byReminder != 0) return byReminder;
  final bySubstance = (a.substanceRef ?? '').compareTo(b.substanceRef ?? '');
  return bySubstance != 0
      ? bySubstance
      : (a.ingestionId ?? '').compareTo(b.ingestionId ?? '');
}

typedef _Active = ({Ingestion ingestion, DateTime until, bool isShort});

/// How long after the first dose of a session (owner), or after a short dose
/// itself, hydration reminders stop.
const _hydrationLimit = Duration(hours: 24);

/// How recent a dose lets a hydration reminder come at night (owner).
const _recentDose = Duration(hours: 6);

/// Every interval from the first dose of the stretch of reminders that is
/// running, while it lasts. A short dose, whose effects are known to end within
/// the [defaultGroupingWindow], brings them until its effects end (owner), and
/// for [_hydrationLimit] at most after its own start, which only a long time
/// range reaches. A longer one, or one that nobody knows the end of, does so
/// for [_hydrationLimit] at most after the first dose of its session. A dose
/// taken while they last keeps their rhythm, and one taken later starts another
/// stretch.
///
/// A dose belongs to the session when one before it is still active, one was
/// taken in the [defaultGroupingWindow] before it and the limit has not passed.
/// A short dose asks this only of short ones, so that it starts a session of
/// its own after a longer one. The first dose of another session moves the
/// limit for itself and what follows.
///
/// One in the quiet hours is dropped, not moved, unless a dose was taken in
/// the [_recentDose] before it.
Iterable<PlannedNotification> _hydration(
  HydrationReminder reminder,
  List<Ingestion> own,
  DateTime now,
  UtcOffsetAt offsetAt,
  List<Roa>? Function(String substanceRef) roasOf,
) sync* {
  final doses =
      [
          for (final ingestion in own)
            _active(ingestion, roasOf(ingestion.substanceRef)),
        ].where((dose) => dose.until.isAfter(dose.ingestion.startAt)).toList()
        ..sort((a, b) => _oldestFirst(a.ingestion, b.ingestion));
  var session = <_Active>[];
  DateTime? start;
  DateTime? end;
  DateTime? stop;
  for (final dose in doses) {
    final at = dose.ingestion.startAt;
    final isRunning = end != null && !at.isAfter(end);
    if (!isRunning) start = at;
    if (!isRunning || !at.isBefore(stop!) || !_joins(dose, session)) {
      session = [];
      stop = at.add(_hydrationLimit);
    }
    session.add(dose);
    final limit = dose.isShort ? at.add(_hydrationLimit) : stop;
    final until = dose.until.isAfter(limit) ? limit : dose.until;
    if (!isRunning || until.isAfter(end)) end = until;
  }
  if (start == null || end == null) return;
  final interval = Duration(minutes: reminder.everyMinutes);
  final passed =
      now.difference(start).inMicroseconds ~/ interval.inMicroseconds;
  final first = math.max(0, passed) + 1;
  for (var n = first; ; n++) {
    final at = start.add(interval * n);
    if (!at.isBefore(end)) return;
    if (_isQuiet(at, offsetAt) && !own.any((dose) => _isRecent(dose, at))) {
      continue;
    }
    yield PlannedNotification(
      at: at,
      kind: reminder.kind,
      reminderId: reminder.id,
      experienceId: doses
          .lastWhere(
            (dose) =>
                !dose.ingestion.startAt.isAfter(at) && dose.until.isAfter(at),
          )
          .ingestion
          .experienceId,
    );
  }
}

/// Whether [dose] belongs to the running [session] ([_hydration]).
bool _joins(_Active dose, List<_Active> session) {
  final at = dose.ingestion.startAt;
  final before = session.where((d) => d.isShort || !dose.isShort);
  return before.any((d) => !at.isAfter(d.until)) &&
      before.any(
        (d) => at.difference(_lastTaken(d.ingestion)) <= defaultGroupingWindow,
      );
}

/// The last moment [ingestion] was taken.
DateTime _lastTaken(Ingestion ingestion) =>
    ingestion.endAt ?? ingestion.startAt;

/// From 23:00 until 08:00 on the device's clock.
bool _isQuiet(DateTime instant, UtcOffsetAt offsetAt) {
  final hour = instant.add(offsetAt(instant)).hour;
  return hour >= quietHoursStart || hour < quietHoursEnd;
}

/// Whether the last moment [ingestion] was taken is at most [_recentDose]
/// before [at], with or without duration data: the user was awake.
bool _isRecent(Ingestion ingestion, DateTime at) =>
    at.difference(_lastTaken(ingestion)) <= _recentDose;

/// [ingestion] with when it stops asking for hydration, and whether it is
/// short ([_hydration]). It stops at the end of its effects, without the
/// afterglow. When nobody knows it, 24 hours after the last moment taken, or
/// the known phases when they are longer ([EffectDuration.assumedMinutes]).
/// Without durations, the last moment taken: nothing says that an experience
/// is active.
_Active _active(Ingestion ingestion, List<Roa>? roas) {
  final route = ingestion.route;
  final roa = route is DatasetRoute
      ? roas?.where((r) => r.route == route.route).firstOrNull
      : null;
  final duration = EffectDuration.of(roa?.duration);
  return (
    ingestion: ingestion,
    until: _lastTaken(ingestion).add(
      Duration(milliseconds: ((duration?.assumedMinutes ?? 0) * 60000).ceil()),
    ),
    isShort:
        duration != null &&
        duration.isEndKnown &&
        duration.minutes <= defaultGroupingWindow.inMinutes,
  );
}

/// Every day at the time of day, on the device's clock.
Iterable<PlannedNotification> _supplement(
  SupplementReminder reminder,
  DateTime now,
  UtcOffsetAt offsetAt,
  int limit,
) sync* {
  final today = _civilDate(now, offsetAt);
  DateTime? last;
  // Two days more than the limit: today's time may have passed, and a date the
  // zone skipped gives none.
  for (var day = 0; day <= limit + 1; day++) {
    final at = _instantOf(
      _addDays(today, day).add(Duration(minutes: reminder.minuteOfDay)),
      offsetAt,
    );
    // The time of a skipped date is that of the next one.
    if (!at.isAfter(now) || at == last) continue;
    last = at;
    yield PlannedNotification(
      at: at,
      kind: reminder.kind,
      reminderId: reminder.id,
    );
  }
}

/// One alert per substance, at the time the redose form suggests
/// ([suggestRedoseTime]), so that it never comes where the form gives none
/// for lack of data, nor earlier.
///
/// The form is asked as of [now] and as of the dose that sets the time:
/// what was not known to be over when that dose was taken keeps the alert
/// silent, also in a later plan.
Iterable<PlannedNotification> _redose(
  RedoseAlert reminder,
  List<Ingestion> own,
  DateTime now,
  List<Roa>? Function(String substanceRef) roasOf,
) sync* {
  final bySubstance = <String, List<Ingestion>>{};
  for (final ingestion in own) {
    (bySubstance[ingestion.substanceRef] ??= []).add(ingestion);
  }
  for (final MapEntry(key: substance, value: doses) in bySubstance.entries) {
    final roas = roasOf(substance) ?? const <Roa>[];
    RedoseSuggestion formAt(DateTime moment) => suggestRedoseTime(
      substanceRef: substance,
      consumerName: null,
      ingestions: doses,
      roas: roas,
      now: moment,
    );
    // Without a dose the time is "now": every redose time has passed.
    if (formAt(now)
        case SuggestedRedoseTime(:final at, :final basis, :final dose?)
        when at.isAfter(now)) {
      if (formAt(dose.startAt) is NoRedoseTime) continue;
      yield PlannedNotification(
        at: at,
        kind: reminder.kind,
        reminderId: reminder.id,
        experienceId: dose.experienceId,
        substanceRef: substance,
        isEstimate: basis == RedoseBasis.total,
      );
    }
  }
}

/// One for each of [doses], when it is to start: the instant counts, in
/// whatever zone the device is by then.
Iterable<PlannedNotification> _planned(
  PlannedDoseReminder reminder,
  List<Ingestion> doses,
) => [
  for (final dose in doses)
    PlannedNotification(
      at: dose.startAt,
      kind: reminder.kind,
      reminderId: reminder.id,
      experienceId: dose.experienceId,
      ingestionId: dose.id,
      substanceRef: dose.substanceRef,
    ),
];

/// Now, when a dose just logged leaves the count of the window at the
/// threshold or above.
Iterable<PlannedNotification> _frequency(
  FrequencyAlert reminder,
  List<Ingestion> own,
  DateTime now,
  DateTime today,
  LocalDateOf localDateOf,
  Set<String> justLogged,
) sync* {
  final filter = StatsFilter(substanceRef: reminder.substanceRef);
  final from = _addDays(today, 1 - reminder.windowDays);
  final counted = <Ingestion>[];
  for (final ingestion in own.where(filter.keeps)) {
    final date = localDateOf(ingestion);
    checkCivilDate(date, 'localDateOf');
    // No last day: a dose that happened can be dated tomorrow, by the zone it
    // was logged in.
    if (!date.isBefore(from)) counted.add(ingestion);
  }
  final logged = [
    for (final ingestion in counted)
      if (justLogged.contains(ingestion.id)) ingestion,
  ]..sort(_oldestFirst);
  if (counted.length < reminder.uses || logged.isEmpty) return;
  yield PlannedNotification(
    at: now,
    kind: reminder.kind,
    reminderId: reminder.id,
    experienceId: logged.last.experienceId,
    substanceRef: reminder.substanceRef,
  );
}

int _oldestFirst(Ingestion a, Ingestion b) {
  final byStart = a.startAt.compareTo(b.startAt);
  return byStart != 0 ? byStart : a.id.compareTo(b.id);
}

/// The device's date at [instant], as midnight UTC of the date.
DateTime _civilDate(DateTime instant, UtcOffsetAt offsetAt) {
  final local = instant.add(offsetAt(instant));
  return DateTime.utc(local.year, local.month, local.day);
}

DateTime _addDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);

/// The first instant at which the device's clock shows [wall] (written as if
/// it were UTC). When the clock jumps over [wall], the time as late after
/// the jump as [wall] is after its start: later, never earlier.
DateTime _instantOf(DateTime wall, UtcOffsetAt offsetAt) {
  // No offset reaches a day, so these are the offsets around the instant.
  final before = offsetAt(wall.subtract(const Duration(days: 1)));
  final after = offsetAt(wall.add(const Duration(days: 1)));
  final first = wall.subtract(before);
  if (offsetAt(first) == before) return first;
  final second = wall.subtract(after);
  return offsetAt(second) == after ? second : first;
}
