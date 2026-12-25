// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/domain/app_link.dart';
import 'package:zadrya/core/domain/uuid_v7_text.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/platform_locales.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/reminders/application/notification_text.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

export 'package:zadrya/features/reminders/application/notification_text.dart'
    show NotificationRequest;

part 'notification_gateway.g.dart';

/// How a request to the [NotificationGateway] ended.
enum NotificationOutcome {
  /// The system has it.
  done,

  /// A newer plan, or a change of what the text may say, took its place.
  superseded,

  /// Whether names may be shown is not known yet, so nothing was changed. The
  /// plan is given to the system as soon as it is.
  waiting,

  /// The user does not allow notifications: nothing was given to the system,
  /// and nothing is pending. While an earlier call can still change that, it
  /// is [unknown] instead.
  notAllowed,

  /// All data is being wiped, so nothing is given to the system.
  held,

  /// The system did what was asked, but an earlier call that it did not answer
  /// in time could still change it. What is pending is written again once it
  /// answers.
  unknown,

  /// The system refused or did not answer in time. A part of the plan may be
  /// pending, the nearest first.
  failed,
}

/// What the user lets the app do.
enum NotificationPermission {
  /// Notifications are allowed.
  allowed,

  /// They are not: refused, turned off, or never asked.
  notAllowed,

  /// It could not be read.
  unknown,
}

/// The first id of the notifications whose text is not the neutral one. The
/// neutral ones are below it, so those to remove when names are hidden can be
/// told apart without reading a text, also after the process that wrote them
/// ended.
const int _firstTellingId = LocalNotifications.idCount ~/ 2;

/// One entry of the plan in use, and the id it was given to the system with.
final class _Entry {
  new(this.request);

  /// The [id] of one that was shown, once another has taken its id.
  static const shownBefore = -1;

  final NotificationRequest request;

  /// Null until the system has it. One that was shown keeps it.
  int? id;

  /// The [id] it had before it was cancelled to be written again. The system
  /// can show it in that moment.
  int? cancelledId;
}

/// A call that the system has not answered in time. It can still have its
/// effect.
final class _LateCall {
  new({required this.changes, this.id, this.entry});

  /// The id it gives a notification, if it does.
  final int? id;

  /// The entry of a plan it gives to the system.
  final _Entry? entry;

  /// Whether it can change what is pending or shown.
  final bool changes;
}

/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. `ReminderScheduler` gives it a plan each time the launch becomes
/// ready: until then nothing is written or removed.
///
/// A call that is not answered in time is given up, and the next run starts.
/// It can still have its effect, so the plan in use is written again when it
/// answers, and nothing counts as done before.
///
/// The state is how the last plan ended, or null without one:
/// [NotificationOutcome.failed] and [NotificationOutcome.unknown] mean that
/// reminders may not come as planned.
@Riverpod(keepAlive: true)
class NotificationGateway extends _$NotificationGateway {
  late LocalNotifications _system;
  late WorkInFlight _work;

  Future<void> _last = Future.value();
  List<_Entry>? _plan;
  int _revision = 0;

  /// When [_plan] was made or last extended.
  DateTime? _filledAt;

  /// How long a plan that lacks only later notifications stays as it is.
  static const _refillAfter = Duration(hours: 12);

  /// How late one that is due can still be when a newer plan shows it. A clock
  /// that is set far ahead makes the whole plan due at once.
  static const _keptWhenDue = Duration(days: 1);

  /// The [_revision] whose plan the system has whole.
  int? _written;

  /// Whether [cancelDoseAlerts] took alerts out of [_plan] since [replace].
  bool _lacksDoseAlerts = false;

  /// What [cancelDoseAlerts] took out since the last plan. The system may still
  /// show one that it refused to cancel.
  List<_Entry> _gone = [];
  int _stops = 0;

  /// Every call the system has not answered, given up or not.
  final _open = <Future<void>>{};

  /// Those that were given up.
  final _late = <_LateCall>{};

