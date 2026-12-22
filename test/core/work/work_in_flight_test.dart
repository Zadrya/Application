// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/work/work_in_flight.dart';

void main() {
  test('nothing registered has ended at once, and is held until the '
      'release', () async {
    final work = WorkInFlight();
    expect(work.isHeld, isFalse);
    expect(await work.stopAll(), isTrue);
    expect(work.isHeld, isTrue);
    work.release();
    expect(work.isHeld, isFalse);
  });

  test('holds and calls every stop at once, and waits for all', () async {
    final work = WorkInFlight();
    final first = Completer<void>();
    final second = Completer<void>();
    final called = <int>[];
    work
      ..register(() {
        called.add(1);
        expect(work.isHeld, isTrue);
        return first.future;
      })
      ..register(() {
        called.add(2);
        return second.future;
      });

    bool? ended;
    final stopping = work.stopAll().then((value) => ended = value);
    // Before anything is awaited: the launch leaves the tabs next.
    expect(called, [1, 2]);
    first.complete();
    await pumpEventQueue();
    expect(ended, isNull);
    second.complete();
    await stopping;
    expect(ended, isTrue);
  });

  test('a stop that throws, at once or later, is not known to have ended, '
      'and does not keep the others from stopping', () async {
    for (final stop in <StopWork>[
      () => throw StateError('at once'),
      () async => throw StateError('later'),
    ]) {
      final work = WorkInFlight();
      var other = false;
      work
        ..register(stop)
        ..register(() async => other = true);
      expect(await work.stopAll(), isFalse);
      expect(other, isTrue);
      expect(work.isHeld, isTrue);
    }
  });

  test('a stop that never returns is given up after the timeout, and can be '
      'asked again', () async {
    final work = WorkInFlight(timeout: const Duration(milliseconds: 10));
    final end = Completer<void>();
    work.register(() => end.future);
    expect(await work.stopAll(), isFalse);
    expect(await work.stopAll(), isFalse);
    end.complete();
    expect(await work.stopAll(), isTrue);
  });

  test('a stop that was removed is not called', () async {
    final work = WorkInFlight();
    var called = false;
    work.register(() async => called = true)();
    expect(await work.stopAll(), isTrue);
    expect(called, isFalse);
  });
}
