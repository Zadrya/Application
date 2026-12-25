// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/data/live_activity_channel.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(LiveActivityChannel.channelName);
  const LiveDisplayPort port = LiveActivityChannel();
  final content = ActiveWithNames(
    lastTakenAt: DateTime.utc(2026, 12, 5, 20),
    showUntil: DateTime.utc(2026, 12, 6, 2),
    substance: 'Caffeine',
    isEndKnown: true,
  );

  // Without the guard of test/flutter_test_config.dart: this file is about the
  // channel.
  setUp(() => messenger.setMockMethodCallHandler(channel, null));
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  List<MethodCall> mock(Object? Function() answer) {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer();
    });
    return calls;
  }

  final calls = <String, Future<LiveDisplayResult> Function()>{
    'start': () => port.start(content),
    'update': () => port.update(content),
    'end': port.end,
  };

  test('gives the system the content as the codec writes it', () async {
    final sent = mock(() => 'done');
    for (final call in calls.values) {
      await call();
    }
    expect(sent.map((call) => call.method), ['start', 'update', 'end']);
    expect(sent[0].arguments, encodeSurfaceContent(content));
    expect(sent[1].arguments, encodeSurfaceContent(content));
    expect(sent[2].arguments, isNull);
  });

  test('every state and every result has its name', () async {
    for (final state in LiveDisplayState.values) {
      mock(() => state.name);
      expect(await port.look(), state);
    }
    for (final result in LiveDisplayResult.values) {
      mock(() => result.name);
      for (final call in calls.values) {
        expect(await call(), result);
      }
    }
  });

  test('any other answer is never "nothing" and never "done"', () async {
    for (final answer in <Object? Function()>[
      () => null,
      () => true,
      () => 'Done',
      () => throw PlatformException(code: 'done', message: 'nothing'),
    ]) {
      mock(answer);
      expect(await port.look(), LiveDisplayState.unknown);
      for (final call in calls.values) {
        expect(await call(), LiveDisplayResult.failed);
      }
    }
  });

  test('neither is a missing channel', () async {
    expect(await port.look(), LiveDisplayState.unknown);
    for (final call in calls.values) {
      expect(await call(), LiveDisplayResult.failed);
    }
  });

  test('iOS has no question the app could ask', () async {
    final sent = mock(() => null);
    await port.askPermission();
    expect(sent, isEmpty);
  });

  test('its longest life ends a little before the eight hours of iOS', () {
    expect(port.maxLife, lessThan(const Duration(hours: 8)));
    expect(port.maxLife, greaterThan(const Duration(hours: 7)));
  });

  test('the Swift side has the channel and says only names that Dart '
      'knows', () {
    final source = File('ios/Runner/LiveActivity.swift')
        .readAsStringSync()
        .replaceAll(RegExp('//.*'), '');
    expect(source, contains('"${LiveActivityChannel.channelName}"'));
    final said = {
      for (final match in RegExp(r'(?:return|\?|:) "(\w+)"').allMatches(source))
        match[1]!,
    };
    expect(said, {
      'onShow',
      'unknown',
      'notAllowed',
      'nothing',
      'endedBySystem',
      'failed',
      'refused',
      'done',
      'gone',
    });
    expect(
      said.difference({
        ...LiveDisplayState.values.asNameMap().keys,
        ...LiveDisplayResult.values.asNameMap().keys,
      }),
      isEmpty,
    );
  });

  test('a look of the Swift side ends well before Dart gives it up', () {
    final source = File('ios/Runner/LiveActivity.swift').readAsStringSync();
    int number(String name) => int.parse(
      RegExp('static let $name = (\\d+)\n').firstMatch(source)![1]!,
    );
    final longest = Duration(
      milliseconds:
          (number('looksAtLaunch') + number('looksWithinLook')) *
          number('pauseMilliseconds'),
    );
    expect(longest, greaterThan(Duration.zero));
    expect(longest, lessThanOrEqualTo(LiveDisplayController.lookLimit * 0.5));
  });

  test('the app declares Live Activities, and no frequent updates, which are '
      'for push', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(
      RegExp(r'<key>(NSSupports\w+)</key>\s*<(\w+)/>')
          .allMatches(plist)
          .map((match) => (match[1], match[2])),
      [('NSSupportsLiveActivities', 'true')],
    );
    final source = File('ios/Runner/LiveActivity.swift').readAsStringSync();
    expect(RegExp(r'pushType: (\w+)').allMatches(source).map((m) => m[1]), [
      'nil',
    ]);
  });

  test('nothing is on show until the question exists', () {
    expect(LiveDisplayPort.forPlatform(), isA<NoLiveDisplay>());
  });
}