  /// How many repairs may fail one after the other: a system that is late with
  /// every call would otherwise be asked for ever.
  static const _maxRepairs = 3;
  int _failedRepairs = 0;

  /// The same for cancelling what a late call set, when nothing is written.
  int _failedClears = 0;

  /// How many entries were answered after they were given up.
  int _lateEntries = 0;

  /// Whether a late call may have set an old notification that nothing has
  /// cancelled since.
  bool _mayHoldOld = false;

  /// How long after a refusal the system is asked again.
  static const _retryAfter = Duration(seconds: 5);
  Timer? _retry;
  NotificationOutcome? _outcome;

  @override
  NotificationOutcome? build() {
    _system = ref.watch(localNotificationsProvider);
    _work = ref.watch(workInFlightProvider);
    ref
      ..onDispose(_work.register(stop))
      ..onDispose(() => _retry?.cancel());
    // Not `ref.listen`: Riverpod pauses it while nothing listens to this
    // notifier, and names would then stay on show after they were hidden.
    final container = ref.container;
    for (final subscription in [
      container.listen(substanceNamesVisibleProvider, (_, _) => _changed()),
      container.listen(substanceNamesDecidedProvider, (_, _) => _changed()),
      container.listen(languagePreferenceSettingProvider, (_, _) => _changed()),
      container.listen(platformLocalesProvider, (_, _) => _changed()),
    ]) {
      ref.onDispose(subscription.close);
    }
    // What an earlier process may have left when it ended before it removed
    // the names.
    unawaited(Future.microtask(_changed));
    return null;
  }

  /// Replaces everything pending with [requests]. Those whose time has come
  /// are shown at once, also when a newer plan follows.
  ///
  /// One of the plan before that is due, and that the system has not shown yet,
  /// is shown too when [requests] only add later ones, unless it is a day old.
  Future<NotificationOutcome> replace(
    Iterable<NotificationRequest> requests,
  ) async {
    // Before the plan is kept: it would be written into the next journal.
    if (_isHeld) return NotificationOutcome.held;
    final now = ref.read(clockProvider).now();
    final due = <NotificationRequest>[];
    final later = <NotificationRequest>[];
    for (final request in requests) {
      (request.planned.at.isAfter(now) ? later : due).add(request);
    }
    later.sort((a, b) => a.planned.at.compareTo(b.planned.at));
    final late = _isExtendedBy(requests.toList())
        ? _plan!.where(
            (entry) =>
                !entry.request.planned.at.isAfter(now) &&
                now.difference(entry.request.planned.at) < _keptWhenDue &&
                // An alert about a dose is cancelled when it no longer holds.
                (_isDoseAlert(entry.request) ||
                    requests.any(
                      (other) =>
                          other.planned.reminderId ==
                          entry.request.planned.reminderId,
                    )),
          )
        : const <_Entry>[];
    // The system may still show the old one of a reminder that stays.
    final held = {
      for (final entry in [..._gone, ...?_plan])
        entry.request: entry.id ?? entry.cancelledId,
    };
    _gone = [];
    _plan = [
      ...late,
      for (final request in later.take(maxPendingNotifications))
        _Entry(request)..cancelledId = held[request],
    ];
    _filledAt = now;
    _lacksDoseAlerts = false;
    _failedRepairs = 0;
    _failedClears = 0;
    final outcomes = await Future.wait([...due.map(show), _rewrite()]);
    // A failure first: whoever asked tries that one again.
    if (outcomes.contains(NotificationOutcome.failed)) {
      return NotificationOutcome.failed;
    }
    return outcomes.firstWhere(
      (outcome) => outcome != NotificationOutcome.done,
      orElse: () => NotificationOutcome.done,
    );
  }

