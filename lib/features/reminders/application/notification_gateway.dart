// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/domain/app_link.dart';
import 'package:zadrya/core/domain/uuid_v7_text.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/platform_locales.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/reminders/application/notification_text.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';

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
  /// and nothing is pending.
  notAllowed,

  /// All data is being wiped, so nothing is given to the system.
  held,

  /// The system refused. A part of the plan may be pending, the nearest first.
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
}

/// The only way from a plan to the system's notifications, and back
/// (docs/adr/0055-notification-delivery.md).
///
/// Its runs never overlap, and the last plan wins: a run that is no longer
/// the last one stops before its next notification. It follows the setting
/// that hides names: once they are hidden, nothing pending or shown holds
/// one. `ReminderScheduler` gives it a plan each time the launch becomes
/// ready: until then nothing is written or removed.
@Riverpod(keepAlive: true)
class NotificationGateway extends _$NotificationGateway {
  late LocalNotifications _system;
  late WorkInFlight _work;

  Future<void> _last = Future.value();
  List<_Entry>? _plan;
  int _revision = 0;

  /// The [_revision] whose plan the system has whole.
  int? _written;

  /// Whether [cancelRedose] took alerts out of [_plan] since [replace].
  bool _lacksRedose = false;
  int _stops = 0;

  @override
  void build() {
    _system = ref.watch(localNotificationsProvider);
    _work = ref.watch(workInFlightProvider);
    ref.onDispose(_work.register(stop));
    // Not `ref.listen`: Riverpod pauses it while nothing listens to this
    // notifier, and names would then stay on show after they were hidden.
    final container = ref.container;
    for (final subscription in [
      // First: the two after it pause it each time they rebuild, and when a
      // read fails and nothing else listens, it is read again without a pause.
      container.listen(hideSubstanceNamesSettingProvider, (_, _) {}),
      container.listen(substanceNamesVisibleProvider, (_, _) => _rewrite()),
      container.listen(substanceNamesDecidedProvider, (_, _) => _rewrite()),
      container.listen(languagePreferenceSettingProvider, (_, _) => _rewrite()),
      container.listen(platformLocalesProvider, (_, _) => _rewrite()),
    ]) {
      ref.onDispose(subscription.close);
    }
    // What an earlier process may have left when it ended before it removed
    // the names.
    unawaited(Future.microtask(_rewrite));
  }

