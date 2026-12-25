// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/app_link.dart';

part 'local_notifications.g.dart';

/// The system did not do what [LocalNotifications] asked.
///
/// It carries nothing of the platform error, which can hold the text of a
/// notification.
final class LocalNotificationsException implements Exception {
  /// Creates the failure.
  const new();

  @override
  String toString() => 'LocalNotificationsException()';
}

/// The system did not answer within [LocalNotifications.answerLimit]. What was
/// asked can still happen.
final class LocalNotificationsUnanswered extends LocalNotificationsException {
  /// Creates the failure of a call that ends with [answer].
  const new(this.answer);

  /// Completes when the system answers after all, and says whether it did what
  /// was asked. Never completes with an error.
  final Future<bool> answer;
}

/// [call], or a [LocalNotificationsUnanswered] once it takes longer than
/// [LocalNotifications.answerLimit].
Future<T> answeredInTime<T>(Future<T> call) {
  final answer = call.then((_) => true, onError: (_) => false);
  return call.timeout(
    LocalNotifications.answerLimit,
    onTimeout: () => throw LocalNotificationsUnanswered(answer),
  );
}

/// A notification as the system shows it.
@immutable
final class LocalNotification {
  /// Creates the notification.
  const new({
    required this.id,
    required this.title,
    required this.body,
    required this.channelName,
    this.link,
  });

  /// Its id, from 0 to [LocalNotifications.idCount] - 1. One with the id of
  /// another takes its place.
  final int id;

  /// Its title.
  final String title;

  /// Its text.
  final String body;

  /// The name of its Android channel, which the system settings show.
  final String channelName;

  /// What a tap opens. Only a link can go with a notification, so nothing
  /// else can end up in what the system keeps (ADR 0056).
  final AppLink? link;
}

/// The notifications the system keeps for the app, pending and shown
/// (docs/adr/0055-notification-delivery.md).
///
/// Every operation throws only a [LocalNotificationsException], and all but
/// [openAppNotificationSettings] a [LocalNotificationsUnanswered] when the
/// system does not answer one of its calls. [ask] waits for the user as long as
/// that takes. Such an operation asks
/// nothing more of the system, except that a removal still cancels by id.
abstract interface class LocalNotifications {
  /// How many ids there are. The Android handler cancels the alarm of each.
  static const idCount = 256;

  /// The first id of those whose text is not the neutral one (ADR 0055, "What a
  /// notification says").
  static const int firstTellingId = idCount ~/ 2;

  /// How long the system has to answer one call (ADR 0055, "A call that is not
  /// answered").
  static const answerLimit = Duration(seconds: 5);

  /// Whether the user lets the app show notifications, those of its Android
  /// channel included. Never asks.
  ///
  /// With [channelName], for whoever has a reminder to give, it makes that
  /// channel first when the app may show notifications: Android tells that the
  /// user blocked it only while it is there, and a wipe deletes it.
  Future<bool> isAllowed({String? channelName});

  /// Asks the user, when the system still lets the app ask, and says whether
  /// notifications are allowed. [channelName] is that of [isAllowed].
  Future<bool> ask({String? channelName});

  /// Opens the page of the app's notifications in the system settings, or the
  /// page of the app, and says whether it could.
  Future<bool> openAppNotificationSettings();

  /// Shows [notification] now.
  Future<void> show(LocalNotification notification);

  /// Shows [notification] at [at] or later, never earlier.
  Future<void> schedule(LocalNotification notification, DateTime at);

  /// The ids of those that wait for their time.
  Future<Set<int>> pendingIds();

  /// The ids of those on show.
  Future<Set<int>> shownIds();

  /// Cancels those with one of [ids], pending or shown.
  Future<void> cancel(Set<int> ids);

  /// Cancels every one with the id [first] or a higher one, pending or shown,
  /// also one that [pendingIds] misses: the plugin sets an alarm before it
  /// lists it, so a process that ended in between left one. Only for hidden
  /// names: on Android it also removes them from the notification history, and
  /// with them, if there may be any, all that is on show or snoozed.
  Future<void> cancelFrom(int first);

  /// Cancels every one that waits for its time, also one that [pendingIds]
  /// misses.
  Future<void> cancelPending();

  /// Cancels every one, pending and shown, and leaves none of their text in
  /// the app's files. The wipe runs it too (ADR 0043). The live display is
  /// none of them (ADR 0064).
  ///
  /// [forWipe], which only the wipe is (ADR 0043), also deletes the Android
  /// channel, and with it the notification history and all that is snoozed.
  Future<void> cancelAll({bool forWipe = false});

  /// Calls [onTap] with the text of the link of each notification the user
  /// taps from now on, and of the one whose tap started the app. One without
  /// a link calls nothing. It never asks for the permission.
  Future<void> listenForTaps(void Function(String link) onTap);
}