  /// Whether the system has a plan that [requests] would not improve: what is
  /// still to come is the same, or [requests] only add later ones, none of them
  /// an alert about a dose, while half of the places are still taken and the
  /// plan was filled in the last 12 hours.
  /// So it is not written at each return to the app, and the app adds what one
  /// day has used up when it is opened on the next.
  bool holds(List<NotificationRequest> requests) {
    if (!_isExtendedBy(requests)) return false;
    final left = _left.length;
    return left == requests.length ||
        !requests.skip(left).any(_isDoseAlert) &&
            left >= maxPendingNotifications ~/ 2 &&
            ref.read(clockProvider).now().difference(_filledAt!) < _refillAfter;
  }

  /// Whether the system has a plan whose part still to come is the first of
  /// [requests], or all of them.
  bool _isExtendedBy(List<NotificationRequest> requests) {
    if (_plan == null || !_isWhole) return false;
    // Those that were cancelled must be written again.
    if (_lacksDoseAlerts && requests.any(_isDoseAlert)) return false;
    final left = _left;
    return listEquals(left, requests.take(left.length).toList());
  }

  /// What is still to come of the plan.
  List<NotificationRequest> get _left {
    final now = ref.read(clockProvider).now();
    return [
      for (final entry in _plan ?? const <_Entry>[])
        if (entry.request.planned.at.isAfter(now)) entry.request,
    ];
  }

  /// Cancels every pending alert about a dose, a late one too, and takes them
  /// out of the plan, before a new one is made: a dose may have moved them, and
  /// a missing alert is safer than an early one. What is on show stays.
  ///
  /// When what is pending is not known to be the plan, everything pending goes,
  /// since an id does not tell the kind. The rest of a plan is then written
  /// again; one of an earlier process is not known, so the next plan does it.
  Future<NotificationOutcome> cancelDoseAlerts() async {
    if (_isHeld) return NotificationOutcome.held;
    final plan = _plan;
    final isWhole = plan != null && _isWhole;
    final gone = [...?plan?.where((entry) => _isDoseAlert(entry.request))];
    if (gone.isNotEmpty) {
      _plan = [
        for (final entry in plan!)
          if (!gone.contains(entry)) entry,
      ];
      _gone = [..._gone, ...gone];
      _lacksDoseAlerts = true;
    }
    if (isWhole) {
      if (gone.isEmpty) return NotificationOutcome.done;
      return await _run((isStopped) async {
        try {
          final pending = await _call(_system.pendingIds);
          if (isStopped()) return NotificationOutcome.held;
          final ids = {
            for (final entry in gone)
              if (pending.contains(entry.id)) entry.id!,
          };
          await _call(() => _system.cancel(ids), changes: true);
          // iOS answers before it has removed anything.
          final left = await _call(_system.pendingIds);
          if (isStopped()) return NotificationOutcome.held;
          if (left.any(ids.contains)) {
            throw const LocalNotificationsException();
          }
          return NotificationOutcome.done;
        } on Object {
          // One may still be there. This cancels everything first, also when
          // the list cannot be read.
          unawaited(_repair());
          rethrow;
        }
      });
    }
    // Before the rewrite, which stops a run that still writes the old plan.
    final cleared = _run((isStopped) async {
      await _clear(_plan, isStopped);
      return NotificationOutcome.done;
    });
    if (_plan != null) unawaited(_rewriteUntilDone());
    final outcome = await cleared;
    if (_plan == null && outcome == NotificationOutcome.failed) {
      _ended(outcome);
    }
    return outcome;
  }

  /// [cancelDoseAlerts] when nothing is known of what is pending: an earlier
  /// process left it, and it may be older than the last dose.
  Future<NotificationOutcome> cancelUnknown() async =>
      _plan == null ? await cancelDoseAlerts() : NotificationOutcome.done;

