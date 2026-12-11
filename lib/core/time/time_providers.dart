// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_zones.dart';

part 'time_providers.g.dart';

/// The source of the current time; tests override it with a [FixedClock].
@Riverpod(keepAlive: true)
Clock clock(Ref ref) => const SystemClock();

/// Reads the device's IANA zone; tests override it.
@Riverpod(keepAlive: true)
DeviceTimeZone deviceTimeZone(Ref ref) => MethodChannelDeviceTimeZone();

/// The device's zone, read when first watched; the logging screen
/// invalidates it to read the zone again (after the user travels, for
/// example).
@riverpod
Future<DeviceZone> currentDeviceZone(Ref ref) =>
    ref.watch(deviceTimeZoneProvider).current();