/// The implementation over flutter_local_notifications and, for what the
/// plugin leaves on Android, `NotificationDataHandler.kt`.
final class PluginLocalNotifications implements LocalNotifications {
  /// Creates the implementation.
  new();

  /// The name of the platform channel, shared with the native handler.
  static const channelName = 'io.github.zadrya.app/notification_data';

  /// The drawable of the small icon, kept by `res/raw/keep.xml`.
  static const iconName = 'ic_notification';

  static const _channel = MethodChannel(channelName);

  /// The Android channel of every notification.
  static const _reminders = 'reminders';

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  void Function(String link)? _onTap;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> isAllowed({String? channelName}) => _guard(
    () async => switch (defaultTargetPlatform) {
      TargetPlatform.android => await _isChannelAllowed(
        await answeredInTime(_android!.areNotificationsEnabled()),
        channelName,
      ),
      _ => (await answeredInTime(_ios!.checkPermissions()))?.isEnabled,
    },
  ).then((allowed) => allowed ?? false);

  @override
  Future<bool> ask({String? channelName}) => _guard(
    () async => switch (defaultTargetPlatform) {
      TargetPlatform.android => await _isChannelAllowed(
        await _android!.requestNotificationsPermission(),
        channelName,
      ),
      _ => await _ios!.requestPermissions(alert: true, sound: true),
    },
  ).then((allowed) => allowed ?? false);

  /// Whether the channel shows anything, when the app [isAllowed] to. The user
  /// can block it alone in the system settings, which a missing one does not
  /// tell: one with a [name] is made first.
  Future<bool> _isChannelAllowed(bool? isAllowed, String? name) async {
    if (isAllowed != true) return false;
    if (name != null) await _makeChannel(name);
    final channels = await answeredInTime(_android!.getNotificationChannels());
    return !channels!.any(
      (channel) =>
          channel.id == _reminders && channel.importance == Importance.none,
    );
  }

  @override
  Future<bool> openAppNotificationSettings() =>
      _guard(_plugin.openAppNotificationSettings)
          .then((opened) => opened ?? false);

  @override
  Future<void> show(LocalNotification notification) => _guard(() async {
    await _initialized();
    await _prepare(notification);
    await _show(notification);
  });

  @override
  Future<void> schedule(LocalNotification notification, DateTime at) =>
      _guard(() async {
        await _initialized();
        await _prepare(notification);
        final time = _wholeSecond(at);
        if (!time.isAfter(DateTime.now())) return await _show(notification);
        await answeredInTime(
          _plugin.zonedSchedule(
            id: notification.id,
            title: notification.title,
            body: notification.body,
            scheduledDate: tz.TZDateTime.from(time, tz.UTC),
            notificationDetails: _details(notification),
            // The owner allows no exact alarm: late, never early (ADR 0054).
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: notification.link?.text,
          ),
        );
      });

  @override
  Future<Set<int>> pendingIds() => _guard(
    () async => {
      for (final request in await answeredInTime(
        _plugin.pendingNotificationRequests(),
      ))
        request.id,
    },
  );

  @override
  Future<Set<int>> shownIds() => _guard(
    () async => {
      for (final shown in await answeredInTime(
        _plugin.getActiveNotifications(),
      ))
        // Another is the live display.
        if (shown.id case final id? when id < LocalNotifications.idCount) id,
    },
  );

  @override
  Future<void> cancel(Set<int> ids) => _guard(() async {
    for (final id in ids) {
      await answeredInTime(_plugin.cancel(id: id));
    }
  });

  @override
  Future<void> cancelFrom(int first) => _inBoth(
    // For the list of the plugin: Android would set its alarms again after a
    // restart.
    () async {
      for (final id in {...await pendingIds(), ...await shownIds()}) {
        if (id >= first) await answeredInTime(_plugin.cancel(id: id));
      }
    },
    () => _native('cancelFrom', first),
  );

  @override
  Future<void> cancelPending() => _inBoth(
    () => answeredInTime(_plugin.cancelAllPendingNotifications()),
    () => _native('cancelAlarms', 0),
  );

  /// Runs [plugin], then [handler] even if the plugin failed or did not
  /// answer, since the handler needs no list. Either failure is one.
  static Future<void> _inBoth(
    Future<void> Function() plugin,
    Future<void> Function() handler,
  ) async {
    final late = <Future<bool>>[];
    var failed = false;
    for (final part in [plugin, handler]) {
      try {
        await _guard(part);
      } on LocalNotificationsUnanswered catch (error) {
        late.add(error.answer);
      } on LocalNotificationsException {
        failed = true;
      }
    }
    if (late.isNotEmpty) {
      throw LocalNotificationsUnanswered(
        Future.wait(late).then((all) => !failed && all.every((did) => did)),
      );
    }
    if (failed) throw const LocalNotificationsException();
  }