  /// Shows [request] now, whatever its time is.
  Future<NotificationOutcome> show(NotificationRequest request) =>
      _run((isStopped) async {
        if (!await _isAllowed()) return NotificationOutcome.notAllowed;
        final taken = {
          ...await _call(_system.pendingIds),
          ...await _call(_system.shownIds),
          ..._lateIds,
        };
        if (isStopped()) return NotificationOutcome.held;
        final notification = _notification(request, taken);
        // The one that had this id did not come: it is free.
        for (final entry in _plan ?? const <_Entry>[]) {
          if (entry.cancelledId == notification.id) entry.cancelledId = null;
        }
        _releaseGone(notification.id);
        await _call(
          () => _system.show(notification),
          changes: true,
          id: notification.id,
        );
        return NotificationOutcome.done;
      });

  /// Cancels everything, pending and shown, and forgets the plan.
  Future<NotificationOutcome> cancelAll() async {
    _plan = null;
    _gone = [];
    _revision++;
    _failedClears = 0;
    _ended(null);
    final outcome = await _run((_) async {
      await _call(_system.cancelAll, changes: true);
      return NotificationOutcome.done;
    });
    if (_plan == null && outcome == NotificationOutcome.failed) {
      _ended(outcome);
    }
    return outcome;
  }

  /// Reads the permission. Never asks.
  Future<NotificationPermission> permission() =>
      _permission(() => _call(_system.isAllowed));

  /// Asks for the permission, which the first activation of a reminder does
  /// (docs/SPEC.md, UC-09).
  Future<NotificationPermission> askPermission() =>
      _permission(() => _system.ask(channelName: _strings.notificationChannel));

  /// Opens the page of the app's notifications in the system settings, where
  /// the user can allow them again, and says whether it could.
  Future<bool> openAppNotificationSettings() async {
    try {
      return await _system.openAppNotificationSettings();
    } on LocalNotificationsException {
      return false;
    }
  }

  /// The [StopWork] of the wipe: forgets the plan, and completes once nothing
  /// is given to the system any more, and it has answered every call, also one
  /// that was given up. The wipe then cancels what is left.
  Future<void> stop() async {
    _plan = null;
    _gone = [];
    final stops = ++_stops;
    _retry?.cancel();
    _ended(null);
    await _last;
    while (_open.isNotEmpty) {
      await Future.wait([..._open]);
    }
    // The wipe cancels it, and the next journal has nothing old. After a wipe
    // that did not wait, this can be in the middle of newer work.
    if (!_isHeld || stops != _stops) return;
    _mayHoldOld = false;
    _failedClears = 0;
    _publish();
  }

  AppLocalizations get _strings => notificationStrings(
    ref.read(languagePreferenceSettingProvider).value?.value,
    ref.read(platformLocalesProvider),
  );

  /// Whether a reminder that is there may be shown.
  Future<bool> _isAllowed() =>
      _call(() => _system.isAllowed(channelName: _strings.notificationChannel));

  static bool _isDoseAlert(NotificationRequest request) =>
      request.planned.kind.isDoseAlert;

  bool get _isHeld => _work.isHeld || !ref.mounted;

  /// Whether a late call can still change what is pending or shown.
  bool get _isUncertain => _late.any((late) => late.changes);

  /// Whether the system has the whole plan, and nothing can change it.
  bool get _isWhole => _written == _revision && !_isUncertain;

  Iterable<int> get _lateIds => _late.map((late) => late.id).nonNulls;

  /// Keeps how the last plan ended, for the screens.
  void _ended(NotificationOutcome? outcome) {
    _outcome = outcome;
    _publish();
  }

  void _publish() {
    if (!ref.mounted) return;
    state = switch (_outcome) {
      null || NotificationOutcome.done || NotificationOutcome.notAllowed
          when _isUncertain =>
        NotificationOutcome.unknown,
      // Without a plan no other outcome tells of it. Not before the last try,
      // which mostly cancels it.
      null when _mayHoldOld && _failedClears >= _maxRepairs =>
        NotificationOutcome.failed,
      final outcome => outcome,
    };
  }

