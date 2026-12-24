// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/core/platform/local_notifications.dart';

/// The system's notifications, in memory. It outlives the gateway and the
/// ports of one run, as the system outlives a process.
final class FakeLocalNotifications implements LocalNotifications {
  /// Those that wait, by id, with their time.
  final pending = <int, (LocalNotification, DateTime)>{};

  /// Alarms the plugin set and never listed, because the process was killed in
  /// between. Only [cancelPending], [cancelFrom] and [cancelAll] find them.
  final unlisted = <int, (LocalNotification, DateTime)>{};

  /// Those on show, by id.
  final shown = <int, LocalNotification>{};

  /// The name of each call, in order.
  final calls = <String>[];

  /// What the user allows.
  bool allowed = true;

  /// The calls that fail and change nothing.
  final failing = <String>{};

  /// Called at the start of each call, with its name: a test makes it wait,
  /// or changes something meanwhile.
  Future<void>? Function(String call)? onCall;

  /// Whether the settings of the system can be opened.
  bool opensSettings = true;

  /// Every text the system holds.
  Iterable<String> get texts => [
    for (final (notification, _) in pending.values) notification.body,
    for (final (notification, _) in unlisted.values) notification.body,
    for (final notification in shown.values) notification.body,
  ];

  /// The process ended after the alarm of [id] was set, before it was listed.
  void unlist(int id) => unlisted[id] = pending.remove(id)!;

  /// The time of [id] comes.
  void deliver(int id) => shown[id] = pending.remove(id)!.$1;

  Future<void> _called(String call) async {
    calls.add(call);
    await onCall?.call(call);
    if (failing.contains(call)) throw const LocalNotificationsException();
  }

  @override
  Future<bool> isAllowed() async {
    await _called('isAllowed');
    return allowed;
  }

  @override
  Future<bool> ask() async {
    await _called('ask');
    return allowed;
  }

  @override
  Future<bool> openAppNotificationSettings() async {
    await _called('openAppNotificationSettings');
    return opensSettings;
  }

  @override
  Future<void> show(LocalNotification notification) async {
    await _called('show');
    shown[notification.id] = notification;
  }

  @override
  Future<void> schedule(LocalNotification notification, DateTime at) async {
    await _called('schedule');
    unlisted.remove(notification.id);
    pending[notification.id] = (notification, at);
  }

  @override
  Future<Set<int>> pendingIds() async {
    await _called('pendingIds');
    return pending.keys.toSet();
  }

  @override
  Future<Set<int>> shownIds() async {
    await _called('shownIds');
    return shown.keys.toSet();
  }

  @override
  Future<void> cancel(Set<int> ids) async {
    await _called('cancel');
    ids
      ..forEach(pending.remove)
      ..forEach(shown.remove);
  }

  @override
  Future<void> cancelFrom(int first) async {
    await _called('cancelFrom');
    for (final held in [pending, unlisted, shown]) {
      held.removeWhere((id, _) => id >= first);
    }
  }

  @override
  Future<void> cancelPending() async {
    await _called('cancelPending');
    pending.clear();
    unlisted.clear();
  }

  @override
  Future<void> cancelAll() async {
    await _called('cancelAll');
    pending.clear();
    unlisted.clear();
    shown.clear();
  }

  /// Called with the link of a tap, once the app listens.
  void Function(String link)? onTap;

  /// The link of the notification whose tap started the app.
  String? launchLink;

  @override
  Future<void> listenForTaps(void Function(String link) onTap) async {
    await _called('listenForTaps');
    this.onTap = onTap;
    if (launchLink case final link?) onTap(link);
  }
}
