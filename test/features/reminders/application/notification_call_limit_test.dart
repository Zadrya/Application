// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';

import '../../../core/platform/fake_local_notifications.dart';

class _Names extends Notifier<bool> {
  @override
  bool build() => true;

  void hide() => state = false;
}

final _names = NotifierProvider<_Names, bool>(_Names.new);

/// A call of the system that is answered late or never, in fake time: the
/// reference cases of docs/adr/0055-notification-delivery.md, "A call that is
/// not answered".
void main() {
  final start = DateTime.utc(2026, 12, 24, 12);
  const limit = LocalNotifications.answerLimit;
  late FakeLocalNotifications system;
  late FixedClock clock;
  late WorkInFlight work;
  late ProviderContainer container;

  NotificationGateway gateway() =>
      container.read(notificationGatewayProvider.notifier);
  NotificationOutcome? state() => container.read(notificationGatewayProvider);

  /// Longer than every call of a run that is given up one after the other.
  Future<void> giveUp(WidgetTester tester) async {
    for (var n = 0; n < 6; n++) {
      await tester.pump(limit);
    }
  }

  void testLimit(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) => testWidgets(description, (tester) async {
    system = FakeLocalNotifications();
    clock = FixedClock(start);
    work = WorkInFlight();
    container = ProviderContainer(
      overrides: [
        localNotificationsProvider.overrideWithValue(system),
        clockProvider.overrideWithValue(clock),
        workInFlightProvider.overrideWithValue(work),
        hideSubstanceNamesSettingProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        languagePreferenceSettingProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        substanceNamesDecidedProvider.overrideWithValue(true),
        substanceNamesVisibleProvider.overrideWith((ref) => ref.watch(_names)),
      ],
    );
    try {
      gateway();
      await tester.pump();
      system.calls.clear();
      await body(tester);
    } finally {
      container.dispose();
    }
  });

  NotificationRequest redose(int minutes) => NotificationRequest(
    PlannedNotification(
      at: start.add(Duration(minutes: minutes)),
      kind: ReminderKind.redose,
      reminderId: 'r',
      substanceRef: 'Caffeine',
    ),
    name: 'Caffeine',
  );
  NotificationRequest supplement(int minutes) => NotificationRequest(
    PlannedNotification(
      at: start.add(Duration(minutes: minutes)),
      kind: ReminderKind.supplement,
      reminderId: 's',
    ),
    name: 'Magnesium',
  );

  List<int> minutes() => [
    for (final (_, at) in system.pending.values) at.difference(start).inMinutes,
  ]..sort();

  Future<void> hideNames(WidgetTester tester) async {
    container.read(_names.notifier).hide();
    // Riverpod tells it with a timer.
    await tester.pump(const Duration(microseconds: 1));
  }

  /// Makes the next [call] wait for the returned gate, and only that one.
  Completer<void> hang(String call) {
    final gate = Completer<void>();
    var isStuck = false;
    system.onCall = (name) {
      if (name != call || isStuck) return null;
      isStuck = true;
      return gate.future;
    };
    return gate;
  }

  /// The outcome of [asked], once it has ended.
  NotificationOutcome? Function() ended(Future<NotificationOutcome> asked) {
    NotificationOutcome? outcome;
    unawaited(asked.then((value) => outcome = value));
    return () => outcome;
  }

  testLimit('one that answers in time is waited for', (tester) async {
    final gate = hang('schedule');
    final first = ended(gateway().replace([redose(10), supplement(20)]));
    await tester.pump(limit - const Duration(milliseconds: 1));
    expect(first(), isNull);
    gate.complete();
    await tester.pump();
    expect(first(), NotificationOutcome.done);
    expect(state(), NotificationOutcome.done);
    expect(minutes(), [10, 20]);
    expect(system.calls.where((c) => c == 'cancelPending'), hasLength(1));
  });

  for (final call in ['pendingIds', 'isAllowed', 'shownIds']) {
    testLimit('a late $call only reads: the next plan is written and done', (
      tester,
    ) async {
      await gateway().replace([redose(10)]);
      hang(call);
      final first = ended(gateway().replace([redose(20)]));
      await giveUp(tester);
      expect(first(), NotificationOutcome.failed);
      expect(state(), NotificationOutcome.failed);
      expect(minutes(), isEmpty, reason: 'the old plan is gone all the same');

      expect(await gateway().replace([redose(30)]), NotificationOutcome.done);
      expect(state(), NotificationOutcome.done);
      expect(gateway().holds([redose(30)]), isTrue);
      expect(minutes(), [30]);
    });

    testLimit('a late $call that answers brings the plan that failed back', (
      tester,
    ) async {
      final gate = hang(call);
      final first = ended(gateway().replace([redose(20)]));
      await giveUp(tester);
      expect(first(), NotificationOutcome.failed);
      gate.complete();
      await tester.pump();
      expect(minutes(), [20]);
      expect(state(), NotificationOutcome.done);
    });
  }

  testLimit('a cancelPending that never answers: the next plan is written, '
      'and unknown', (tester) async {
    await gateway().replace([redose(10)]);
    hang('cancelPending');
    final first = ended(gateway().replace([redose(20)]));
    await giveUp(tester);
    expect(first(), NotificationOutcome.failed);
    expect(minutes(), [10], reason: 'nothing new before the old plan is gone');

    expect(await gateway().replace([redose(30)]), NotificationOutcome.unknown);
    expect(state(), NotificationOutcome.unknown);
    expect(gateway().holds([redose(30)]), isFalse);
    expect(minutes(), [30]);
  });

  testLimit('a cancelPending that works late takes nothing of the newer plan', (
    tester,
  ) async {
    await gateway().replace([redose(10)]);
    final gate = hang('cancelPending');
    unawaited(gateway().replace([redose(20)]));
    await giveUp(tester);
    await gateway().replace([redose(30), supplement(40)]);

    gate.complete();
    await tester.pump();
    expect(minutes(), [30, 40]);
    expect(state(), NotificationOutcome.done);
    expect(gateway().holds([redose(30), supplement(40)]), isTrue);
  });

  testLimit('a schedule that works late brings no old alert back', (
    tester,
  ) async {
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(10)]));
    await giveUp(tester);
    expect(
      await gateway().replace([supplement(20), redose(60)]),
      NotificationOutcome.unknown,
    );
    final ids = system.pending.keys.toSet();

    // Its effect, before its answer: it takes the place of no newer one.
    final answer = Completer<void>();
    system.onAnswer = (call) => call == 'schedule' ? answer.future : null;
    gate.complete();
    await tester.pump();
    expect(minutes(), [10, 20, 60]);
    expect(system.pending.keys.toSet().containsAll(ids), isTrue);
    expect(state(), NotificationOutcome.unknown);

    system.onAnswer = null;
    answer.complete();
    await tester.pump();
    expect(minutes(), [20, 60]);
    expect(state(), NotificationOutcome.done);
  });

  testLimit('a schedule that works late brings back no alert that was '
      'cancelled meanwhile', (tester) async {
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(10), supplement(20)]));
    await giveUp(tester);
    final cancelled = await gateway().cancelRedose();
    expect(cancelled, NotificationOutcome.unknown);
    await tester.pump();
    expect(minutes(), [20]);

    gate.complete();
    await tester.pump();
    expect(minutes(), [20]);
    expect(state(), NotificationOutcome.done);
  });

  testLimit('a schedule that works late is pending once', (tester) async {
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(10), supplement(20)]));
    await giveUp(tester);
    expect(state(), NotificationOutcome.failed);
    gate.complete();
    await tester.pump();
    expect(minutes(), [10, 20]);
    expect(system.shown, isEmpty);
  });

  testLimit('a schedule that works late, once its time has come, is not shown '
      'twice', (tester) async {
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(10), supplement(20)]));
    await giveUp(tester);
    final answer = Completer<void>();
    system.onAnswer = (call) => call == 'schedule' ? answer.future : null;
    gate.complete();
    await tester.pump();
    clock.advance(const Duration(minutes: 11));
    system
      ..deliver(system.pending.keys.single)
      ..onAnswer = null;
    answer.complete();
    await tester.pump();
    expect(system.shown, hasLength(1));
    expect(minutes(), [20]);
  });

  for (final works in [true, false]) {
    testLimit('a show that ${works ? 'works' : 'fails'} late is seen once', (
      tester,
    ) async {
      final gate = Completer<void>();
      var isStuck = false;
      system.onCall = (call) {
        // The first one comes due while the plan is written.
        if (call == 'cancelPending') clock.advance(const Duration(minutes: 11));
        if (call != 'show' || isStuck) return null;
        isStuck = true;
        return gate.future;
      };
      unawaited(gateway().replace([redose(10), supplement(60)]));
      await giveUp(tester);
      system.onCall = null;
      if (!works) system.failing.add('show');
      // Another reason to write the plan does not show it either.
      await hideNames(tester);
      expect(system.calls, contains('cancelFrom'));
      expect(system.calls.where((c) => c == 'show'), hasLength(1));
      expect(system.shown, isEmpty);

      gate.complete();
      await Future<void>.value();
      system.failing.clear();
      await tester.pump();
      expect(system.shown, hasLength(works ? 0 : 1), reason: 'names');
      expect('${system.texts}', isNot(contains('Caffeine')));
      expect(minutes(), [60]);
    });
  }

  testLimit('one shown late keeps its place in the plan', (tester) async {
    final gate = Completer<void>();
    system.onCall = (call) {
      if (call == 'cancelPending') clock.advance(const Duration(minutes: 11));
      return call == 'show' ? gate.future : null;
    };
    unawaited(gateway().replace([redose(10), supplement(60)]));
    await giveUp(tester);
    system.onCall = null;
    gate.complete();
    await tester.pump();
    expect(system.shown, hasLength(1));
    expect(minutes(), [60]);
  });

  testLimit('one shown at once with a name, late, does not outlast that names '
      'are hidden', (tester) async {
    final gate = hang('show');
    final shown = ended(gateway().show(redose(0)));
    await giveUp(tester);
    expect(shown(), NotificationOutcome.failed);
    expect(state(), NotificationOutcome.unknown);
    await hideNames(tester);
    gate.complete();
    await tester.pump();
    expect(system.texts, isEmpty);
    expect(state(), isNull);
  });

  testLimit('a cancel that is late: the alert goes with everything, and the '
      'rest comes back', (tester) async {
    await gateway().replace([redose(10), supplement(20)]);
    final gate = hang('cancel');
    final cancelled = ended(gateway().cancelRedose());
    await giveUp(tester);
    expect(cancelled(), NotificationOutcome.failed);
    expect(minutes(), [20]);
    expect(state(), NotificationOutcome.unknown);
    gate.complete();
    await tester.pump();
    expect(minutes(), [20]);
    expect(state(), NotificationOutcome.done);
  });

  testLimit('what an earlier process left and cannot be cancelled is a '
      'failure', (tester) async {
    expect(state(), isNull);
    system.failing.add('cancelPending');
    expect(await gateway().cancelUnknown(), NotificationOutcome.failed);
    expect(state(), NotificationOutcome.failed);
    system.failing.clear();
    await gateway().replace([]);
    expect(state(), NotificationOutcome.done);
  });

  testLimit('a late cancelAll takes nothing of a newer plan', (tester) async {
    final gate = hang('cancelAll');
    final gone = ended(gateway().cancelAll());
    await giveUp(tester);
    expect(gone(), NotificationOutcome.failed);
    expect(state(), NotificationOutcome.failed);
    await gateway().replace([redose(10)]);
    gate.complete();
    await tester.pump();
    expect(minutes(), [10]);
  });

  testLimit('a late schedule of a plan that was forgotten is cancelled', (
    tester,
  ) async {
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(10)]));
    await giveUp(tester);
    await gateway().cancelAll();
    expect(state(), NotificationOutcome.unknown);
    gate.complete();
    await tester.pump();
    expect(system.pending, isEmpty);
    expect(state(), isNull);
  });

  testLimit('a system that is late with every call is not asked for ever', (
    tester,
  ) async {
    system.onCall = (_) =>
        Future<void>.delayed(limit + const Duration(seconds: 1));
    unawaited(gateway().replace([redose(10)]));
    await tester.pump(const Duration(minutes: 5));
    for (var n = 0; n < 60; n++) {
      await tester.pump(const Duration(seconds: 5));
    }
    final asked = system.calls.length;
    expect(asked, lessThan(20));
    expect(state(), NotificationOutcome.failed);
    for (var n = 0; n < 60; n++) {
      await tester.pump(const Duration(seconds: 5));
    }
    expect(system.calls, hasLength(asked));

    // A new plan is repaired again.
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(20)]));
    await giveUp(tester);
    gate.complete();
    await tester.pump();
    expect(minutes(), [20]);
    expect(state(), NotificationOutcome.done);
  });

  testLimit('a system that schedules late each time is left without an old '
      'alert', (tester) async {
    system.onCall = (call) => call == 'schedule'
        ? Future<void>.delayed(limit + const Duration(seconds: 1))
        : null;
    unawaited(gateway().replace([redose(10), supplement(20)]));
    for (var n = 0; n < 60; n++) {
      await tester.pump(const Duration(seconds: 5));
    }
    final asked = system.calls.length;
    expect(system.calls.where((c) => c == 'schedule').length, lessThan(8));
    expect(system.pending, isEmpty);
    expect(state(), NotificationOutcome.failed);
    await tester.pump(const Duration(minutes: 5));
    expect(system.calls, hasLength(asked));
  });

  testLimit('a second one shown at once does not take the id of a late one', (
    tester,
  ) async {
    final gate = hang('show');
    unawaited(gateway().show(redose(0)));
    await giveUp(tester);
    expect(await gateway().show(supplement(0)), NotificationOutcome.unknown);
    gate.complete();
    await tester.pump();
    expect(system.shown, hasLength(2));
  });

  testLimit('the state never tells how a plan that was replaced ended', (
    tester,
  ) async {
    final states = <NotificationOutcome?>[];
    container.listen(notificationGatewayProvider, (_, s) => states.add(s));
    final gate = hang('schedule');
    final first = ended(gateway().replace([redose(10), redose(20)]));
    await tester.pump();
    final second = gateway().replace([redose(30)]);
    gate.complete();
    await second;
    await tester.pump();
    expect(first(), NotificationOutcome.superseded);
    expect(states, [NotificationOutcome.done]);
  });

  testLimit('a burst of late answers is repaired', (tester) async {
    final gate = Completer<void>();
    system.onCall = (_) => gate.future;
    unawaited(gateway().replace([redose(10)]));
    await giveUp(tester);
    unawaited(gateway().replace([redose(20)]));
    await giveUp(tester);
    unawaited(gateway().replace([redose(30)]));
    await giveUp(tester);
    expect(system.pending, isEmpty);
    system.onCall = null;
    system.calls.clear();
    gate.complete();
    await tester.pump();
    expect(minutes(), [30]);
    expect(state(), NotificationOutcome.done);
    // Those that a later answer made useless ask the system for nothing.
    expect(system.calls.where((c) => c == 'cancelPending').length, lessThan(3));
  });

  group('the wipe', () {
    for (final call in [
      'pendingIds',
      'cancelPending',
      'isAllowed',
      'shownIds',
      'schedule',
    ]) {
      testLimit('waits for a $call that was given up, and nothing is written '
          'after it', (tester) async {
        final gate = hang(call);
        unawaited(gateway().replace([redose(10), supplement(20)]));
        await giveUp(tester);

        var hasEnded = false;
        unawaited(gateway().stop().then((_) => hasEnded = true));
        bool? all;
        unawaited(work.stopAll().then((ended) => all = ended));
        await tester.pump(const Duration(minutes: 1));
        expect(hasEnded, isFalse);
        expect(all, isFalse);
        expect(state(), isNot(NotificationOutcome.done));

        await system.cancelAll();
        system.calls.clear();
        gate.complete();
        await tester.pump();
        expect(hasEnded, isTrue);
        expect(await work.stopAll(), isTrue);
        expect(system.calls, isEmpty);
        expect(minutes(), call == 'schedule' ? [10] : isEmpty);

        // The wipe cancels again before it counts as finished.
        await system.cancelAll();
        work.release();
        await gateway().replace([redose(30)]);
        expect(minutes(), [30]);
      });
    }

    testLimit('waits for a call that is still in time', (tester) async {
      final gate = hang('isAllowed');
      unawaited(gateway().permission());
      await tester.pump();
      var hasEnded = false;
      unawaited(gateway().stop().then((_) => hasEnded = true));
      await tester.pump();
      expect(hasEnded, isFalse);
      gate.complete();
      await tester.pump();
      expect(hasEnded, isTrue);
    });

    testLimit('that is over before a late answer gets nothing of the old '
        'plan', (tester) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10), supplement(20)]));
      await giveUp(tester);
      unawaited(work.stopAll());
      await tester.pump(work.timeout);
      await system.cancelAll();
      work.release();
      gate.complete();
      await tester.pump();
      expect(system.texts, isEmpty);
    });
  });

  testLimit('the permission is unknown when the system does not answer', (
    tester,
  ) async {
    hang('isAllowed');
    NotificationPermission? permission;
    unawaited(gateway().permission().then((value) => permission = value));
    await tester.pump(limit);
    expect(permission, NotificationPermission.unknown);
  });

  testLimit('asking for the permission waits for the user', (tester) async {
    final gate = hang('ask');
    NotificationPermission? permission;
    unawaited(gateway().askPermission().then((value) => permission = value));
    await tester.pump(const Duration(minutes: 5));
    expect(permission, isNull);
    // Nothing waits for it.
    expect(await gateway().replace([redose(10)]), NotificationOutcome.done);
    gate.complete();
    await tester.pump();
    expect(permission, NotificationPermission.allowed);
  });
}