  /// Runs [call], and follows it until the system answers, also once it was
  /// given up. [changes] says whether it can change what is pending or shown,
  /// [id] and [entry] what it gives to the system.
  Future<T> _call<T>(
    Future<T> Function() call, {
    bool changes = false,
    int? id,
    _Entry? entry,
  }) async {
    final answered = Completer<void>();
    _open.add(answered.future);
    void close() {
      _open.remove(answered.future);
      answered.complete();
    }

    try {
      final result = await call();
      close();
      return result;
    } on LocalNotificationsUnanswered catch (error) {
      final late = _LateCall(id: id, entry: entry, changes: changes);
      _late.add(late);
      _publish();
      unawaited(
        error.answer.then((didIt) {
          close();
          _answered(late, didIt: didIt);
        }),
      );
      rethrow;
    } on Object {
      close();
      rethrow;
    }
  }

  /// Makes up for what [late] did after it was given up.
  void _answered(_LateCall late, {required bool didIt}) {
    _late.remove(late);
    if (!ref.mounted) return;
    if (late.entry case final entry?) {
      // If it is pending, the rewrite finds it there and writes it again; if
      // not, it was shown.
      if (didIt) {
        entry.id ??= late.id;
      } else if (entry.id == late.id) {
        entry.id = null;
      }
    }
    if (late.entry != null) {
      _mayHoldOld = true;
      _lateEntries++;
    }
    if (late.changes) _written = null;
    if (_mayHoldOld && !_isRepaired) {
      unawaited(_clearOld());
    } else if (_written != _revision) {
      unawaited(_repair());
    }
    _publish();
  }

  /// Whether a repair writes the plan again, which cancels everything first.
  bool get _isRepaired => _plan != null && _failedRepairs < _maxRepairs;

  /// Cancels what a late call may have set when nothing is written that would.
  /// A missing alert is safer than an old one.
  Future<void> _clearOld() async {
    if (_failedClears >= _maxRepairs) return;
    final outcome = await _run((isStopped) async {
      await _clear(_plan, isStopped);
      return NotificationOutcome.done;
    });
    if (outcome != NotificationOutcome.failed) return;
    _failedClears++;
    _publish();
    _tryAgain(() {
      if (_mayHoldOld && !_isRepaired) unawaited(_clearOld());
    });
  }

  /// Writes the plan again after a late answer or a refused removal.
  Future<void> _repair() async {
    if (_failedRepairs < _maxRepairs) await _rewriteUntilDone();
  }

  /// Writes the plan again because what a text may say has changed.
  void _changed() {
    _failedRepairs = 0;
    unawaited(_rewriteUntilDone());
  }

  /// [_rewrite], and again a little later when the system refuses it: nobody
  /// waits for its outcome, so nobody else would ask again.
  Future<void> _rewriteUntilDone() async {
    final written = _rewrite();
    final revision = _revision;
    if (await written != NotificationOutcome.failed) return;
    _failedRepairs++;
    // A newer one sees to itself.
    if (revision != _revision) return;
    _tryAgain(() => unawaited(_repair()));
  }

  /// Runs [again] after a while, unless a call that can change something is
  /// late then: its answer does. A late read may never be answered.
  void _tryAgain(void Function() again) {
    if (_isHeld) return;
    _retry?.cancel();
    _retry = Timer(_retryAfter, () {
      if (!_isHeld && !_isUncertain) again();
    });
  }

  static Future<NotificationPermission> _permission(
    Future<bool> Function() read,
  ) async {
    try {
      return await read()
          ? NotificationPermission.allowed
          : NotificationPermission.notAllowed;
    } on LocalNotificationsException {
      return NotificationPermission.unknown;
    }
  }

