// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/notification_history.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(PluginLocalNotifications.channelName);
  late Object? Function() answer;
  final asked = <String>[];

  setUp(() {
    asked.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return answer();
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<bool> stays() {
    final container = ProviderContainer.test();
    return container.read(notificationHistoryStaysProvider.future);
  }

  test('is what the handler says, and no when it does not', () async {
    answer = () => true;
    expect(await stays(), isTrue);
    for (final other in <Object? Function()>[
      () => false,
      () => null,
      () => throw PlatformException(code: 'x'),
      () => throw MissingPluginException(),
    ]) {
      answer = other;
      expect(await stays(), isFalse);
    }
    expect(asked.toSet(), {'historyStays'});
  });

  test('is not asked on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    answer = () => true;
    expect(await stays(), isFalse);
    expect(asked, isEmpty);
  });

  test('the handler says yes on Android 11 alone', () {
    final handler = File(
      'android/app/src/main/kotlin/io/github/zadrya/app/'
      'NotificationDataHandler.kt',
    ).readAsStringSync();
    expect(
      handler.replaceAll(RegExp(r'\s+'), ' '),
      contains(
        '"historyStays" -> '
        'result.success(Build.VERSION.SDK_INT == Build.VERSION_CODES.R)',
      ),
    );
  });
}
