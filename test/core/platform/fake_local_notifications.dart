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

  /// Whether a wipe cancelled everything, which deletes the Android channel.
  bool wiped = false;

  /// The name of the Android channel, or null while there is none.
  String? channel;

  /// Whether the user blocked the channel alone, which the system tells only
  /// while there is one.
  bool isChannelBlocked = false;

  /// The calls that fail and change nothing.
  final failing = <String>{};

  /// The calls that are answered as done and change nothing, as iOS answers a
  /// removal before it has removed anything.
  final ignoring = <String>{};

  /// Called at the start of each call, with its name: a test makes it wait,
  /// or changes something meanwhile. A call that waits longer than
  /// [LocalNotifications.answerLimit] is given up, and still has its effect
  /// when the wait ends.
  Future<void>? Function(String call)? onCall;

  /// As [onCall], but once the call has had its effect.
  Future<void>? Function(String call)? onAnswer;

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

  Future<T> _called<T>(String call, T Function() effect) async {
    calls.add(call);
    await onCall?.call(call);
    if (failing.contains(call)) throw const LocalNotificationsException();
    if (ignoring.contains(call)) return null as T;
    final result = effect();
    await onAnswer?.call(call);
    return result;
  }

  Future<T> _limited<T>(String call, T Function() effect) =>
      answeredInTime(_called(call, effect));

  @override
  Future<bool> isAllowed({String? channelName}) =>
      _limited('isAllowed', () => _isAllowed(channelName));

  @override
  Future<bool> ask({String? channelName}) =>
      _called('ask', () => _isAllowed(channelName));

  bool _isAllowed(String? channelName) {
    if (!allowed) return false;
    channel = channelName ?? channel;
    return channel == null || !isChannelBlocked;
  }

  @override
  Future<bool> openAppNotificationSettings() =>
      _called('openAppNotificationSettings', () => opensSettings);

  @override
  Future<void> show(LocalNotification notification) =>
      _limited('show', () => shown[notification.id] = notification);

  @override
  Future<void> schedule(LocalNotification notification, DateTime at) =>
      _limited('schedule', () {
        unlisted.remove(notification.id);
        pending[notification.id] = (notification, at);
      });

  @override
  Future<Set<int>> pendingIds() =>
      _limited('pendingIds', () => pending.keys.toSet());

  @override
  Future<Set<int>> shownIds() => _limited('shownIds', () => shown.keys.toSet());

  @override
  Future<void> cancel(Set<int> ids) => _limited('cancel', () {
    ids
      ..forEach(pending.remove)
      ..forEach(shown.remove);
  });

  @override
  Future<void> cancelFrom(int first) => _limited('cancelFrom', () {
    for (final held in [pending, unlisted, shown]) {
      held.removeWhere((id, _) => id >= first);
    }
  });

  @override
  Future<void> cancelPending() => _limited('cancelPending', () {
    pending.clear();
    unlisted.clear();
  });

  @override
  Future<void> cancelAll({bool forWipe = false}) => _limited('cancelAll', () {
    if (forWipe) {
      wiped = true;
      channel = null;
    }
    pending.clear();
    unlisted.clear();
    shown.clear();
  });

  /// Called with the link of a tap, once the app listens.
  void Function(String link)? onTap;

  /// The link of the notification whose tap started the app.
  String? launchLink;

  @override
  Future<void> listenForTaps(void Function(String link) onTap) =>
      _limited('listenForTaps', () {
        this.onTap = onTap;
        if (launchLink case final link?) onTap(link);
      });
}
