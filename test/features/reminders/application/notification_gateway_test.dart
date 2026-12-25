// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:ui' show Locale;

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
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
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';

final _open = Provider<bool>((ref) => true);

class _OpensLater extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;
  void close() => state = false;
}

final _opensLater = NotifierProvider<_OpensLater, bool>(_OpensLater.new);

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

  NotificationRequest supplement(int minutes, {String reminderId = 's'}) =>
      NotificationRequest(
        PlannedNotification(
          at: start.add(Duration(minutes: minutes)),
          kind: ReminderKind.supplement,
          reminderId: reminderId,
        ),
      );

  List<int> minutes() => [
    for (final (_, at) in system.pending.values) at.difference(start).inMinutes,
  ]..sort();

  test('reads nothing but the state at start, and never asks', () async {
    container.dispose();
    system.calls.clear();
    await startApp();
    expect(system.calls.toSet(), {'pendingIds'});
    expect(system.calls, isNot(contains('ask')));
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

  test(
    'a link that cannot be made is left out, not the notification',
    () async {
      final outcome = await gateway().replace([
        NotificationRequest(
          PlannedNotification(
            at: start.add(const Duration(minutes: 10)),
            kind: ReminderKind.redose,
            reminderId: 'r',
            experienceId: 'not-an-id',
            substanceRef: 'Caffeine',
          ),
          name: 'Caffeine',
        ),
      ]);
      expect(outcome, NotificationOutcome.done);
      expect(system.pending.values.single.$1.link, isNull);
    },
  );

  test(
    'a neutral text links to nothing: an id tells when it was made',
    () async {
      await hideNames();
      await settled();
      await gateway().replace([redose(0), redose(10)]);
      expect(system.shown.values.single.link, isNull);
      expect(system.pending.values.single.$1.link, isNull);
    },
  );

  test(
    'an alarm the plugin never listed goes when a plan is replaced',
    () async {
      await gateway().replace([redose(10), redose(20)]);
      // Not the first id: the next plan takes that one again.
      system.unlist(system.pending.keys.last);
      await gateway().replace([redose(30)]);
      expect(system.unlisted, isEmpty);
      expect(minutes(), [30]);
    },
  );

  test('follows the language of the app and of the device', () async {
    await gateway().replace([redose(10)]);
    final english = system.texts.single;
    await container
        .read(settingsRepositoryProvider)
        .write(SettingKey.languagePreference, LanguagePreference.es);
    await settled();
    expect(system.texts.single, isNot(english));
    expect(system.texts.single, contains('Caffeine'));

    await container
        .read(settingsRepositoryProvider)
        .write(SettingKey.languagePreference, LanguagePreference.system);
    await settled();
    expect(system.texts.single, english);
    final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher
      ..localesTestValue = const [Locale('es')];
    addTearDown(dispatcher.clearLocalesTestValue);
    await settled();
    expect(system.texts.single, isNot(english));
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
    expect((system.wiped, system.channel), (false, 'Reminders'));
    await hideNames();
    await settled();
    expect(system.texts, isEmpty);
  });

  /// A new process that never learns the language, so that nothing but the
  /// names can start a run; the database opens when [isOpen] says so.
  Future<void> startQuietly(
    ProviderListenable<bool> isOpen, {
    Stream<SettingRead<bool>>? setting,
  }) async {
    container.dispose();
    work = WorkInFlight(timeout: const Duration(milliseconds: 50));
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWith(
          (ref) => ref.watch(isOpen) ? db : throw StateError('not open'),
        ),
        localNotificationsProvider.overrideWithValue(system),
        clockProvider.overrideWithValue(clock),
        workInFlightProvider.overrideWithValue(work),
        languagePreferenceSettingProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        if (setting != null)
          hideSubstanceNamesSettingProvider.overrideWith((ref) => setting),
      ],
    );
  }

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
      expect(system.calls, isNot(contains('cancelFrom')));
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

    test('left in an alarm the plugin never listed are removed too', () async {
      await gateway().replace([redose(10)]);
      expect(system.texts.single, contains('Caffeine'));
      final id = system.pending.keys.single;
      system.unlist(id);
      container.dispose();
      await storeSetting(db, 'privacy.hideSubstanceNames', 'true');

      await startApp();
      expect(system.unlisted, isEmpty);
      await gateway().replace([redose(10)]);
      expect('${system.texts}', isNot(contains('Caffeine')));
    });

    test('go although the list of what is pending cannot be read, which the '
        'next run makes up for', () async {
      await gateway().replace([redose(10)]);
      await gateway().show(redose(0));
      system.failing.add('pendingIds');
      await hideNames();
      await settled();
      expect(system.texts, isEmpty);

      system.failing.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(minutes(), [10], reason: 'it was cancelled, not shown');
      expect('${system.texts}', isNot(contains('Caffeine')));
    });

    test('that cannot be removed make the run fail', () async {
      await gateway().replace([redose(10)]);
      system.failing.add('cancelFrom');
      await hideNames();
      await settled();
      expect(await gateway().replace([redose(10)]), NotificationOutcome.failed);

      system.failing.clear();
      expect(await gateway().replace([redose(10)]), NotificationOutcome.done);
      expect('${system.texts}', isNot(contains('Caffeine')));
    });

    test(
      'are neither written nor removed before the setting is read',
      () async {
        await gateway().replace([redose(0), redose(10)]);
        await startQuietly(_open, setting: const Stream.empty());
        system.calls.clear();
        expect(
          await gateway().replace([redose(20)]),
          NotificationOutcome.waiting,
        );
        await settled();
        expect(system.calls, isEmpty);
        expect(system.texts, everyElement(contains('Caffeine')));

        // One that is due does not wait, but it has no name.
        await gateway().show(redose(0));
        expect(system.shown, hasLength(2));
        expect(system.shown.values.last.body, isNot(contains('Caffeine')));
      },
    );

    for (final hidden in [false, true]) {
      test('wait for the launch, then go only if hidden: $hidden', () async {
        await gateway().replace([redose(0), redose(10)]);
        await storeSetting(db, 'privacy.hideSubstanceNames', '$hidden');
        await startQuietly(_opensLater);
        system.calls.clear();
        gateway();
        await settled();
        expect(system.calls, isEmpty, reason: 'the database is not open');
        expect(system.texts, hasLength(2));

        container.read(_opensLater.notifier).open();
        await settled();
        expect(system.texts, hasLength(hidden ? 0 : 2));
        expect(system.calls.contains('cancelFrom'), hidden);
      });
    }

    test('hidden before the gateway is built go at once', () async {
      await gateway().replace([redose(0), redose(10)]);
      await storeSetting(db, 'privacy.hideSubstanceNames', 'true');
      await startQuietly(_open);
      container.listen(substanceNamesDecidedProvider, (_, _) {});
      await settled();
      expect(container.read(substanceNamesDecidedProvider), isTrue);
      expect(system.texts, hasLength(2));

      gateway();
      await settled();
      expect(system.texts, isEmpty);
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

  group('a plan that the system has', () {
    List<NotificationRequest> upTo(int last) => [
      for (var n = 1; n <= last; n++) redose(n * 10),
    ];

    test('holds while what is to come is the same', () async {
      expect(gateway().holds([]), isFalse, reason: 'there is none yet');
      await gateway().replace(upTo(3));
      expect(gateway().holds(upTo(3)), isTrue);
      expect(gateway().holds(upTo(2)), isFalse);
      expect(gateway().holds(upTo(4)), isFalse);
      expect(gateway().holds([...upTo(2), redose(30, name: 'x')]), isFalse);

      clock.advance(const Duration(minutes: 15));
      expect(gateway().holds(upTo(3).sublist(1)), isTrue);
      expect(gateway().holds(upTo(3)), isFalse);
    });

    test(
      'holds with later ones to add while half of the places are taken',
      () async {
        List<NotificationRequest> upTo(int last) => [
          for (var n = 1; n <= last; n++) supplement(n * 10),
        ];
        await gateway().replace(upTo(32));
        expect(gateway().holds(upTo(40)), isTrue);
        expect(gateway().holds([supplement(1), ...upTo(40)]), isFalse);
        await gateway().replace(upTo(31));
        expect(gateway().holds(upTo(40)), isFalse);
      },
    );

    test('does not hold when an alert about a dose is one of the later ones: '
        'a dose planned months ahead is written at once', () async {
      final supplements = [
        for (var n = 1; n <= 40; n++) supplement(n * 24 * 60),
      ];
      await gateway().replace(supplements);
      expect(gateway().holds([...supplements, redose(90 * 24 * 60)]), isFalse);
    });

    test('holds with later ones to add for 12 hours after it was filled, and '
        'for as long as it likes with none', () async {
      List<NotificationRequest> days(int from, int to) => [
        for (var n = from; n <= to; n++) supplement(n * 24 * 60),
      ];
      await gateway().replace(days(1, 40));
      clock.advance(const Duration(hours: 11, minutes: 59));
      expect(gateway().holds(days(1, 41)), isTrue);
      clock.advance(const Duration(minutes: 1));
      expect(gateway().holds(days(1, 41)), isFalse);
      expect(gateway().holds(days(1, 40)), isTrue);
      await gateway().replace(days(1, 41));
      expect(gateway().holds(days(1, 42)), isTrue);
    });

    test('that gets later ones loses none that is due and not shown yet, and '
        'shows none twice', () async {
      await gateway().replace(upTo(3));
      clock.advance(const Duration(minutes: 25));
      system.deliver(system.pending.keys.first);
      expect(system.shown, hasLength(1));
      await gateway().replace(upTo(5).sublist(2));
      expect(system.shown, hasLength(2), reason: 'the one of 20 minutes');
      expect(minutes(), [30, 40, 50]);

      system.shown.clear();
      clock.advance(const Duration(minutes: 1));
      await gateway().replace(upTo(6).sublist(2));
      expect(system.shown, isEmpty);
      expect(minutes(), [30, 40, 50, 60]);
    });

    test('that gets later ones shows one once that the system shows while the '
        'old plan is cancelled', () async {
      await gateway().replace(upTo(2));
      clock.advance(const Duration(minutes: 15));
      final due = system.pending.keys.first;
      system.onCall = (call) {
        if (call == 'cancelPending') system.deliver(due);
        return null;
      };
      await gateway().replace(upTo(3).sublist(1));
      expect(system.shown.keys, [due]);
      expect(minutes(), [20, 30]);
      expect(gateway().holds(upTo(3).sublist(1)), isTrue);
    });

    test('shows that one once also when the run fails after that', () async {
      await gateway().replace(upTo(2));
      clock.advance(const Duration(minutes: 15));
      final due = system.pending.keys.first;
      system.onCall = (call) {
        if (call != 'cancelPending') return null;
        system
          ..onCall = null
          ..deliver(due)
          ..failing.add('isAllowed');
        return null;
      };
      expect(
        await gateway().replace(upTo(3).sublist(1)),
        NotificationOutcome.failed,
      );
      system.failing.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(system.shown.keys, [due]);
      expect(minutes(), [20, 30]);
    });

    test('that is replaced while the system refuses to cancel the old one '
        'shows one once that comes from the old one', () async {
      await gateway().replace(upTo(2));
      final old = system.pending.keys.first;
      system.failing.add('cancelPending');
      expect(await gateway().replace(upTo(3)), NotificationOutcome.failed);
      clock.advance(const Duration(minutes: 15));
      system
        ..deliver(old)
        ..failing.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(system.shown.keys, [old]);
      expect(minutes(), [20, 30]);
    });

    test('that a failed run cancelled does not take one shown at once for its '
        'own', () async {
      await gateway().replace(upTo(2));
      system.onCall = (call) {
        if (call == 'cancelPending') system.failing.add('isAllowed');
        return null;
      };
      expect(await gateway().replace(upTo(3)), NotificationOutcome.failed);
      system
        ..onCall = null
        ..failing.clear();
      clock.advance(const Duration(minutes: 15));
      await gateway().show(redose(15, name: 'MDMA'));
      expect(system.shown, hasLength(1));
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(system.shown, hasLength(2), reason: 'the one of 10 minutes too');
      expect(minutes(), [20, 30]);
    });

    test('that gets later ones shows only those due within the last day, also '
        'when the clock was set far ahead', () async {
      List<NotificationRequest> days(int from, int to) => [
        for (var n = from; n <= to; n++) redose(n * 24 * 60),
      ];
      await gateway().replace(days(1, 64));
      clock.advance(const Duration(days: 365, minutes: -1));
      await gateway().replace(days(365, 428));
      expect(system.shown, isEmpty);
      expect(system.pending, hasLength(64));

      clock.advance(const Duration(days: 1));
      await gateway().replace(days(366, 429));
      expect(system.shown, hasLength(1), reason: 'a minute less than a day');
    });

    test(
      'that gets later ones drops a due one whose reminder is off',
      () async {
        await gateway().replace([supplement(10)]);
        clock.advance(const Duration(minutes: 15));
        await gateway().replace([supplement(30, reminderId: 'other')]);
        expect(system.shown, isEmpty);
        expect(minutes(), [30]);
      },
    );

    test('that gets later ones shows a due alert about a dose, also when it '
        'was the last of its kind', () async {
      await gateway().replace([redose(10)]);
      clock.advance(const Duration(minutes: 15));
      await gateway().replace([supplement(30)]);
      expect(system.shown, hasLength(1));
      expect(minutes(), [30]);
    });

    test('does not hold when it was not written, or was forgotten', () async {
      system.allowed = false;
      await gateway().replace(upTo(1));
      expect(gateway().holds(upTo(1)), isFalse);
      system.allowed = true;
      await gateway().replace(upTo(1));
      system.failing.add('schedule');
      await hideNames();
      await settled();
      expect(gateway().holds(upTo(1)), isFalse);
      system.failing.clear();
      await gateway().replace(upTo(1));
      expect(gateway().holds(upTo(1)), isTrue);
      await gateway().stop();
      expect(gateway().holds(upTo(1)), isFalse);
    });

    test('that is empty asks nothing about the permission', () async {
      system.allowed = false;
      await gateway().replace(upTo(1));
      system.calls.clear();
      expect(await gateway().replace([]), NotificationOutcome.done);
      expect(system.calls, isNot(contains('isAllowed')));
      expect(gateway().holds([]), isTrue);
    });
  });

  group('the redose alerts that may be outdated', () {
    NotificationRequest supplement(int minutes) => NotificationRequest(
      PlannedNotification(
        at: start.add(Duration(minutes: minutes)),
        kind: ReminderKind.supplement,
        reminderId: 's',
      ),
      name: 'Magnesium',
    );
    final plan = [supplement(10), redose(20), supplement(30), redose(40)];

    test('go, a late one too, and the rest and what is shown stay', () async {
      await gateway().replace([redose(0), ...plan]);
      system.calls.clear();
      clock.advance(const Duration(minutes: 25));
      expect(await gateway().cancelDoseAlerts(), NotificationOutcome.done);
      expect(minutes(), [10, 30]);
      expect(system.shown, hasLength(1));
      expect(system.calls, ['pendingIds', 'cancel', 'pendingIds']);
      expect(await gateway().cancelDoseAlerts(), NotificationOutcome.done);
      expect(system.calls, hasLength(3), reason: 'there is none left');
    });

    test('that was shown stays on show, and so does what has its id', () async {
      await gateway().replace(plan);
      final first = system.pending.entries
          .firstWhere((e) => e.value.$2 == redose(20).planned.at)
          .key;
      clock.advance(const Duration(minutes: 25));
      system.deliver(first);
      await gateway().cancelDoseAlerts();
      expect(system.shown.keys, [first]);

      // Dismissed, and its id is taken again when the texts are written.
      await gateway().replace([redose(30), supplement(50)]);
      final taken = system.pending.entries
          .firstWhere((e) => e.value.$2 == redose(30).planned.at)
          .key;
      clock.advance(const Duration(minutes: 10));
      system
        ..deliver(taken)
        ..shown.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(system.pending.keys, contains(taken));
      await gateway().cancelDoseAlerts();
      expect(minutes(), [50]);
    });

    test('do not come back with a new text', () async {
      await gateway().replace(plan);
      await gateway().cancelDoseAlerts();
      await hideNames();
      await settled();
      expect(minutes(), [10, 30]);
    });

    test('are written again by the same plan', () async {
      final long = [for (var n = 1; n <= 40; n++) supplement(n), redose(50)];
      await gateway().replace(long);
      expect(gateway().holds(long), isTrue);
      await gateway().cancelDoseAlerts();
      expect(gateway().holds(long), isFalse);
      expect(gateway().holds(long.sublist(0, 40)), isTrue);
      await gateway().replace(long);
      expect(gateway().holds(long), isTrue);
      expect(minutes().last, 50);
    });

    for (final call in ['pendingIds', 'cancel']) {
      test('go with everything when $call fails, and the rest comes back '
          'once it works', () async {
        await gateway().replace(plan);
        system.unlist(system.pending.keys.last);
        system.failing.add(call);
        expect(await gateway().cancelDoseAlerts(), NotificationOutcome.failed);
        await settled();
        expect(system.unlisted, isEmpty);
        expect(minutes(), call == 'cancel' ? [10, 30] : isEmpty);

        system.failing.clear();
        await hideNames();
        await settled();
        expect(minutes(), [10, 30]);
      });
    }

    test('that the system refuses to cancel twice are shown once when the old '
        'one comes', () async {
      final doses = [redose(10), redose(20)];
      await gateway().replace(doses);
      final old = system.pending.keys.first;
      system.failing.addAll(['cancel', 'cancelPending']);
      expect(await gateway().cancelDoseAlerts(), NotificationOutcome.failed);
      expect(await gateway().replace(doses), NotificationOutcome.failed);
      clock.advance(const Duration(minutes: 15));
      system
        ..deliver(old)
        ..failing.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(system.shown.keys, [old]);
      expect(minutes(), [20]);
    });

    test(
      'give their ids back to one that is shown at once meanwhile',
      () async {
        final doses = [redose(10), redose(20)];
        await gateway().replace(doses);
        final old = system.pending.keys.first;
        await gateway().cancelDoseAlerts();
        await gateway().show(redose(0, name: 'MDMA'));
        expect(system.shown.keys, [old], reason: 'the id is taken again');
        system.failing.add('isAllowed');
        expect(await gateway().replace(doses), NotificationOutcome.failed);
        system.failing.clear();
        clock.advance(const Duration(minutes: 15));
        await container
            .read(settingsRepositoryProvider)
            .write(SettingKey.languagePreference, LanguagePreference.es);
        await settled();
        expect(system.shown, hasLength(2), reason: 'the one of 10 minutes too');
        expect(minutes(), [20]);
      },
    );

    test('give their ids back to one that is planned meanwhile', () async {
      Future<void> speak(LanguagePreference language) async {
        await container
            .read(settingsRepositoryProvider)
            .write(SettingKey.languagePreference, language);
        await settled();
      }

      final plan = [redose(20), supplement(35)];
      await gateway().replace(plan);
      final old = system.pending.entries
          .firstWhere((e) => e.value.$2 == redose(20).planned.at)
          .key;
      await gateway().cancelDoseAlerts();
      await speak(LanguagePreference.es);
      expect(system.pending.keys, [old], reason: 'the id is taken again');
      expect(minutes(), [35]);
      system.failing.add('cancelPending');
      expect(await gateway().replace(plan), NotificationOutcome.failed);
      clock.advance(const Duration(minutes: 36));
      system
        ..deliver(old)
        ..failing.clear();
      await speak(LanguagePreference.en);
      expect(system.shown, hasLength(2), reason: 'the one of 20 minutes too');
      expect(system.pending, isEmpty);
    });

    test('go also with the id of another one that was shown', () async {
      await gateway().replace([supplement(5), redose(20)]);
      final first = system.pending.entries
          .firstWhere((e) => e.value.$2 == supplement(5).planned.at)
          .key;
      clock.advance(const Duration(minutes: 6));
      system
        ..deliver(first)
        ..shown.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      expect(system.pending.keys, [first], reason: 'the id is taken again');
      expect(minutes(), [20]);
      await gateway().cancelDoseAlerts();
      expect(system.pending, isEmpty);
    });

    test('go while the plan is still being written', () async {
      final gate = Completer<void>();
      var scheduled = 0;
      system.onCall = (call) =>
          call == 'schedule' && ++scheduled == 2 ? gate.future : null;
      final written = gateway().replace(plan);
      await settled();
      final cancelled = gateway().cancelDoseAlerts();
      gate.complete();
      expect(await written, NotificationOutcome.superseded);
      expect(await cancelled, NotificationOutcome.done);
      await settled();
      expect(minutes(), [10, 30]);
    });

    test('of an earlier process go with everything pending', () async {
      await gateway().replace([redose(0), ...plan]);
      container.dispose();
      await startApp();
      expect(await gateway().cancelUnknown(), NotificationOutcome.done);
      expect(system.pending, isEmpty);
      expect(system.shown, hasLength(1));

      await gateway().replace(plan);
      expect(await gateway().cancelUnknown(), NotificationOutcome.done);
      expect(minutes(), [10, 20, 30, 40]);
    });

    test('of an earlier process go also while a plan waits for the '
        'names', () async {
      await gateway().replace(plan);
      await startQuietly(_open, setting: const Stream.empty());
      expect(await gateway().replace(plan), NotificationOutcome.waiting);
      expect(minutes(), hasLength(4));
      expect(await gateway().cancelDoseAlerts(), NotificationOutcome.done);
      expect(system.pending, isEmpty);
    });

    test('are left to the wipe, which nothing outlasts', () async {
      await gateway().replace(plan);
      final gate = Completer<void>();
      system.onCall = (call) => call == 'pendingIds' ? gate.future : null;
      final before = gateway().cancelDoseAlerts();
      await settled();
      expect(await work.stopAll(), isFalse);
      system.calls.clear();
      expect(await gateway().cancelDoseAlerts(), NotificationOutcome.held);
      work.release();
      gate.complete();
      expect(await before, NotificationOutcome.held);
      await settled();
      expect(system.calls, isEmpty);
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

    test('a block of the channel is known before the first reminder, as after '
        'a wipe that deleted it', () async {
      system.isChannelBlocked = true;
      for (final (name, give) in [
        ('a plan', () => gateway().replace([redose(10)])),
        ('one shown', () => gateway().show(redose(0))),
      ]) {
        system.channel = null;
        expect(await give(), NotificationOutcome.notAllowed, reason: name);
        expect(system.channel, 'Reminders', reason: name);
      }
      system.channel = null;
      expect(
        await gateway().askPermission(),
        NotificationPermission.notAllowed,
      );
      expect(system.texts, isEmpty);
    });

    test('without a reminder there is no channel', () async {
      await gateway().replace([]);
      await gateway().permission();
      expect(system.channel, isNull);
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

    test('a list of what is pending that cannot be read leaves nothing of the '
        'old plan, and what is on show stays', () async {
      await gateway().replace([redose(0), redose(10)]);
      system.unlist(system.pending.keys.single);
      system.failing.add('pendingIds');
      expect(await gateway().replace([redose(20)]), NotificationOutcome.failed);
      expect(system.pending, isEmpty);
      expect(system.unlisted, isEmpty);
      expect(system.shown.values.single.body, contains('Caffeine'));

      // No reminder is left: what was pending goes too.
      system.failing.clear();
      await gateway().replace([redose(20)]);
      expect(minutes(), [20]);
      system.failing.add('pendingIds');
      expect(await gateway().replace([]), NotificationOutcome.failed);
      expect(system.pending, isEmpty);

      // A list that can be read again brings the plan back whole.
      system.failing.clear();
      await gateway().replace([redose(20)]);
      system.failing.add('pendingIds');
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settled();
      system.failing.clear();
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.en);
      await settled();
      expect(minutes(), [20]);
    });

    test('hidden names and the old plan are both cancelled when the first of '
        'the two fails', () async {
      await gateway().replace([redose(10)]);
      system.failing.addAll(['pendingIds', 'cancelFrom']);
      await hideNames();
      await settled();
      expect(system.texts, isEmpty);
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

  test('the settings of the system open, or do not', () async {
    expect(await gateway().openAppNotificationSettings(), isTrue);
    system.opensSettings = false;
    expect(await gateway().openAppNotificationSettings(), isFalse);
    system.failing.add('openAppNotificationSettings');
    expect(await gateway().openAppNotificationSettings(), isFalse);
    expect(system.calls.toSet(), {'openAppNotificationSettings'});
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

    for (final last in [10, 20]) {
      test('that is over before a stuck call returns gets nothing more of the '
          'old plan, up to $last', () async {
        final gate = Completer<void>();
        system.onCall = (call) => call == 'schedule' ? gate.future : null;
        final plan = gateway().replace([
          for (var at = 10; at <= last; at += 10) redose(at),
        ]);
        await settled();
        expect(await work.stopAll(), isFalse);
        work.release();
        gate.complete();
        expect(await plan, NotificationOutcome.held);
        expect(minutes(), [10], reason: 'only the call that was under way');
      });
    }

    for (final after in ['isAllowed', 'pendingIds', 'shownIds']) {
      test(
        'that starts after $after stops one that is shown at once',
        () async {
          final gate = Completer<void>();
          system.onCall = (call) => call == after ? gate.future : null;
          final shown = gateway().show(redose(0));
          await settled();
          final stopped = work.stopAll();
          gate.complete();
          expect(await stopped, isTrue);
          expect(await shown, NotificationOutcome.held);
          expect(system.shown, isEmpty);
        },
      );
    }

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

    // Nothing requested before or during a wipe is written after it.
    final requests = <String, Future<Object?> Function()>{
      'a plan': () => gateway().replace([redose(10)]),
      'a plan that is due': () => gateway().replace([redose(0)]),
      'one to show': () => gateway().show(redose(0)),
      'a change of what a text may say': () async {
        final asked = gateway().replace([redose(10)]);
        container.invalidate(hideSubstanceNamesSettingProvider);
        return await asked;
      },
      'a removal of everything': () => gateway().cancelAll(),
    };
    for (final MapEntry(key: name, value: request) in requests.entries) {
      for (final isStuck in [false, true]) {
        test('$name asked for during it stays out of the new journal, '
            '${isStuck ? 'behind a call that is stuck' : 'at once'}', () async {
          await startQuietly(_opensLater);
          container.read(_opensLater.notifier).open();
          gateway();
          await settled();
          final gate = Completer<void>();
          if (isStuck) {
            system.onCall = (call) => call == 'isAllowed' ? gate.future : null;
          }
          final before = gateway().replace([redose(20)]);
          await settled();
          expect(await work.stopAll(), !isStuck);
          final asked = request();
          container.read(_opensLater.notifier).close();
          await settled();

          system.onCall = null;
          await system.cancelAll();
          work.release();
          gate.complete();
          expect(await asked, NotificationOutcome.held);
          expect(
            await before,
            isStuck ? NotificationOutcome.held : NotificationOutcome.done,
          );
          container.read(_opensLater.notifier).open();
          await settled();
          expect(container.read(substanceNamesDecidedProvider), isTrue);
          expect(system.texts, isEmpty);

          // The new journal's own plan is written.
          expect(
            await gateway().replace([redose(30)]),
            NotificationOutcome.done,
          );
          expect(minutes(), [30]);
        });
      }
    }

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