  /// Replaces everything pending with [requests]. Those whose time has come
  /// are shown at once, also when a newer plan follows.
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
    _plan = [
      for (final request in later.take(maxPendingNotifications))
        _Entry(request),
    ];
    _lacksRedose = false;
    final outcomes = await Future.wait([...due.map(show), _rewrite()]);
    return outcomes.firstWhere(
      (outcome) => outcome != NotificationOutcome.done,
      orElse: () => NotificationOutcome.done,
    );
  }

  /// Whether the system has a plan that [requests] would not improve: what is
  /// still to come is the same, or [requests] only adds later ones while half
  /// of the places are still taken. Replacing it would lose a notification
  /// that is due and that the system has not shown yet.
  bool holds(List<NotificationRequest> requests) {
    final plan = _plan;
    if (plan == null || _written != _revision) return false;
    // Those that were cancelled must be written again.
    if (_lacksRedose && requests.any(_isRedose)) return false;
    final now = ref.read(clockProvider).now();
    final left = [
      for (final entry in plan)
        if (entry.request.planned.at.isAfter(now)) entry.request,
    ];
    return listEquals(left, requests.take(left.length).toList()) &&
        (left.length == requests.length ||
            left.length >= maxPendingNotifications ~/ 2);
  }

  /// Cancels every pending redose alert, a late one too, and takes them out
  /// of the plan, before a new one is made: a dose may have moved them, and a
  /// missing alert is safer than an early one. What is on show stays.
  ///
  /// When what is pending is not known to be the plan, everything pending goes,
  /// since an id does not tell the kind. The rest of a plan is then written
  /// again; one of an earlier process is not known, so the next plan does it.
  Future<NotificationOutcome> cancelRedose() async {
    if (_isHeld) return NotificationOutcome.held;
    final plan = _plan;
    final isWhole = plan != null && _written == _revision;
    final gone = [...?plan?.where((entry) => _isRedose(entry.request))];
    if (gone.isNotEmpty) {
      _plan = [
        for (final entry in plan!)
          if (!gone.contains(entry)) entry,
      ];
      _lacksRedose = true;
    }
    if (isWhole) {
      if (gone.isEmpty) return NotificationOutcome.done;
      return await _run((isStopped) async {
        try {
          final pending = await _system.pendingIds();
          if (isStopped()) return NotificationOutcome.held;
          await _system.cancel({
            for (final entry in gone)
              if (pending.contains(entry.id)) entry.id!,
          });
          return NotificationOutcome.done;
        } on Object {
          // One may still be there. This cancels everything first, also when
          // the list cannot be read.
          unawaited(_rewrite());
          rethrow;
        }
      });
    }
    // Before the rewrite, which stops a run that still writes the old plan.
    final cleared = _run((isStopped) async {
      await _clear(_plan, isStopped);
      return NotificationOutcome.done;
    });
    if (_plan != null) unawaited(_rewrite());
    return await cleared;
  }

  /// [cancelRedose] when nothing is known of what is pending: an earlier
  /// process left it, and it may be older than the last dose.
  Future<NotificationOutcome> cancelUnknown() async =>
      _plan == null ? await cancelRedose() : NotificationOutcome.done;

  /// Shows [request] now, whatever its time is.
  Future<NotificationOutcome> show(NotificationRequest request) => _run((
    isStopped,
  ) async {
    if (!await _system.isAllowed()) return NotificationOutcome.notAllowed;
    final taken = {...await _system.pendingIds(), ...await _system.shownIds()};
    if (isStopped()) return NotificationOutcome.held;
    await _system.show(_notification(request, taken));
    return NotificationOutcome.done;
  });

  /// Cancels everything, pending and shown, and forgets the plan.
  Future<NotificationOutcome> cancelAll() {
    _plan = null;
    _revision++;
    return _run((_) async {
      await _system.cancelAll();
      return NotificationOutcome.done;
    });
  }

  /// Reads the permission. Never asks.
  Future<NotificationPermission> permission() => _permission(_system.isAllowed);

  /// Asks for the permission, which the first activation of a reminder does
  /// (docs/SPEC.md, UC-09).
  Future<NotificationPermission> askPermission() => _permission(_system.ask);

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
  /// is given to the system any more. The wipe then cancels what is left.
  Future<void> stop() {
    _plan = null;
    _stops++;
    return _last;
  }

  static bool _isRedose(NotificationRequest request) =>
      request.planned.kind == ReminderKind.redose;

  bool get _isHeld => _work.isHeld || !ref.mounted;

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
        return await body(isStopped);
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
      pending = await _system.pendingIds();
    } on Object {
      // Cancelled by their ids below.
    }
    if (isStopped()) return;
    _written = null;
    final now = ref.read(clockProvider).now();
    for (final entry in plan ?? const <_Entry>[]) {
      if (pending?.contains(entry.id) ??
          entry.request.planned.at.isAfter(now)) {
        entry.id = null;
      }
    }
    await _system.cancelPending();
  }

  /// Gives the plan in use to the system again, with the text of now.
  Future<NotificationOutcome> _rewrite() {
    final revision = ++_revision;
    return _run((isStopped) => _write(revision, isStopped));
  }

  Future<NotificationOutcome> _write(
    int revision,
    bool Function() isStopped,
  ) async {
    final plan = _plan;
    // Before the first reading nothing is known: what is pending or on show
    // may be what the user wants, and a plan would replace it without names.
    if (!ref.read(substanceNamesDecidedProvider)) {
      return plan == null
          ? NotificationOutcome.done
          : NotificationOutcome.waiting;
    }
    final Set<int> pending;
    try {
      pending = await _system.pendingIds();
    } on Object {
      // The old plan and hidden names go all the same: they are cancelled by
      // their id. An entry whose time has not come was not shown, so the next
      // run writes it.
      final now = ref.read(clockProvider).now();
      for (final entry in plan ?? const <_Entry>[]) {
        if (entry.request.planned.at.isAfter(now)) entry.id = null;
      }
      try {
        if (!ref.read(substanceNamesVisibleProvider)) {
          await _system.cancelFrom(_firstTellingId);
        }
      } finally {
        if (plan != null) await _system.cancelPending();
      }
      rethrow;
    }
    for (final entry in plan ?? const <_Entry>[]) {
      if (pending.contains(entry.id)) entry.id = null;
    }
    if (!ref.read(substanceNamesVisibleProvider)) {
      await _system.cancelFrom(_firstTellingId);
    }
    if (plan == null) return NotificationOutcome.done;
    await _system.cancelPending();
    if (plan.isNotEmpty && !await _system.isAllowed()) {
      return NotificationOutcome.notAllowed;
    }
    final taken = await _system.shownIds();
    // The nearest first, so that a process killed here leaves those.
    for (final entry in plan) {
      if (isStopped()) return NotificationOutcome.held;
      if (revision != _revision) return NotificationOutcome.superseded;
      // An entry that kept its id was not pending any more: it was shown.
      if (entry.id != null) continue;
      final notification = _notification(entry.request, taken);
      final at = entry.request.planned.at;
      if (at.isAfter(ref.read(clockProvider).now())) {
        await _system.schedule(notification, at);
      } else {
        await _system.show(notification);
      }
      for (final other in plan) {
        if (other.id == notification.id) other.id = _Entry.shownBefore;
      }
      entry.id = notification.id;
    }
    if (isStopped()) return NotificationOutcome.held;
    _written = revision;
    return NotificationOutcome.done;
  }

  /// [request] with the text it may have now and an id that is not [taken],
  /// so that it never takes the place of one on show. Adds the id to them.
  LocalNotification _notification(NotificationRequest request, Set<int> taken) {
    final strings = notificationStrings(
      ref.read(languagePreferenceSettingProvider).value?.value,
      ref.read(platformLocalesProvider),
    );
    final text = notificationText(
      request,
      strings,
      namesVisible: ref.read(substanceNamesVisibleProvider),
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