  /// Queues [body] after every earlier run. Nothing requested before or during
  /// a wipe is written after it: such a run does not start, and [body] asks
  /// before each write whether a wipe began meanwhile, since a call of the
  /// system can outlast the wipe.
  Future<NotificationOutcome> _run(
    Future<NotificationOutcome> Function(bool Function() isStopped) body,
  ) {
    final stops = _stops;
    final wasHeld = _isHeld;
    bool isStopped() => wasHeld || _isHeld || stops != _stops;
    final run = _last.then((_) async {
      if (isStopped()) return NotificationOutcome.held;
      try {
        final outcome = await body(isStopped);
        return switch (outcome) {
          NotificationOutcome.done || NotificationOutcome.notAllowed
              when _isUncertain =>
            NotificationOutcome.unknown,
          _ => outcome,
        };
      } on Object {
        // Never its text, which can name a substance; and a run that failed
        // must not stop the next ones.
        return NotificationOutcome.failed;
      }
    });
    _last = run;
    return run;
  }

  /// Cancels everything pending, listed or not. The entries of [plan] that were
  /// not shown yet are then to be written again.
  Future<void> _clear(List<_Entry>? plan, bool Function() isStopped) async {
    Set<int>? pending;
    try {
      pending = await _call(_system.pendingIds);
    } on Object {
      // Cancelled by their ids below.
    }
    if (isStopped()) return;
    _written = null;
    _forget(plan, pending ?? const {});
    await _cancelPending();
  }

  /// Cancels everything pending, also what a late call had set.
  Future<void> _cancelPending() async {
    final lateEntries = _lateEntries;
    await _call(_system.cancelPending, changes: true);
    // One set while the reply was on its way is still pending.
    if (lateEntries == _lateEntries) _mayHoldOld = false;
    _failedClears = 0;
    _publish();
  }

  /// Another notification takes [id], so what is on show with it proves nothing
  /// about one that had it.
  void _releaseGone(int id) => _gone = [
    for (final entry in _gone)
      if ((entry.id ?? entry.cancelledId) != id) entry,
  ];

  /// Has every entry of [plan] that was not shown yet written again: one that
  /// is [pending], and one whose time has not come, which a late call may have
  /// cancelled.
  void _forget(List<_Entry>? plan, Set<int> pending) {
    final now = ref.read(clockProvider).now();
    for (final entry in plan ?? const <_Entry>[]) {
      if (pending.contains(entry.id) || entry.request.planned.at.isAfter(now)) {
        entry
          ..cancelledId = entry.id ?? entry.cancelledId
          ..id = null;
      }
    }
  }

  /// Gives the plan in use to the system again, with the text of now.
  Future<NotificationOutcome> _rewrite() async {
    _retry?.cancel();
    final revision = ++_revision;
    final outcome = await _run((isStopped) => _write(revision, isStopped));
    if (outcome != NotificationOutcome.failed &&
        outcome != NotificationOutcome.superseded) {
      _failedRepairs = 0;
    }
    if (_plan != null && revision == _revision) _ended(outcome);
    return outcome;
  }

