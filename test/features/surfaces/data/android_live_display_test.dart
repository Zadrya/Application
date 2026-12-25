// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/features/surfaces/data/android_live_display.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

/// The Android live display (docs/adr/0064-android-live-notification.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(AndroidLiveDisplay.channelName);
  final content = ActiveWithNames(
    lastTakenAt: DateTime.utc(2026, 12, 5, 20),
    showUntil: DateTime.utc(2026, 12, 6, 2),
    substance: 'Caffeine',
    isEndKnown: true,
  );
  final calls = <MethodCall>[];
  late Object? Function() answer;
  final display = AndroidLiveDisplay();

  setUp(() {
    calls.clear();
    answer = () => 'done';
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer();
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  String source(String name) =>
      File('android/app/src/main/$name').readAsStringSync();
  String kotlin(String name) => source('kotlin/io/github/zadrya/app/$name.kt');

  // Neither a unit test nor the integration test can read these back.
  test('keeps to the choice of the phone for its Lock Screen, and to the '
      'phone', () {
    final code = kotlin('AndroidLiveDisplay');
    final neutral = code.indexOf('val neutral = builder(');
    final named = code.indexOf('.setContentTitle(named.substance)');
    expect(neutral, inExclusiveRange(0, named));
    final (first, second) = (
      code.substring(neutral, named),
      code.substring(named),
    );
    expect(first, contains('.setVisibility(Notification.VISIBILITY_PUBLIC)'));
    expect(second, contains('.setVisibility(Notification.VISIBILITY_PRIVATE)'));
    expect(second, contains('.setPublicVersion(neutral.build())'));
    expect('VISIBILITY_'.allMatches(code), hasLength(2));
    // In the builder of both.
    expect(second, contains('            .setLocalOnly(true)\n'));
    expect(
      second,
      contains(
        '.setTimeoutAfter((content.showUntil - '
        'System.currentTimeMillis()).coerceAtLeast(1))',
      ),
    );
  });

  test('gives the content as the bytes of a surface', () async {
    expect(await display.start(content), LiveDisplayResult.done);
    expect(await display.update(content), LiveDisplayResult.done);
    expect(await display.end(), LiveDisplayResult.done);
    expect(calls.map((call) => call.method), ['start', 'update', 'end']);
    for (final call in calls.take(2)) {
      expect(call.arguments, encodeSurfaceContent(content));
    }
    expect(calls.last.arguments, isNull);
    expect(display.maxLife, isNull);
  });

  test('every state and every result has its name', () async {
    for (final state in LiveDisplayState.values) {
      answer = () => state.name;
      expect(await display.look(), state);
    }
    for (final result in LiveDisplayResult.values) {
      answer = () => result.name;
      expect(await display.end(), result);
    }
  });

  test('anything else is no answer, and never throws', () async {
    for (final other in <Object? Function()>[
      () => null,
      () => 'Caffeine',
      () => 1,
      () => throw PlatformException(code: 'x', message: 'Caffeine'),
      () => throw MissingPluginException(),
    ]) {
      answer = other;
      expect(await display.look(), LiveDisplayState.unknown);
      expect(await display.start(content), LiveDisplayResult.failed);
      expect(await display.update(content), LiveDisplayResult.failed);
      expect(await display.end(), LiveDisplayResult.failed);
    }
  });

  test('the permission is that of the notifications', () async {
    var asked = 0;
    await AndroidLiveDisplay(ask: () async => asked++).askPermission();
    expect(asked, 1);
    expect(calls, isEmpty);
  });

  test('Kotlin answers only names that Dart knows', () {
    final display = kotlin('LiveDisplay');
    expect(display, contains('"${AndroidLiveDisplay.channelName}"'));
    final known = {
      for (final state in LiveDisplayState.values) state.name,
      for (final result in LiveDisplayResult.values) result.name,
      // The methods.
      'look', 'start', 'update', 'end',
    };
    final used = {
      for (final match in RegExp('"([a-zA-Z]+)"').allMatches(display))
        match[1]!,
    };
    expect(known, containsAll(used));
    expect(used, containsAll(['onShow', 'endedByUser', 'endedBySystem']));
  });

  test('no reminder has its id, and it has a tag and a channel of its own', () {
    final drawing = kotlin('AndroidLiveDisplay');
    final id = RegExp(r'ID = (\d+)').firstMatch(drawing)![1]!;
    expect(int.parse(id), greaterThanOrEqualTo(LocalNotifications.idCount));
    expect(drawing, contains('notify(TAG, ID, '));
    expect(drawing, contains('cancel(TAG, ID)'));
    // As the plugin does without a tag: the reminders are cancelled one by one.
    expect(kotlin('NotificationDataHandler'), isNot(contains('.cancelAll()')));
    expect(drawing, contains('CHANNEL = LiveDisplay.CHANNEL'));
    expect(kotlin('LiveDisplay'), contains('CHANNEL = "live_display"'));
    expect(
      File('lib/core/platform/local_notifications.dart').readAsStringSync(),
      isNot(contains("'live_display'")),
    );
  });

  test('it is a notification and no service, and only the app is heard', () {
    final manifest = source('AndroidManifest.xml');
    expect(manifest, isNot(contains('<service')));
    expect(
      manifest,
      matches(
        RegExp(
          r'android:name="\.LiveDisplayReceiver"\s+android:exported="false" />',
        ),
      ),
    );
  });
}
