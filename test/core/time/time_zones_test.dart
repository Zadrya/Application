// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/time/time_zones.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(MethodChannelDeviceTimeZone.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('initializeTimeZoneDatabase', () {
    test('loads latest_all, backward aliases included, once', () {
      initializeTimeZoneDatabase();
      final database = tz.timeZoneDatabase;
      expect(database.isInitialized, isTrue);
      // Only latest_all has the backward aliases Android reports (ADR 0021).
      for (final alias in ['Asia/Calcutta', 'Europe/Kiev', 'US/Eastern']) {
        expect(database.locations.containsKey(alias), isTrue, reason: alias);
      }
      final madrid = tz.getLocation('Europe/Madrid');
      initializeTimeZoneDatabase();
      expect(
        identical(tz.getLocation('Europe/Madrid'), madrid),
        isTrue,
        reason: 'a second call loads nothing again',
      );
    });
  });

  group('MethodChannelDeviceTimeZone', () {
    void answer(Object? Function(MethodCall call) handler) =>
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'currentZoneId');
          return handler(call);
        });

    test('returns the zone the device reports', () async {
      answer((_) => 'Europe/Madrid');
      expect(
        await MethodChannelDeviceTimeZone().current(),
        const DeviceZone('Europe/Madrid'),
      );
    });

    test('keeps an IANA-looking zone the database does not know', () async {
      // The calendar flags it (ADR 0021); it is never replaced by a guess.
      answer((_) => 'Mars/Olympus_Mons');
      final zone = await MethodChannelDeviceTimeZone().current();
      expect(zone, const DeviceZone('Mars/Olympus_Mons'));
      expect(zone.isFallback, isFalse);
    });

    final fallbacks = <String, Object? Function(MethodCall)>{
      'an answer that is not an IANA identifier': (_) => 'GMT+01:00',
      'an empty answer': (_) => '',
      'an answer that is not text': (_) => 42,
      'no answer': (_) => null,
      'a platform error': (_) => throw PlatformException(code: 'failed'),
    };
    for (final MapEntry(key: name, value: handler) in fallbacks.entries) {
      test('falls back to UTC, reported, on $name', () async {
        answer(handler);
        final zone = await MethodChannelDeviceTimeZone().current();
        expect(zone, DeviceZone.utcFallback);
        expect((zone.id, zone.isFallback), ('UTC', true));
      });
    }

    test('falls back to UTC, reported, without a native handler', () async {
      expect(
        await MethodChannelDeviceTimeZone().current(),
        DeviceZone.utcFallback,
      );
    });
  });

  group('DeviceZone', () {
    test('equal by identifier and fallback', () {
      expect(const DeviceZone('UTC'), isNot(DeviceZone.utcFallback));
      expect(
        const DeviceZone('UTC').hashCode,
        const DeviceZone('UTC').hashCode,
      );
      expect(DeviceZone.utcFallback.toString(), 'DeviceZone(UTC, fallback)');
      expect(const DeviceZone('UTC').toString(), 'DeviceZone(UTC)');
    });
  });
}
