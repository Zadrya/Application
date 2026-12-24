// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/app_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelAppIconSwitcher.channelName);
  const switcher = MethodChannelAppIconSwitcher();
  final calls = <(String, Object?)>[];

  void answer(Object? Function() what) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add((call.method, call.arguments));
        return what();
      });

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  final fails = throwsA(isA<AppIconException>());

  test('answers with what the system reports', () async {
    for (final icon in AppIcon.values) {
      answer(() => icon.name);
      expect(await switcher.current(), icon);
      // Also when it is not the one asked for.
      expect(await switcher.choose(AppIcon.gold), icon);
    }
    expect(calls.take(2), [('current', null), ('choose', 'gold')]);
  });

  test('a system without other icons is no failure until one is '
      'chosen', () async {
    expect(await switcher.current(), isNull);
    await expectLater(switcher.choose(AppIcon.gold), fails);
  });

  test('a refusal and an answer it does not know are failures without the '
      'reason', () async {
    answer(() => throw PlatformException(code: 'refused', message: 'private'));
    await expectLater(switcher.current(), fails);
    await expectLater(switcher.choose(AppIcon.gold), fails);
    for (final unknown in [null, 'red', 1]) {
      answer(() => unknown);
      await expectLater(switcher.current(), fails);
      await expectLater(switcher.choose(AppIcon.gold), fails);
    }
    expect('${const AppIconException()}', 'AppIconException()');
  });

  test('the native handlers listen on the same channel', () {
    for (final path in [
      'ios/Runner/AppIconSwitcher.swift',
      'android/app/src/main/kotlin/io/github/zadrya/app/AppIcons.kt',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('"${MethodChannelAppIconSwitcher.channelName}"'),
        reason: path,
      );
    }
  });
}
