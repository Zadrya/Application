// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show setEquals;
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

  void show() => state = true;
}

final _names = NotifierProvider<_Names, bool>(_Names.new);

class _Decided extends Notifier<bool> {
  @override
  bool build() => true;

  void forget() => state = false;
}

final _decided = NotifierProvider<_Decided, bool>(_Decided.new);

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
        substanceNamesDecidedProvider.overrideWith(
          (ref) => ref.watch(_decided),
        ),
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

  group('a schedule with the id of one that was shown', () {
    List<NotificationRequest> days(int from, int to) => [
      for (var n = from; n <= to; n++) supplement(n * 24 * 60),
    ];

    /// The one of the first day was shown, and the user took it away. The plan
    /// is then filled up, and the first new one gets the free id.
    Future<void> showFirst() async {
      await gateway().replace(days(1, 3));
      clock.advance(const Duration(days: 1, minutes: 5));
      system
        ..deliver(system.pending.keys.first)
        ..shown.clear();
    }

    testLimit('that works late does not show that one again', (tester) async {
      await showFirst();
      final gate = hang('schedule');
      final filled = ended(gateway().replace(days(2, 4)));
      await giveUp(tester);
      expect(filled(), NotificationOutcome.failed);
      gate.complete();
      await tester.pump();
      expect(system.shown, isEmpty, reason: 'the user has seen that one');
      expect(minutes(), [2880, 4320, 5760]);
      expect(state(), NotificationOutcome.done);
    });

    testLimit('that is refused and works all the same does not either, once '
        'the plan is written again', (tester) async {
      await showFirst();
      system.onAnswer = (call) {
        if (call != 'schedule') return null;
        system.onAnswer = null;
        throw const LocalNotificationsException();
      };
      expect(await gateway().replace(days(2, 4)), NotificationOutcome.failed);
      expect(minutes(), [2880]);
      await hideNames(tester);
      await tester.pump();
      expect(system.shown, isEmpty, reason: 'the user has seen that one');
      expect(minutes(), [2880, 4320, 5760]);
      expect(state(), NotificationOutcome.done);
    });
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
    final cancelled = await gateway().cancelDoseAlerts();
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
    final cancelled = ended(gateway().cancelDoseAlerts());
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

  /// Lets the system refuse the next [call], and only that one.
  void refuseOnce(String call) {
    var isRefused = false;
    system.onCall = (name) {
      if (isRefused) {
        system
          ..failing.remove(call)
          ..onCall = null;
      } else if (name == call) {
        isRefused = true;
        system.failing.add(call);
      }
      return null;
    };
  }

  group('a repair that the system refuses once is made again', () {
    /// Plan A, whose alert of 10 is set late, and plan B after it.
    Future<Completer<void>> lateAlert(WidgetTester tester) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10)]));
      await giveUp(tester);
      expect(
        await gateway().replace([redose(90), supplement(100)]),
        NotificationOutcome.unknown,
      );
      return gate;
    }

    testLimit('so an old alert goes', (tester) async {
      final gate = await lateAlert(tester);
      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      expect(minutes(), [10, 90, 100]);
      expect(state(), NotificationOutcome.failed);
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), [90, 100]);
      expect(state(), NotificationOutcome.done);
    });

    testLimit('and an old alert does not wait for the names to go', (
      tester,
    ) async {
      final gate = await lateAlert(tester);
      await hideNames(tester);
      refuseOnce('cancelFrom');
      gate.complete();
      await tester.pump();
      expect(minutes(), isEmpty);
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), [90, 100]);
      expect('${system.texts}', isNot(contains('Caffeine')));
    });

    testLimit('so a plan that a late call removed comes back', (tester) async {
      await gateway().replace([redose(10)]);
      final gate = hang('cancelPending');
      unawaited(gateway().replace([redose(20)]));
      await giveUp(tester);
      await gateway().replace([redose(90), supplement(100)]);
      refuseOnce('schedule');
      gate.complete();
      await tester.pump();
      expect(minutes(), isEmpty);
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), [90, 100]);
      expect(state(), NotificationOutcome.done);
    });

    testLimit('so names go once they are hidden', (tester) async {
      await gateway().replace([redose(10)]);
      refuseOnce('cancelFrom');
      await hideNames(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(system.texts, hasLength(1));
      expect('${system.texts}', isNot(contains('Caffeine')));
    });

    testLimit('so an old alert goes also when there is no plan', (
      tester,
    ) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10)]));
      await giveUp(tester);
      await gateway().cancelAll();
      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      expect(minutes(), [10]);
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), isEmpty);
    });

    for (final isListed in [true, false]) {
      testLimit('also when a text changes before that and there is no plan, '
          'with a list that ${isListed ? 'can' : 'cannot'} be read', (
        tester,
      ) async {
        // Without a name, so that nothing else would cancel it.
        await hideNames(tester);
        final gate = hang('schedule');
        unawaited(gateway().replace([redose(10)]));
        await giveUp(tester);
        await gateway().cancelAll();
        refuseOnce('cancelPending');
        gate.complete();
        await tester.pump();
        expect(minutes(), [10]);
        if (!isListed) system.failing.add('pendingIds');
        container.read(_names.notifier).show();
        await tester.pump(const Duration(minutes: 1));
        expect(minutes(), isEmpty);
      });
    }

    testLimit('also when the schedule works while the reply of cancelAll is on '
        'its way', (tester) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10)]));
      await giveUp(tester);
      final reply = Completer<void>();
      system.onAnswer = (name) => name == 'cancelAll' ? reply.future : null;
      unawaited(gateway().cancelAll());
      await tester.pump();
      gate.complete();
      await tester.pump();
      expect(minutes(), [10]);
      system.onAnswer = null;
      refuseOnce('cancelPending');
      reply.complete();
      await tester.pump();
      expect(minutes(), [10], reason: 'the clear was refused');
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), isEmpty);
    });

    testLimit(
      'also when a second schedule works while the reply of that cancel '
      'is on its way',
      (tester) async {
        final gates = [Completer<void>(), Completer<void>()];
        var n = 0;
        system.onCall = (name) =>
            name == 'schedule' && n < 2 ? gates[n++].future : null;
        unawaited(gateway().replace([redose(10)]));
        await giveUp(tester);
        unawaited(gateway().replace([redose(20)]));
        await giveUp(tester);
        await gateway().cancelAll();
        final reply = Completer<void>();
        system.onAnswer = (name) =>
            name == 'cancelPending' ? reply.future : null;
        gates[0].complete();
        await tester.pump();
        gates[1].complete();
        await tester.pump();
        expect(minutes(), [20]);
        system.onAnswer = null;
        refuseOnce('cancelPending');
        reply.complete();
        await tester.pump();
        await tester.pump(const Duration(minutes: 1));
        expect(minutes(), isEmpty);
      },
    );

    testLimit('also when the setting of the names is read again meanwhile', (
      tester,
    ) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10)]));
      await giveUp(tester);
      await gateway().cancelAll();
      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      expect(minutes(), [10]);
      container.read(_decided.notifier).forget();
      await tester.pump(const Duration(minutes: 1));
      expect(minutes(), isEmpty);
    });

    group('and told after the third refusal without a plan', () {
      /// An old alert that nothing could cancel, when nothing is on any more.
      Future<void> oldAlert(WidgetTester tester) async {
        final gate = hang('schedule');
        unawaited(gateway().replace([redose(10)]));
        await giveUp(tester);
        await gateway().replace([]);
        // "Turn everything off" once more: no reminder changes, so nothing
        // plans again.
        await gateway().cancelAll();
        system.failing.add('cancelPending');
        gate.complete();
        await tester.pump();
        expect(minutes(), [10]);
        for (var n = 0; n < 2; n++) {
          expect(state(), isNull, reason: 'it is tried again');
          await tester.pump(const Duration(seconds: 5));
        }
        expect(state(), NotificationOutcome.failed);
        await tester.pump(const Duration(minutes: 1));
        expect(state(), NotificationOutcome.failed);
        system.failing.clear();
      }

      testLimit('until everything is cancelled', (tester) async {
        await oldAlert(tester);
        expect(await gateway().cancelAll(), NotificationOutcome.done);
        expect(minutes(), isEmpty);
        expect(state(), isNull);
      });

      testLimit('until a plan is written', (tester) async {
        await oldAlert(tester);
        await gateway().replace([supplement(20)]);
        expect(minutes(), [20]);
        expect(state(), NotificationOutcome.done);
        await gateway().cancelAll();
        expect(state(), isNull);
      });

      testLimit('and not after a wipe', (tester) async {
        await oldAlert(tester);
        await work.stopAll();
        expect(state(), isNull);
        await system.cancelAll();
        work.release();
        await tester.pump(const Duration(minutes: 1));
        expect(state(), isNull);
      });
    });

    testLimit('also while a read is never answered', (tester) async {
      final gate = await lateAlert(tester);
      final late = hang('isAllowed');
      unawaited(gateway().permission());
      await giveUp(tester);
      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      expect(minutes(), contains(10));
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), [90, 100]);
      expect(state(), NotificationOutcome.done);
      expect(late.isCompleted, isFalse);
    });

    testLimit('but not after a newer plan, and not in a wipe', (tester) async {
      for (final isWipe in [false, true]) {
        final gate = await lateAlert(tester);
        refuseOnce('cancelPending');
        gate.complete();
        await tester.pump();
        if (isWipe) {
          unawaited(work.stopAll());
        } else {
          await gateway().replace([supplement(50)]);
        }
        await tester.pump();
        system.calls.clear();
        await tester.pump(const Duration(minutes: 1));
        expect(system.calls, isEmpty);
      }
    });

    testLimit('and not for ever', (tester) async {
      final gate = await lateAlert(tester);
      system.failing.add('cancelPending');
      gate.complete();
      await tester.pump(const Duration(minutes: 1));
      for (var n = 0; n < 20; n++) {
        await tester.pump(const Duration(seconds: 5));
      }
      final asked = system.calls.length;
      expect(state(), NotificationOutcome.failed);
      await tester.pump(const Duration(minutes: 5));
      expect(system.calls, hasLength(asked));

      // The new name of a text is a new reason, and then all is well again.
      system.failing.clear();
      refuseOnce('cancelFrom');
      await hideNames(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), [90, 100]);
      expect(state(), NotificationOutcome.done);
    });

    testLimit('and not for ever without a plan', (tester) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10)]));
      await giveUp(tester);
      await gateway().cancelAll();
      system.failing.add('cancelPending');
      system.calls.clear();
      gate.complete();
      for (var n = 0; n < 60; n++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(system.calls.where((c) => c == 'cancelPending'), hasLength(3));
    });

    testLimit('but not while another call is late: its answer does it', (
      tester,
    ) async {
      final gate = await lateAlert(tester);
      final show = hang('show');
      unawaited(gateway().show(supplement(0)));
      await giveUp(tester);
      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      system.calls.clear();
      await tester.pump(const Duration(minutes: 1));
      expect(system.calls, isEmpty);
      show.complete();
      await tester.pump();
      expect(minutes(), [90, 100]);
      expect(state(), NotificationOutcome.done);
    });

    testLimit('but not when a newer writing was already asked for', (
      tester,
    ) async {
      await gateway().replace([redose(10)]);
      final gate = Completer<void>();
      var isStuck = false;
      system
        ..failing.add('pendingIds')
        ..onCall = (_) {
          if (!isStuck) {
            isStuck = true;
            return gate.future;
          }
          if (gate.isCompleted && system.calls.last != 'cancelFrom') {
            system.failing.clear();
          }
          return null;
        };
      await hideNames(tester);
      final newer = ended(gateway().replace([redose(20)]));
      gate.complete();
      await tester.pump();
      expect(newer(), NotificationOutcome.done);
      system.calls.clear();
      await tester.pump(const Duration(minutes: 1));
      expect(system.calls, isEmpty);
    });

    testLimit('but not after a wipe that was quick', (tester) async {
      final gate = await lateAlert(tester);
      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      unawaited(work.stopAll());
      await tester.pump();
      work.release();
      system.calls.clear();
      await tester.pump(const Duration(minutes: 1));
      expect(system.calls, isEmpty);
    });
  });

  testLimit('a plan written since three repairs failed is repaired again', (
    tester,
  ) async {
    // Read by nobody who waits: its answer comes last.
    final old = hang('isAllowed');
    unawaited(gateway().permission());
    await tester.pump(limit);
    final show = Completer<void>();
    system.onCall = (call) => call == 'show' ? show.future : null;
    unawaited(gateway().show(redose(0)));
    await tester.pump(limit);
    await gateway().replace([redose(90)]);
    system.failing.add('cancelPending');
    for (var n = 0; n < 3; n++) {
      final gate = hang('pendingIds');
      unawaited(gateway().permission());
      unawaited(gateway().cancelDoseAlerts());
      await tester.pump(limit);
      gate.complete();
      await tester.pump(limit);
    }
    system.failing.clear();
    await gateway().replace([redose(90)]);
    old.complete();
    show.complete();
    await tester.pump();
    expect(minutes(), [90]);
    expect(state(), NotificationOutcome.done);
  });

  testLimit('without the permission nothing is certain while a call is late', (
    tester,
  ) async {
    final gate = hang('schedule');
    unawaited(gateway().replace([redose(10)]));
    await giveUp(tester);
    system.allowed = false;
    expect(await gateway().replace([redose(20)]), NotificationOutcome.unknown);
    expect(state(), NotificationOutcome.unknown);
    gate.complete();
    await tester.pump();
    expect(system.pending, isEmpty);
    expect(state(), NotificationOutcome.notAllowed);
  });

  testLimit('a refused plan is told, also when one shown at once was unknown', (
    tester,
  ) async {
    hang('show');
    unawaited(gateway().show(supplement(0)));
    await giveUp(tester);
    system.failing.add('schedule');
    expect(
      await gateway().replace([supplement(0), redose(10)]),
      NotificationOutcome.failed,
    );
  });

  group('a removal that is answered and not done', () {
    testLimit('of a plan is not taken for done', (tester) async {
      await gateway().replace([redose(10), redose(15)]);
      system.ignoring.add('cancelPending');
      expect(await gateway().replace([redose(20)]), NotificationOutcome.failed);
      system.ignoring.clear();
      expect(await gateway().replace([redose(20)]), NotificationOutcome.done);
      expect(minutes(), [20]);
    });

    testLimit('of a plan without the permission neither', (tester) async {
      await gateway().replace([redose(10)]);
      system
        ..allowed = false
        ..ignoring.add('cancelPending');
      expect(await gateway().replace([redose(20)]), NotificationOutcome.failed);
    });

    testLimit('of a redose alert has everything written again', (tester) async {
      await gateway().replace([redose(10), supplement(20)]);
      system.ignoring.add('cancel');
      expect(await gateway().cancelDoseAlerts(), NotificationOutcome.failed);
      await tester.pump();
      await tester.pump();
      expect(minutes(), [20]);
      expect(state(), NotificationOutcome.done);
    });

    testLimit('that takes the new plan with it is seen too', (tester) async {
      var removes = true;
      system.onAnswer = (call) {
        if (call == 'schedule' && removes) system.pending.clear();
        return null;
      };
      expect(await gateway().replace([redose(20)]), NotificationOutcome.failed);
      removes = false;
      expect(await gateway().replace([redose(20)]), NotificationOutcome.done);
    });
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

    testLimit('and ends in the next journal takes no old alert there for '
        'cancelled', (tester) async {
      final gate = hang('schedule');
      unawaited(gateway().replace([redose(10)]));
      await giveUp(tester);
      var hasEnded = false;
      unawaited(gateway().stop().then((_) => hasEnded = true));
      unawaited(work.stopAll());
      await tester.pump(work.timeout);
      await system.cancelAll();
      work.release();
      expect(hasEnded, isFalse);

      refuseOnce('cancelPending');
      gate.complete();
      await tester.pump();
      expect(hasEnded, isTrue);
      expect(minutes(), [10], reason: 'the clear was refused');
      await tester.pump(const Duration(seconds: 5));
      expect(minutes(), isEmpty);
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

  // Calls that are late before or after their effect, refused, or answered
  // only at the end, between plans, shows, cancels, hidden names and wipes.
  // The seeds are fixed, so a failure can be repeated.
  for (var part = 0; part < 4; part++) {
    testLimit('random sequences, part $part', (tester) async {
      var settledWell = 0;
      const sequences = 150;
      for (var n = 0; n < sequences; n++) {
        final seed = part * sequences + n;
        final random = Random(seed);
        final sequence = _Sequence(random, start);
        try {
          for (var step = 0; step < 12; step++) {
            sequence.step();
            await tester.pump(Duration(seconds: random.nextInt(9)));
          }
          sequence.calm();
          for (var wait = 0; wait < 30; wait++) {
            await tester.pump(const Duration(seconds: 3));
          }
          expect(sequence.lies, isEmpty, reason: 'seed $seed: a false done');
          // Three refusals in a row end the repairs, and the state says so.
          // In every other case nothing old is left and nothing is missing.
          if (sequence.state != NotificationOutcome.failed) {
            settledWell++;
            expect(
              sequence.pending,
              sequence.expected,
              reason: 'seed $seed: ${sequence.state} ${sequence.log.reversed}',
            );
            expect(sequence.state, isNot(NotificationOutcome.unknown));
          }
          // Whatever happened, a new plan puts everything right.
          expect(await sequence.replace(), NotificationOutcome.done);
          expect(sequence.pending, sequence.expected, reason: 'seed $seed');
        } finally {
          sequence.container.dispose();
        }
      }
      expect(settledWell, greaterThan(sequences * 9 ~/ 10));
    });
  }
}

/// One gateway over a system that misbehaves at random, and what should be
/// pending in the end.
class _Sequence {
  new(this._random, this._start) {
    container = ProviderContainer(
      overrides: [
        localNotificationsProvider.overrideWithValue(_system),
        clockProvider.overrideWithValue(FixedClock(_start)),
        workInFlightProvider.overrideWithValue(_work),
        hideSubstanceNamesSettingProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        languagePreferenceSettingProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        substanceNamesDecidedProvider.overrideWith(
          (ref) => ref.watch(_decided),
        ),
        substanceNamesVisibleProvider.overrideWith((ref) => ref.watch(_names)),
      ],
    );
    _gateway = container.read(notificationGatewayProvider.notifier);
    _system
      ..onCall = ((call) {
        _system.failing.clear();
        if (_isCalm || _random.nextInt(100) < 70) return null;
        if (_random.nextBool()) {
          _system.failing.add(call);
          return null;
        }
        return _wait();
      })
      ..onAnswer = (_) => _isCalm || _random.nextInt(100) < 92 ? null : _wait();
  }

  final Random _random;
  final DateTime _start;
  final _system = FakeLocalNotifications();
  final _work = WorkInFlight();
  final _never = Completer<void>();
  late final ProviderContainer container;
  late final NotificationGateway _gateway;
  bool _isCalm = false;
  int _asked = 0;

  /// The minutes of the alerts that should be pending.
  Set<int> expected = {};

  /// Each `done` that was not true.
  final lies = <String>[];

  /// What was asked.
  final log = <String>[];

  NotificationOutcome? get state => container.read(notificationGatewayProvider);

  Set<int> get pending => {
    for (final (_, at) in _system.pending.values)
      at.difference(_start).inMinutes,
  };

  /// Up to 20 seconds, or until [calm].
  Future<void> _wait() => _random.nextInt(4) == 0
      ? _never.future
      : Future.delayed(Duration(seconds: 1 + _random.nextInt(20)), () {});

  /// Ends every wait: from now on the system answers at once.
  void calm() {
    _isCalm = true;
    _system.failing.clear();
    if (!_never.isCompleted) _never.complete();
  }

  /// A plan of alerts that no other plan has.
  Future<NotificationOutcome> replace() async {
    final asked = ++_asked;
    final plan = {
      for (var n = 0; n < 1 + _random.nextInt(3); n++) asked * 10 + n,
    };
    expected = plan;
    log.add('replace $plan');
    final outcome = await _gateway.replace([
      for (final minute in plan)
        NotificationRequest(
          PlannedNotification(
            at: _start.add(Duration(minutes: minute)),
            kind: ReminderKind.redose,
            reminderId: 'r',
            substanceRef: 'Caffeine',
          ),
          name: 'Caffeine',
        ),
    ]);
    // Refused by a wipe that began before or meanwhile.
    if (asked == _asked && outcome == NotificationOutcome.held) expected = {};
    if (asked == _asked &&
        outcome == NotificationOutcome.done &&
        !setEquals(pending, plan)) {
      lies.add('$plan: $pending');
    }
    return outcome;
  }

  void step() {
    switch (_random.nextInt(10)) {
      case < 5:
        unawaited(replace());
      case 5:
        log.add('show');
        unawaited(
          _gateway.show(
            NotificationRequest(
              PlannedNotification(
                at: _start,
                kind: ReminderKind.frequency,
                reminderId: 'f',
                substanceRef: 'Caffeine',
              ),
              name: 'Caffeine',
            ),
          ),
        );
      case 6:
        _asked++;
        expected = {};
        log.add('cancelDoseAlerts');
        unawaited(_gateway.cancelDoseAlerts());
      case 7:
        _asked++;
        expected = {};
        log.add('cancelAll');
        unawaited(_gateway.cancelAll().then((_) => replace()));
      case 8:
        log.add('hide');
        container.read(_names.notifier).hide();
      default:
        unawaited(_wipe());
    }
  }

  /// As the wipe does: it ends unfinished when a call stays open, and then
  /// starts again with the next plan.
  Future<void> _wipe() async {
    _asked++;
    expected = {};
    log.add('wipe');
    await _work.stopAll();
    try {
      await _system.cancelAll();
    } on LocalNotificationsUnanswered catch (error) {
      // The wipe is not over before that.
      await error.answer;
    } on LocalNotificationsException {
      // The next start repeats it.
    }
    _work.release();
    await replace();
  }
}
