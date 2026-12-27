// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_zones.dart';

part 'time_providers.g.dart';

/// The source of the current time; tests override it with a [FixedClock].
@Riverpod(keepAlive: true)
Clock clock(Ref ref) => const SystemClock();

/// How often [currentTime] is read again.
const currentTimeTick = Duration(minutes: 1);

/// The current instant, read now and again every [currentTimeTick] while a
/// screen that shows "now" is open; those screens also invalidate it when the
/// app resumes.
@riverpod
Stream<DateTime> currentTime(Ref ref) async* {
  final clock = ref.watch(clockProvider);
  yield clock.now();
  yield* Stream.periodic(currentTimeTick, (_) => clock.now());
}

/// Reads the device's IANA zone; tests override it.
@Riverpod(keepAlive: true)
DeviceTimeZone deviceTimeZone(Ref ref) => MethodChannelDeviceTimeZone();

/// The device's zone, read when first watched; the logging screen
/// invalidates it to read the zone again (after the user travels, for
/// example).
@riverpod
Future<DeviceZone> currentDeviceZone(Ref ref) =>
    ref.watch(deviceTimeZoneProvider).current();
