// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/domain/app_link.dart';
import 'package:zadrya/core/platform/local_notifications.dart';

/// What the app sends to flutter_local_notifications and to its own handler
/// (docs/adr/0055-notification-delivery.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
  const own = MethodChannel(PluginLocalNotifications.channelName);
  final calls = <MethodCall>[];
  late Map<String, Object? Function()> answers;
  late LocalNotifications system;

  setUp(() {
    calls.clear();
    answers = {
      'initialize': () => true,
      'areNotificationsEnabled': () => true,
      'requestNotificationsPermission': () => false,
      'pendingNotificationRequests': () => [
        {'id': 3, 'title': 't', 'body': 'b', 'payload': ''},
      ],
      'getActiveNotifications': () => [
        {'id': 5, 'title': 't', 'body': 'b'},
      ],
      'clear': () => true,
      'cancelAlarms': () => 0,
      'cancelFrom': () => 0,
    };
    for (final channel in [plugin, own]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return answers[call.method]?.call();
      });
    }
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    system = PluginLocalNotifications();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    for (final channel in [plugin, own]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  const notification = LocalNotification(
    id: 1,
    title: 'Reminder',
    body: 'text',
    channelName: 'Reminders',
    link: LogIngestionLink(),
  );

  Map<Object?, Object?> sent(String method) =>
      calls.singleWhere((call) => call.method == method).arguments
          as Map<Object?, Object?>;

  /// The Java file [name] of the pinned plugin.
  File pluginSource(String name) {
    final config = File('.dart_tool/package_config.json').absolute;
    final packages =
        (jsonDecode(config.readAsStringSync())
                as Map<String, Object?>)['packages']!
            as List<Object?>;
    final root =
        packages.cast<Map<String, Object?>>().singleWhere(
              (package) => package['name'] == 'flutter_local_notifications',
            )['rootUri']!
            as String;
    return File.fromUri(
      config.uri
          .resolve(root.endsWith('/') ? root : '$root/')
          .resolve(
            'android/src/main/java/com/dexterous/flutterlocalnotifications/'
            '$name',
          ),
    );
  }

  test('schedules without an exact alarm, at a whole second that is never '
      'earlier', () async {
    final second = DateTime.utc(DateTime.now().year + 1, 3, 4, 5, 6, 7);
    await system.schedule(
      notification,
      second.add(const Duration(microseconds: 1)),
    );

    final arguments = sent('zonedSchedule');
    expect(arguments['timeZoneName'], 'Etc/UTC');
    expect(arguments['scheduledDateTime'], '${second.year}-03-04T05:06:08');
    final android = arguments['platformSpecifics']! as Map<Object?, Object?>;
    expect(
      android['scheduleMode'],
      AndroidScheduleMode.inexactAllowWhileIdle.name,
    );
  });

  test('a time that has passed is shown at once', () async {
    await system.schedule(notification, DateTime.utc(2020));
    expect(calls.map((call) => call.method), ['initialize', 'show']);
  });

  test('is private on the Lock Screen, with its own icon and only a link as '
      'the payload', () async {
    await system.show(notification);

    final arguments = sent('show');
    expect(arguments['payload'], 'log-ingestion');
    final android = arguments['platformSpecifics']! as Map<Object?, Object?>;
    expect(android['visibility'], NotificationVisibility.private.index);
    expect(android['icon'], 'ic_notification');
    expect(android['channelName'], 'Reminders');
    expect(android['ticker'], isNull);
  });

  test('initializes once, and again after a failure', () async {
    answers['initialize'] = () => throw PlatformException(code: 'x');
    await expectLater(
      system.show(notification),
      throwsA(isA<LocalNotificationsException>()),
    );
    answers['initialize'] = () => true;
    await system.show(notification);
    await system.show(notification);
    expect(calls.where((call) => call.method == 'initialize'), hasLength(2));
  });

  group('a tap', () {
    late List<String> opened;

    setUp(() => opened = []);

    Map<String, Object?> response(String? payload) => {
      'notificationId': 1,
      'notificationResponseType': 0,
      'payload': payload,
    };
    Future<void> tap(String? payload) => messenger.handlePlatformMessage(
      plugin.name,
      plugin.codec.encodeMethodCall(
        MethodCall('didReceiveNotificationResponse', response(payload)),
      ),
      (_) {},
    );

    test(
      'gives its link while the app runs, and nothing without one',
      () async {
        await system.listenForTaps(opened.add);
        await tap('log-ingestion');
        await tap('');
        await tap(null);
        expect(opened, ['log-ingestion']);
        expect(
          calls.map((call) => call.method),
          isNot(contains('requestNotificationsPermission')),
        );
      },
    );

    test('that comes after a notification was shown is given too', () async {
      await system.show(notification);
      await system.listenForTaps(opened.add);
      await tap('log-ingestion');
      expect(opened, ['log-ingestion']);
    });

    for (final (isLaunch, link) in [(true, 'log-ingestion'), (false, null)]) {
      test('that started the app gives its link: $isLaunch', () async {
        answers['getNotificationAppLaunchDetails'] = () => {
          'notificationLaunchedApp': isLaunch,
          'notificationResponse': response('log-ingestion'),
        };
        await system.listenForTaps(opened.add);
        expect(opened, [?link]);
        // In this order, or iOS could lose a tap between the two.
        expect(calls.map((call) => call.method), [
          'initialize',
          'getNotificationAppLaunchDetails',
        ]);
      });
    }
  });

  test('asks for the permission only when told to', () async {
    expect(await system.isAllowed(), isTrue);
    await system.show(notification);
    expect(
      calls.map((call) => call.method),
      isNot(contains('requestNotificationsPermission')),
    );
    expect(await system.ask(), isFalse);
    expect(calls.last.method, 'requestNotificationsPermission');
  });

  test('on iOS, initializing does not ask either', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    await system.show(notification);
    final arguments = sent('initialize');
    final requests = arguments.keys.whereType<String>().where(
      (key) => key.startsWith('request'),
    );
    expect(requests, isNotEmpty);
    for (final key in requests) {
      expect(arguments[key], isFalse, reason: key);
    }

    await system.cancelAll();
    expect(calls.last.method, 'cancelAll');
  });

  test('reads the ids only', () async {
    expect(await system.pendingIds(), {3});
    expect(await system.shownIds(), {5});
  });

  test('cancelling everything also deletes what the plugin keeps, even when '
      'the plugin fails', () async {
    await system.cancelAll();
    expect(calls.map((call) => call.method), ['cancelAll', 'clear']);

    calls.clear();
    answers['cancelAll'] = () => throw PlatformException(code: 'x');
    await expectLater(
      system.cancelAll(),
      throwsA(isA<LocalNotificationsException>()),
    );
    expect(calls.map((call) => call.method), ['cancelAll', 'clear']);
  });

  test('a long text is not cut off', () async {
    await system.show(notification);
    final android = sent('show')['platformSpecifics']! as Map<Object?, Object?>;
    expect(android['style'], AndroidNotificationStyle.bigText.index);
    expect(
      android['styleInformation'],
      containsPair('bigText', notification.body),
    );
  });

  test('cancelling what is pending also cancels the alarms the plugin does '
      'not list', () async {
    await system.cancelPending();
    expect(calls.map((call) => call.method), [
      'cancelAllPendingNotifications',
      'cancelAlarms',
    ]);
    expect(calls.last.arguments, 0);
  });

  test('cancelling some goes through the plugin, one by one', () async {
    await system.cancel({3, 7});
    expect(calls.map((call) => call.method), ['cancel', 'cancel']);
    expect(
      calls.map((call) => (call.arguments as Map<Object?, Object?>)['id']),
      [3, 7],
    );
    answers['cancel'] = () => throw PlatformException(code: 'Caffeine');
    await expectLater(
      system.cancel({3}),
      throwsA(isA<LocalNotificationsException>()),
    );
  });

  test('cancelling from an id takes the listed ones out of the list of the '
      'plugin, then every alarm', () async {
    await system.cancelFrom(4);
    final cancelled = calls.where((call) => call.method == 'cancel');
    expect(
      cancelled.map((call) => (call.arguments as Map<Object?, Object?>)['id']),
      [5],
    );
    expect(calls.last.method, 'cancelFrom');
    expect(calls.last.arguments, 4);
  });

  test('the alarms are cancelled by their id also when the plugin fails, '
      'which is still a failure', () async {
    for (final (failing, cancel, native) in [
      (
        'cancelAllPendingNotifications',
        () => system.cancelPending(),
        'cancelAlarms',
      ),
      ('pendingNotificationRequests', () => system.cancelFrom(4), 'cancelFrom'),
      ('getActiveNotifications', () => system.cancelFrom(4), 'cancelFrom'),
      ('cancel', () => system.cancelFrom(4), 'cancelFrom'),
    ]) {
      calls.clear();
      final answer = answers[failing];
      answers[failing] = () => throw PlatformException(code: 'x');
      await expectLater(cancel(), throwsA(isA<LocalNotificationsException>()));
      expect(calls.last.method, native, reason: failing);
      if (answer == null) {
        answers.remove(failing);
      } else {
        answers[failing] = answer;
      }
    }
  });

  test('an alarm that may be left is a failure', () async {
    for (final answer in <Object? Function()>[
      () => null,
      () => throw PlatformException(code: 'x', message: 'Caffeine'),
      () => throw MissingPluginException(),
    ]) {
      answers['cancelAlarms'] = answers['cancelFrom'] = answer;
      for (final call in [system.cancelPending, () => system.cancelFrom(128)]) {
        await expectLater(call(), throwsA(isA<LocalNotificationsException>()));
      }
    }
  });

  test('the manifest declares the receivers of the plugin, and exports '
      'neither', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final receivers = {
      for (final match in RegExp(r'<receiver\b([^>]*)>').allMatches(manifest))
        RegExp('android:name="([^"]*)"')
            .firstMatch(match[1]!)![1]!: RegExp('android:exported="([^"]*)"')
            .firstMatch(match[1]!)?[1],
    };
    // The app's own home screen widget (docs/adr/0058-android-widget.md).
    expect(receivers.remove('.ExperienceWidgetProvider'), 'false');
    const package = 'com.dexterous.flutterlocalnotifications';
    expect(receivers, {
      '$package.ScheduledNotificationReceiver': 'false',
      '$package.ScheduledNotificationBootReceiver': 'false',
    });
    for (final name in receivers.keys) {
      expect(
        pluginSource('${name.split('.').last}.java').existsSync(),
        isTrue,
        reason: name,
      );
    }
  });

  test('anything but a clear yes means that the text may be left', () async {
    for (final answer in <Object? Function()>[
      () => false,
      () => null,
      () => throw PlatformException(code: 'x', message: 'Caffeine'),
      () => throw MissingPluginException(),
    ]) {
      answers['clear'] = answer;
      await expectLater(
        system.cancelAll(),
        throwsA(
          isA<LocalNotificationsException>().having(
            (e) => '$e',
            'text',
            'LocalNotificationsException()',
          ),
        ),
      );
    }
  });

  // Names that belong to the plugin: an update that moves them must fail
  // here, not leave a text on the device.
  test('the native handler deletes the preferences of the pinned plugin, and '
      'no other, and knows every id', () {
    final source = pluginSource('FlutterLocalNotificationsPlugin.java')
        .readAsStringSync();
    final handler = File(
      'android/app/src/main/kotlin/io/github/zadrya/app/'
      'NotificationDataHandler.kt',
    ).readAsStringSync();

    expect(
      source,
      contains('String SCHEDULED_NOTIFICATIONS = "scheduled_notifications";'),
    );
    expect(
      RegExp(r'edit\(\)').allMatches(source),
      hasLength(2),
      reason: 'the plugin writes its list and its default icon only',
    );
    expect(handler, contains('PREFERENCES = "scheduled_notifications"'));
    expect(
      handler,
      contains('CHANNEL = "${PluginLocalNotifications.channelName}"'),
    );
    expect(handler, contains('ID_COUNT = ${LocalNotifications.idCount}'));
    for (final method in ['clear', 'cancelAlarms', 'cancelFrom']) {
      expect(handler, contains('"$method" ->'));
    }
    for (final call in ['getSharedPreferences(', 'deleteSharedPreferences(']) {
      expect(
        call.allMatches(handler).length,
        '${call}PREFERENCES'.allMatches(handler).length,
        reason: '$call only ever names that file',
      );
    }
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('opens the settings of the system on ${platform.name}', () async {
      debugDefaultTargetPlatformOverride = platform;
      if (platform == TargetPlatform.iOS) {
        IOSFlutterLocalNotificationsPlugin.registerWith();
      }
      answers['openAppNotificationSettings'] = () => true;
      expect(await system.openAppNotificationSettings(), isTrue);
      expect(calls.map((call) => call.method), ['openAppNotificationSettings']);
      answers['openAppNotificationSettings'] = () => null;
      expect(await system.openAppNotificationSettings(), isFalse);
      answers['openAppNotificationSettings'] = () =>
          throw PlatformException(code: 'x');
      await expectLater(
        system.openAppNotificationSettings(),
        throwsA(isA<LocalNotificationsException>()),
      );
    });
  }

  test('the resource shrinker keeps the icon', () {
    const res = 'android/app/src/main/res';
    expect(
      File('$res/raw/keep.xml').readAsStringSync(),
      contains('@drawable/${PluginLocalNotifications.iconName}'),
    );
    expect(
      File('$res/drawable/${PluginLocalNotifications.iconName}.xml')
          .existsSync(),
      isTrue,
    );
  });
}
