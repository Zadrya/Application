// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';

import '../../pump_app.dart';
import 'fake_lost_pick_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelLostPickData.channelName);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Answers every call with [answer] (which may throw) and records the
  /// method names.
  List<String> mock(Object? Function() answer) {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return answer();
    });
    return calls;
  }

  group('MethodChannelLostPickData', () {
    late MethodChannelLostPickData data;
    setUp(() => data = MethodChannelLostPickData());

    test('asks the platform, which says that nothing is left', () async {
      final calls = mock(() => true);

      await data.clear();

      expect(calls, ['clear']);
    });

    test('calls at once share one question, since the plugin answers only the '
        'last it was asked', () async {
      final answer = Completer<bool>();
      final calls = mock(() => answer.future);

      final both = Future.wait([data.clear(), data.clear()]);
      await pumpEventQueue();
      expect(calls, ['clear']);
      answer.complete(true);
      await both;

      await data.clear();
      expect(calls, ['clear', 'clear']);
    });

    test('anything but a clear yes is a failure, without the text of the '
        'platform', () async {
      for (final answer in <Object? Function()>[
        () => false,
        () => null,
        () => 'true',
        () => throw PlatformException(code: 'x', message: 'journal.json'),
        () => throw MissingPluginException(),
      ]) {
        mock(answer);
        await expectLater(
          data.clear(),
          throwsA(
            isA<LostPickDataException>().having(
              (e) => '$e',
              'text',
              'LostPickDataException()',
            ),
          ),
        );
      }
    });
  });

  test('only Android has something to delete', () async {
    expect(
      LostPickData.forPlatform(TargetPlatform.android),
      isA<MethodChannelLostPickData>(),
    );
    final ios = LostPickData.forPlatform(TargetPlatform.iOS);
    expect(ios, isA<NoLostPickData>());
    await ios.clear();
  });

  group('the sweep of the start', () {
    testWidgets('deletes what an earlier pick left', (tester) async {
      final lostPick = FakeLostPickData(stored: true);

      await pumpApp(tester, lostPick: lostPick);

      expect(lostPick.stored, isFalse);
    });

    test('ignores a failure', () async {
      final container = ProviderContainer(
        overrides: [
          lostPickDataProvider.overrideWithValue(
            FakeLostPickData(stored: true)..fails = true,
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(lostPickSweepProvider.future);
    });
  });

  // The names of two things that belong to a plugin: an update that moves
  // them must fail here, not leave a file name on the device.
  test('the native handler deletes the preferences of the pinned plugin, and '
      'no other', () {
    final config = File('.dart_tool/package_config.json').absolute;
    final packages =
        (jsonDecode(config.readAsStringSync())
                as Map<String, Object?>)['packages']!
            as List<Object?>;
    final root =
        packages.cast<Map<String, Object?>>().singleWhere(
              (package) => package['name'] == 'android_file_picker',
            )['rootUri']!
            as String;
    final store = File.fromUri(
      config.uri
          .resolve(root.endsWith('/') ? root : '$root/')
          .resolve(
            'android/src/main/kotlin/com/mr/flutter/plugin/filepicker/'
            'LostDataStore.kt',
          ),
    ).readAsStringSync();
    final handler = File(
      'android/app/src/main/kotlin/io/github/zadrya/app/LostPickHandler.kt',
    ).readAsStringSync();

    String? name(String source, String constant) =>
        RegExp('const val $constant = "([^"]+)"').firstMatch(source)?[1];
    expect(name(store, 'PREFS_NAME'), 'flutter_file_picker_lost_data');
    expect(name(handler, 'PREFERENCES'), name(store, 'PREFS_NAME'));
    expect(name(handler, 'CHANNEL'), MethodChannelLostPickData.channelName);
    for (final call in ['getSharedPreferences(', 'deleteSharedPreferences(']) {
      expect(
        call.allMatches(store).length + call.allMatches(handler).length,
        '${call}PREFERENCES'.allMatches(handler).length +
            '${call}PREFS_NAME'.allMatches(store).length,
        reason: '$call only ever names that file',
      );
    }
  });
}
