// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelSurfaceStore.channelName);
  final content = ActiveWithNames(
    lastTakenAt: DateTime.utc(2026, 12, 5, 20),
    showUntil: DateTime.utc(2026, 12, 6, 2),
    substance: 'Caffeine',
    isEndKnown: true,
  );
  final store = MethodChannelSurfaceStore(
    timeout: const Duration(milliseconds: 20),
  );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Answers every call with [answer] and records the calls.
  List<MethodCall> mock(FutureOr<Object?> Function() answer) {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return await answer();
    });
    return calls;
  }

  final operations = <String, Future<void> Function()>{
    'write': () => store.write(content),
    'protect': store.protect,
    'delete': store.delete,
  };

  Matcher failsWith(SurfaceStoreFailure failure) => throwsA(
    isA<SurfaceStoreException>()
        .having((e) => e.failure, 'failure', failure)
        .having((e) => '$e', 'text', 'SurfaceStoreException(${failure.name})'),
  );

  test('sends the bytes of the file', () async {
    final calls = mock(() => true);
    await store.write(content);
    expect(calls.single.method, 'write');
    expect(calls.single.arguments, encodeSurfaceContent(content));
  });

  for (final MapEntry(key: name, value: run) in operations.entries) {
    test('$name accepts only true', () async {
      final calls = mock(() => true);
      await run();
      expect(calls.single.method, name);
      for (final answer in [false, null, 'true']) {
        mock(() => answer);
        await expectLater(run(), failsWith(SurfaceStoreFailure.unavailable));
      }
    });

    test('$name keeps only the code of an error, never its text', () async {
      for (final failure in SurfaceStoreFailure.values) {
        mock(
          () => throw PlatformException(
            code: failure.name,
            message: 'Caffeine',
            details: 'Caffeine',
          ),
        );
        await expectLater(run(), failsWith(failure));
      }
      mock(() => throw PlatformException(code: 'Caffeine'));
      await expectLater(run(), failsWith(SurfaceStoreFailure.unavailable));
    });

    test('$name without a handler has failed', () {
      expect(run(), failsWith(SurfaceStoreFailure.unavailable));
    });
  }

  test(
    'whether a widget is installed is unknown unless the system says',
    () async {
      for (final presence in WidgetPresence.values) {
        mock(() => presence.name);
        expect(await store.widgets(), presence);
      }
      for (final answer in [null, true, 0, 'some']) {
        mock(() => answer);
        expect(await store.widgets(), WidgetPresence.unknown);
      }
      mock(() => throw PlatformException(code: 'x'));
      expect(await store.widgets(), WidgetPresence.unknown);
      mock(() => Completer<Object?>().future);
      expect(await store.widgets(), WidgetPresence.unknown);
      messenger.setMockMethodCallHandler(channel, null);
      expect(await store.widgets(), WidgetPresence.unknown);
    },
  );

  test('the Swift handler has the same channel, calls and names', () {
    final swift = File('ios/Runner/SurfaceStore.swift').readAsStringSync();
    expect(
      swift,
      contains('name = "${MethodChannelSurfaceStore.channelName}"'),
    );
    for (final method in [...operations.keys, 'widgets']) {
      expect(swift, contains('"$method"'));
    }
    final codes = RegExp(r'enum Code: String \{\s*case ([^\n]+)')
        .firstMatch(swift)!
        .group(1)!
        .split(', ');
    expect(codes, [
      for (final failure in SurfaceStoreFailure.values)
        if (failure != SurfaceStoreFailure.unavailable) failure.name,
    ]);
    for (final presence in WidgetPresence.values) {
      expect(swift, contains('"${presence.name}"'));
    }
  });

  test(
    'only iOS has a store: elsewhere nothing is written or deleted',
    () async {
      expect(
        SurfaceStore.forPlatform(TargetPlatform.iOS),
        isA<MethodChannelSurfaceStore>(),
      );
      final android = SurfaceStore.forPlatform(TargetPlatform.android);
      expect(android, isA<NoSurfaceStore>());
      final calls = mock(() => true);
      await android.protect();
      await android.delete();
      expect(await android.widgets(), WidgetPresence.none);
      await expectLater(
        android.write(content),
        failsWith(SurfaceStoreFailure.noContainer),
      );
      expect(calls, isEmpty);
    },
  );
}
