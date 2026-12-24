// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/reminders/domain/reminder_planner.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';

/// The gateway between a plan and the system
/// (docs/adr/0055-notification-delivery.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime.utc(2026, 12, 23, 12);
  const experienceId = '0198c0de-0000-7000-8000-000000000001';
  late FakeLocalNotifications system;
  late FixedClock clock;
  late AppDatabase db;
  late WorkInFlight work;
  late ProviderContainer container;

  Future<void> settled() => pumpEventQueue(times: 100);

  NotificationGateway gateway() =>
      container.read(notificationGatewayProvider.notifier);

  /// A new process over the same system and database.
  Future<void> startApp() async {
    work = WorkInFlight(timeout: const Duration(milliseconds: 50));
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        localNotificationsProvider.overrideWithValue(system),
        clockProvider.overrideWithValue(clock),
        workInFlightProvider.overrideWithValue(work),
      ],
    );
    gateway();
    await settled();
  }

  Future<void> hideNames({bool hide = true}) => container
      .read(settingsRepositoryProvider)
      .write(SettingKey.hideSubstanceNames, hide);

  setUp(() async {
    system = FakeLocalNotifications();
    clock = FixedClock(start);
    db = openTestDatabase();
    await startApp();
    system.calls.clear();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  NotificationRequest redose(int minutes, {String name = 'Caffeine'}) =>
      NotificationRequest(
        PlannedNotification(
          at: start.add(Duration(minutes: minutes)),
          kind: ReminderKind.redose,
          reminderId: 'r',
          experienceId: experienceId,
          substanceRef: name,
        ),
        name: name,
      );

  List<int> minutes() => [
    for (final (_, at) in system.pending.values) at.difference(start).inMinutes,
  ]..sort();

  test('reads nothing but the state at start, and never asks', () async {
    container.dispose();
    system.calls.clear();
    await startApp();
    expect(system.calls.toSet(), {'pendingIds'});
  });

  test(
    'a plan replaces everything pending, and leaves what is shown',
    () async {
      expect(
        await gateway().replace([redose(10), redose(20)]),
        NotificationOutcome.done,
      );
      expect(minutes(), [10, 20]);
      final first = system.pending.entries.firstWhere(
        (e) => e.value.$2 == start.add(const Duration(minutes: 10)),
      );
      clock.advance(const Duration(minutes: 11));
      system.deliver(first.key);

      expect(
        await gateway().replace([redose(30), redose(40)]),
        NotificationOutcome.done,
      );
      expect(minutes(), [30, 40]);
      expect(system.shown, hasLength(1));
      expect(system.pending.keys, isNot(contains(first.key)));
    },
  );

  test('gives at most 64, the nearest first', () async {
    await gateway().replace([for (var n = 100; n > 0; n--) redose(n)]);
    expect(minutes(), [for (var n = 1; n <= 64; n++) n]);
  });

  test('links to the experience, and a payload holds nothing else', () async {
    await gateway().replace([redose(10)]);
    expect(
      system.pending.values.single.$1.link?.text,
      'experience:$experienceId',
    );
  });

  test('runs never overlap, and the last plan wins', () async {
    final gate = Completer<void>();
    system.onCall = (call) => call == 'schedule' ? gate.future : null;
    final first = gateway().replace([redose(1), redose(2), redose(3)]);
    await settled();
    final second = gateway().replace([redose(50)]);
    final third = gateway().replace([redose(60)]);
    await settled();
    expect(system.calls.where((c) => c == 'cancelPending'), hasLength(1));

    gate.complete();
    expect(await first, NotificationOutcome.superseded);
    expect(await second, NotificationOutcome.superseded);
    expect(await third, NotificationOutcome.done);
    expect(minutes(), [60]);
  });

  test(
    'what is due is shown at once, also when a newer plan follows',
    () async {
      final first = gateway().replace([redose(0), redose(10)]);
      final second = gateway().replace([redose(20)]);
      await first;
      expect(await second, NotificationOutcome.done);
      expect(system.shown, hasLength(1));
      expect(minutes(), [20]);
    },
  );

  test(
    'one that comes due while the plan is written is shown, not lost',
    () async {
      system.onCall = (call) {
        if (call == 'cancelPending') clock.advance(const Duration(minutes: 15));
        return null;
      };
      await gateway().replace([redose(10), redose(20)]);
      expect(system.shown, hasLength(1));
      expect(minutes(), [20]);
    },
  );

  test('two shown at once do not take the place of each other', () async {
    await gateway().replace([redose(10)]);
    await gateway().show(redose(0, name: 'A'));
    await gateway().show(redose(0, name: 'B'));
    expect(system.shown, hasLength(2));
    expect(system.shown.keys, isNot(contains(system.pending.keys.single)));
  });

  test('cancels everything, and nothing comes back', () async {
    await gateway().replace([redose(0), redose(10)]);
    expect(await gateway().cancelAll(), NotificationOutcome.done);
    await hideNames();
    await settled();
    expect(system.texts, isEmpty);
  });

  group('names', () {
    test('hidden, they are in nothing pending or shown any more', () async {
      await gateway().replace([redose(0), redose(10)]);
      expect(system.texts, everyElement(contains('Caffeine')));

      await hideNames();
      await settled();
      expect('${system.texts}', isNot(contains('Caffeine')));
      expect(minutes(), [10]);

      await hideNames(hide: false);
      await settled();
      expect(system.texts, [contains('Caffeine')]);
    });

    test(
      'hidden while a plan is written, they end in no notification',
      () async {
        var hidden = false;
        system.onCall = (call) async {
          if (call != 'schedule' || hidden) return;
          hidden = true;
          await hideNames();
          await settled();
        };
        await gateway().replace([redose(10), redose(20)]);
        await settled();
        expect(minutes(), [10, 20]);
        expect('${system.texts}', isNot(contains('Caffeine')));
      },
    );

    test('an app that ended before it removed them does so at the next '
        'start, and keeps the neutral ones', () async {
      await gateway().replace([redose(0), redose(10)]);
      await gateway().show(redose(0, name: ''));
      container.dispose();
      await storeSetting(db, 'privacy.hideSubstanceNames', 'true');
      expect(system.texts, contains(contains('Caffeine')));

      await startApp();
      expect(system.texts, hasLength(1));
      expect(system.texts.single, isNot(contains('Caffeine')));
    });

    test('visible, a start removes nothing', () async {
      await gateway().replace([redose(0), redose(10)]);
      container.dispose();
      system.calls.clear();
      await startApp();
      expect(system.texts, hasLength(2));
      expect(system.calls, isNot(contains('cancel')));
    });

    test('hidden, a hydration text goes too, also one on show', () async {
      NotificationRequest hydration(int minutes) => NotificationRequest(
        PlannedNotification(
          at: start.add(Duration(minutes: minutes)),
          kind: ReminderKind.hydration,
          reminderId: 'h',
        ),
      );
      await gateway().replace([hydration(0), hydration(10)]);
      expect(system.texts, everyElement(contains('water')));

      await hideNames();
      await settled();
      expect(system.shown, isEmpty);
      expect(system.texts, hasLength(1));
      expect(system.texts.single, isNot(contains('water')));
    });

    test('that cannot be read are hidden', () async {
      await gateway().replace([redose(0), redose(10)]);
      await db.customStatement('DROP TABLE setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
      await settled();
      expect('${system.texts}', isNot(contains('Caffeine')));
      expect(minutes(), [10]);
    });

    test('not read yet are hidden in what is written, and removed from '
        'nothing on show', () async {
      await gateway().show(redose(0, name: 'Before'));
      container.dispose();
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localNotificationsProvider.overrideWithValue(system),
          clockProvider.overrideWithValue(clock),
          hideSubstanceNamesSettingProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
      );
      await gateway().replace([redose(0), redose(10)]);
      await settled();
      expect(system.texts, hasLength(3));
      expect(system.texts, contains(contains('Before')));
      expect('${system.texts}', isNot(contains('Caffeine')));
    });

    test('a late one that is still pending is shown when it is rewritten, '
        'and one that was shown does not come twice', () async {
      await gateway().replace([redose(10), redose(20), redose(30)]);
      final ids = system.pending.keys.toList();
      clock.advance(const Duration(minutes: 25));
      system.deliver(ids.first);

      await hideNames();
      await settled();
      expect(system.shown, hasLength(1));
      expect(minutes(), [30]);
    });
  });

  group('results', () {
    test('without the permission nothing is given to the system', () async {
      await gateway().replace([redose(10)]);
      system.allowed = false;
      expect(
        await gateway().replace([redose(0), redose(20)]),
        NotificationOutcome.notAllowed,
      );
      expect(system.texts, isEmpty);
      expect(await gateway().permission(), NotificationPermission.notAllowed);
    });

    test('a refusal of the system is typed, and the next plan works', () async {
      for (final call in ['cancelPending', 'isAllowed', 'schedule']) {
        system.failing.add(call);
        expect(
          await gateway().replace([redose(10)]),
          NotificationOutcome.failed,
          reason: call,
        );
        system.failing.clear();
        expect(
          await gateway().replace([redose(10)]),
          NotificationOutcome.done,
          reason: call,
        );
      }
      system.failing.add('show');
      expect(await gateway().show(redose(0)), NotificationOutcome.failed);
    });

    test('an unexpected error is typed too, and stops no later run', () async {
      system.onCall = (call) => throw StateError('Caffeine');
      expect(await gateway().replace([redose(10)]), NotificationOutcome.failed);
      system.onCall = null;
      expect(await gateway().replace([redose(10)]), NotificationOutcome.done);
    });

    test('the permission is read and asked for, or unknown', () async {
      expect(await gateway().permission(), NotificationPermission.allowed);
      expect(system.calls, isNot(contains('ask')));
      expect(await gateway().askPermission(), NotificationPermission.allowed);
      expect(system.calls.last, 'ask');
      system.failing.addAll(['isAllowed', 'ask']);
      expect(await gateway().permission(), NotificationPermission.unknown);
      expect(await gateway().askPermission(), NotificationPermission.unknown);
    });
  });

  group('the wipe', () {
    test('waits for the run under way, which gives nothing more', () async {
      final gate = Completer<void>();
      system.onCall = (call) => call == 'schedule' ? gate.future : null;
      final plan = gateway().replace([redose(10), redose(20)]);
      final queued = gateway().show(redose(0));
      await settled();
      var ended = false;
      final stopped = work.stopAll().then((all) => ended = all);
      await settled();
      expect(ended, isFalse);

      gate.complete();
      await stopped;
      expect(ended, isTrue);
      expect(await plan, NotificationOutcome.held);
      expect(await queued, NotificationOutcome.held);
      expect(system.calls.where((c) => c == 'schedule'), hasLength(1));
    });

    test('that waits too long for it does not count it as ended', () async {
      final gate = Completer<void>();
      system.onCall = (call) => call == 'schedule' ? gate.future : null;
      unawaited(gateway().replace([redose(10)]));
      final queued = gateway().show(redose(0));
      await settled();
      expect(await work.stopAll(), isFalse);

      // Over before the call returns: what was asked before it stays out.
      work.release();
      gate.complete();
      expect(await queued, NotificationOutcome.held);
      expect(system.shown, isEmpty);
    });

    test('holds back every request', () async {
      await work.stopAll();
      system.calls.clear();
      expect(await gateway().replace([redose(10)]), NotificationOutcome.held);
      expect(await gateway().show(redose(0)), NotificationOutcome.held);
      expect(await gateway().cancelAll(), NotificationOutcome.held);
      await hideNames();
      await settled();
      expect(system.calls, isEmpty);
    });

    test('forgets the plan, also what it had not written yet: nothing of the '
        'old journal comes back', () async {
      final gate = Completer<void>();
      system.onCall = (call) => call == 'schedule' ? gate.future : null;
      final plan = gateway().replace([redose(10), redose(20)]);
      await settled();
      final stopped = work.stopAll();
      gate.complete();
      expect(await stopped, isTrue);
      expect(await plan, NotificationOutcome.held);
      await system.cancelAll();
      work.release();
      await hideNames();
      await settled();
      expect(system.texts, isEmpty);
    });
  });
}