  Future<NotificationOutcome> _write(
    int revision,
    bool Function() isStopped,
  ) async {
    if (revision != _revision) return NotificationOutcome.superseded;
    final plan = _plan;
    // Before the first reading nothing is known: what is pending or on show
    // may be what the user wants, and a plan would replace it without names.
    if (!ref.read(substanceNamesDecidedProvider)) {
      if (_mayHoldOld) await _cancelPending();
      return plan == null
          ? NotificationOutcome.done
          : NotificationOutcome.waiting;
    }
    final Set<int> pending;
    try {
      pending = await _call(_system.pendingIds);
    } on Object {
      // The old plan and hidden names go all the same: they are cancelled by
      // their id.
      _forget(plan, const {});
      try {
        if (!ref.read(substanceNamesVisibleProvider)) {
          await _cancelTelling();
        }
      } finally {
        if (plan != null || _mayHoldOld) await _cancelPending();
      }
      rethrow;
    }
    _forget(plan, pending);
    try {
      if (!ref.read(substanceNamesVisibleProvider)) await _cancelTelling();
    } finally {
      // Also when names stay: an old alert must not. This run took the place
      // of the one that would have cancelled it.
      if (plan != null || _mayHoldOld) await _cancelPending();
    }
    if (plan == null) return NotificationOutcome.done;
    if (plan.isNotEmpty && !await _isAllowed()) {
      await _check(const [], isStopped);
      return NotificationOutcome.notAllowed;
    }
    final onShow = await _call(_system.shownIds);
    final now = ref.read(clockProvider).now();
    for (final entry in plan) {
      // Shown after what is pending was listed, and before it was cancelled.
      if (entry.id == null &&
          onShow.contains(entry.cancelledId) &&
          !entry.request.planned.at.isAfter(now)) {
        entry.id = entry.cancelledId;
      }
    }
    final taken = {...onShow, ..._lateIds};
    // The nearest first, so that a process killed here leaves those.
    for (final entry in plan) {
      if (isStopped()) return NotificationOutcome.held;
      if (revision != _revision) return NotificationOutcome.superseded;
      // An entry that kept its id was not pending any more: it was shown.
      if (entry.id != null) continue;
      final notification = _notification(entry.request, taken);
      final at = entry.request.planned.at;
      final isDue = !at.isAfter(ref.read(clockProvider).now());
      // One that had this id was shown: nothing is pending any more. Before the
      // call, which can set the new one and still fail or answer late: the old
      // one would then be taken for the one that is pending.
      for (final other in plan) {
        if (other.id == notification.id) other.id = _Entry.shownBefore;
        if (other.cancelledId == notification.id) other.cancelledId = null;
      }
      _releaseGone(notification.id);
      void given() => entry.id = notification.id;

      try {
        await _call(
          () => isDue
              ? _system.show(notification)
              : _system.schedule(notification, at),
          changes: true,
          id: notification.id,
          entry: entry,
        );
      } on LocalNotificationsUnanswered {
        // Not shown again by the next run, unless the late answer says that
        // it was not: twice would look like two alerts.
        if (isDue) given();
        rethrow;
      }
      given();
    }
    await _check(plan, isStopped);
    if (isStopped()) return NotificationOutcome.held;
    _written = revision;
    return NotificationOutcome.done;
  }

  /// Throws unless what is pending is what is still to come of [plan]: iOS
  /// answers a removal before it is done, so its answer proves nothing.
  Future<void> _check(List<_Entry> plan, bool Function() isStopped) async {
    final pending = await _call(_system.pendingIds);
    if (isStopped()) return;
    final now = ref.read(clockProvider).now();
    final given = {for (final entry in plan) entry.id};
    final isWhole = plan.every(
      (entry) =>
          pending.contains(entry.id) || !entry.request.planned.at.isAfter(now),
    );
    if (!isWhole || !given.containsAll(pending)) {
      throw const LocalNotificationsException();
    }
  }

  /// Cancels everything whose text is not the neutral one.
  Future<void> _cancelTelling() =>
      _call(() => _system.cancelFrom(_firstTellingId), changes: true);

  /// [request] with the text it may have now and an id that is not [taken],
  /// so that it never takes the place of one on show. Adds the id to them.
  LocalNotification _notification(NotificationRequest request, Set<int> taken) {
    final strings = _strings;
    final text = notificationText(
      request,
      strings,
      namesVisible: ref.read(substanceNamesVisibleProvider),
      use24Hours:
          WidgetsBinding.instance.platformDispatcher.alwaysUse24HourFormat,
    );
    final first = text.isNeutral ? 0 : _firstTellingId;
    final id = Iterable.generate(
      _firstTellingId,
      (n) => first + n,
    ).firstWhere((id) => !taken.contains(id), orElse: () => first);
    taken.add(id);
    final experience = request.planned.experienceId;
    return LocalNotification(
      id: id,
      title: text.title,
      body: text.body,
      channelName: strings.notificationChannel,
      // The id holds the time the experience was created, so it does not go
      // with a text that must tell nothing: a tap then only opens the app.
      link: !text.isNeutral && experience != null && isUuidV7(experience)
          ? ExperienceLink(experience)
          : null,
    );
  }
}
