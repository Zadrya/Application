// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/core/domain/time_zone_id.dart';

/// Loads the IANA time zone database embedded in `timezone`, the full
/// `latest_all` variant with the backward aliases Android still reports
/// (ADR 0021). Runs once; later calls do nothing. `main` calls it before the
/// app starts.
void initializeTimeZoneDatabase() {
  if (tz.timeZoneDatabase.isInitialized) return;
  tz_data.initializeTimeZones();
}

/// The zone the device is in, as `DeviceTimeZone.current` found it.
@immutable
final class DeviceZone {
  /// Creates the result.
  const new(this.id, {this.isFallback = false});

  /// The UTC fallback, used when the device's zone could not be read.
  static const utcFallback = DeviceZone('UTC', isFallback: true);

  /// The IANA identifier, such as "Europe/Madrid".
  final String id;

  /// Whether [id] is `UTC` only because the device's zone could not be read;
  /// the logging screen tells the user and lets them pick the zone
  /// (docs/adr/0026-journal-data-layer.md).
  final bool isFallback;

  @override
  bool operator ==(Object other) =>
      other is DeviceZone && other.id == id && other.isFallback == isFallback;

  @override
  int get hashCode => Object.hash(id, isFallback);

  @override
  String toString() => 'DeviceZone($id${isFallback ? ', fallback' : ''})';
}

/// Reads the device's IANA time zone, which Flutter does not expose.
abstract interface class DeviceTimeZone {
  /// The device's zone now. Never throws: a zone that cannot be read is
  /// [DeviceZone.utcFallback].
  Future<DeviceZone> current();
}

/// The app's implementation, over the `io.github.zadrya.app/time_zone`
/// channel, answered by `ios/Runner/AppDelegate.swift` and
/// `android/app/src/main/kotlin/io/github/zadrya/app/PlatformChannels.kt`.
final class MethodChannelDeviceTimeZone implements DeviceTimeZone {
  /// Creates the implementation over [channel] (the app's by default).
  new([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(channelName);

  /// The name of the platform channel, shared with the native handlers.
  static const channelName = 'io.github.zadrya.app/time_zone';

  final MethodChannel _channel;

  @override
  Future<DeviceZone> current() async {
    final Object? answer;
    try {
      answer = await _channel.invokeMethod<Object?>('currentZoneId');
    } on PlatformException {
      return DeviceZone.utcFallback;
    } on MissingPluginException {
      return DeviceZone.utcFallback;
    }
    // A zone the `timezone` database does not know is still stored as the
    // device said, so the calendar can flag it (ADR 0021); only a value that
    // is not an IANA identifier at all falls back.
    if (answer is String && looksLikeIanaZone(answer)) {
      return DeviceZone(answer);
    }
    return DeviceZone.utcFallback;
  }
}
