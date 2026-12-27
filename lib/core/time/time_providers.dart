// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_zones.dart';

part 'time_providers.g.dart';

/// The source of the current time; tests override it with a [FixedClock].
@Riverpod(keepAlive: true)
Clock clock(Ref ref) => const SystemClock();

/// How often [currentTime] is read again.
const currentTimeTick = Duration(minutes: 1);

/// The current instant, for a screen that shows "now": read at once, every
/// [currentTimeTick], and again when the app or the screen comes back.
///
/// Nothing ticks while the app is in the background, nor while every screen
/// that watches it is hidden, on another tab for example.
@riverpod
Stream<DateTime> currentTime(Ref ref) {
  final clock = ref.watch(clockProvider);
  final times = StreamController<DateTime>();
  Timer? timer;
  var isWatched = true;
  var isInBackground = false;

  void update() {
    timer?.cancel();
    timer = null;
    if (!isWatched || isInBackground) return;
    times.add(clock.now());
    timer = Timer.periodic(currentTimeTick, (_) => times.add(clock.now()));
  }

  final lifecycle = AppLifecycleListener(
    onHide: () {
      isInBackground = true;
      update();
    },
    onShow: () {
      isInBackground = false;
      update();
    },
    onResume: () {
      isInBackground = false;
      update();
    },
  );
  ref
    ..onCancel(() {
      isWatched = false;
      update();
    })
    ..onResume(() {
      isWatched = true;
      update();
    })
    ..onDispose(() {
      timer?.cancel();
      lifecycle.dispose();
      unawaited(times.close());
    });
  update();
  return times.stream;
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