  /// Runs [method] of the Android handler on the ids from [first]. It answers
  /// how many alarms it found; anything else means that one may be left. iOS
  /// needs no such call: its own list is all there is.
  Future<void> _native(String method, int first) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final found = await _guard(
      () => answeredInTime(_channel.invokeMethod<Object?>(method, first)),
    );
    if (found is! int) throw const LocalNotificationsException();
  }

  @override
  Future<void> cancelAll({bool forWipe = false}) => _inBoth(
    () async {
      if (defaultTargetPlatform != TargetPlatform.android) {
        return await answeredInTime(_plugin.cancelAll());
      }
      // The plugin's own cancelAll would take the live display with it.
      await answeredInTime(_plugin.cancelAllPendingNotifications());
      for (final id in await shownIds()) {
        await answeredInTime(_plugin.cancel(id: id));
      }
    },
    () async {
      if (defaultTargetPlatform != TargetPlatform.android) return;
      final gone = await _guard(
        () => answeredInTime(_channel.invokeMethod<Object?>('clear', forWipe)),
      );
      if (gone != true) throw const LocalNotificationsException();
    },
  );

  @override
  Future<void> listenForTaps(void Function(String link) onTap) =>
      _guard(() async {
        _onTap = onTap;
        // First, since iOS keeps a tap for the question below only until the
        // plugin is initialized, and gives the later ones to the callback.
        await _initialized();
        final launch = await answeredInTime(
          _plugin.getNotificationAppLaunchDetails(),
        );
        if (launch != null && launch.didNotificationLaunchApp) {
          _tapped(launch.notificationResponse);
        }
      });

  void _tapped(NotificationResponse? response) {
    final link = response?.payload;
    if (link != null && link.isNotEmpty) _onTap?.call(link);
  }

  /// Makes the Android channel, or gives the one that is there its present
  /// name. The choices of the user stay, also for one that was deleted.
  Future<void> _makeChannel(String name) => answeredInTime(
    _android!.createNotificationChannel(
      AndroidNotificationChannel(_reminders, name),
    ),
  );

  /// Makes the Android channel. Android drops a notification without one and
  /// does not say so, while an error of this call is a failure.
  ///
  /// Then notes, for one that is not neutral, that a name may be in the channel
  /// from now on.
  Future<void> _prepare(LocalNotification notification) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _makeChannel(notification.channelName);
      if (notification.id < LocalNotifications.firstTellingId) return;
      final isNoted = await answeredInTime(
        _channel.invokeMethod<Object?>('willName'),
      );
      if (isNoted != true) throw const LocalNotificationsException();
    } on LocalNotificationsUnanswered catch (error) {
      // Its late answer does not show the notification.
      throw LocalNotificationsUnanswered(error.answer.then((_) => false));
    }
  }

  Future<void> _show(LocalNotification notification) => answeredInTime(
    _plugin.show(
      id: notification.id,
      title: notification.title,
      body: notification.body,
      notificationDetails: _details(notification),
      payload: notification.link?.text,
    ),
  );

  static NotificationDetails _details(
    LocalNotification notification,
  ) => NotificationDetails(
    android: AndroidNotificationDetails(
      _reminders,
      notification.channelName,
      icon: iconName,
      visibility: NotificationVisibility.private,
      // Without it Android cuts a text after its first line.
      styleInformation: BigTextStyleInformation(notification.body),
      // With the default channelAction the plugin makes a missing channel
      // when a scheduled one comes. The name of one that is there follows the
      // language in _prepare, and the system keeps the rest as the user left
      // it.
    ),
    iOS: const DarwinNotificationDetails(presentBadge: false),
  );

  /// The plugin's defaults ask for the permission on iOS while it is
  /// initialized: only [ask] does. One that fails or does not answer is asked
  /// again the next time, and a late answer says that the operation that waited
  /// for it did nothing.
  Future<void> _initialized() async {
    final ready = _ready ??= answeredInTime(
      _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(iconName),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
            defaultPresentBadge: false,
          ),
        ),
        onDidReceiveNotificationResponse: _tapped,
      ),
    );
    try {
      await ready;
    } on Object catch (error) {
      if (identical(_ready, ready)) _ready = null;
      if (error is! LocalNotificationsUnanswered) rethrow;
      throw LocalNotificationsUnanswered(error.answer.then((_) => false));
    }
  }

  /// [at], or the next whole second: both systems drop the rest, which would
  /// be early.
  static DateTime _wholeSecond(DateTime at) {
    const second = Duration.microsecondsPerSecond;
    return DateTime.fromMicrosecondsSinceEpoch(
      (at.microsecondsSinceEpoch / second).ceil() * second,
      isUtc: true,
    );
  }

  /// Runs [call]; any error of it becomes the typed one, without its text.
  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on LocalNotificationsUnanswered {
      rethrow;
    } on Object {
      throw const LocalNotificationsException();
    }
  }
}

/// The app's [LocalNotifications]; tests override it.
@Riverpod(keepAlive: true)
LocalNotifications localNotifications(Ref ref) => PluginLocalNotifications();
