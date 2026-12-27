// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';

/// Counts how often it is read.
final class _CountingClock implements Clock {
  int reads = 0;

  @override
  DateTime now() {
    reads++;
    return DateTime.utc(2026, 12, 11, 12).add(Duration(minutes: reads));
  }
}

void main() {
  late _CountingClock clock;
  late ProviderContainer container;

  setUp(() {
    clock = _CountingClock();
    container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(clock)],
    );
  });

  testWidgets('is read at once and every minute', (tester) async {
    final seen = <DateTime>[];
    container.listen(currentTimeProvider, (_, read) {
      if (read.value case final now?) seen.add(now);
    });
    await tester.pump();
    expect(clock.reads, 1);
    await tester.pump(currentTimeTick * 3);
    expect(clock.reads, 4);
    expect(seen, hasLength(4));
    container.dispose();
  });

  testWidgets('is not read in the background, and at once after it', (
    tester,
  ) async {
    container.listen(currentTimeProvider, (_, _) {});
    await tester.pump();
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump(currentTimeTick * 5);
    expect(clock.reads, 1);

    // Visible, but without the focus, next to another app for example.
    [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    expect(clock.reads, 2);
    await tester.pump(currentTimeTick);
    expect(clock.reads, 3);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    container.dispose();
  });

  testWidgets('is not read while nothing shows it, also when the app comes '
      'back meanwhile', (tester) async {
    final shown = container.listen(currentTimeProvider, (_, _) {});
    await tester.pump();
    shown.pause();
    await tester.pump(currentTimeTick * 5);
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump(currentTimeTick * 5);
    expect(clock.reads, 1);

    shown.resume();
    await tester.pump();
    expect(clock.reads, 2);
    expect(shown.read().value, DateTime.utc(2026, 12, 11, 12, 2));
    container.dispose();
  });
}
