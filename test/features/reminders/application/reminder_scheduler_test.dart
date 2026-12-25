// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/redose_plan.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/reminders/application/notification_gateway.dart';
import 'package:zadrya/features/reminders/application/reminder_plan.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';
import 'package:zadrya/features/reminders/data/reminder_repository.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/data/journal_test_support.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../../settings/settings_test_support.dart';
import '../../substances/presentation/screen_dataset.dart';

/// A device that travels, or whose zone cannot be read.
final class _Zone implements DeviceTimeZone {
  DeviceZone zone = const DeviceZone('Europe/Madrid');

  @override
  Future<DeviceZone> current() async => zone;
}

SubstanceDataset _withoutSubstances(SubstanceDataset dataset) =>
    SubstanceDataset(
      schemaVersion: dataset.schemaVersion,
      datasetVersion: dataset.datasetVersion,
      attribution: dataset.attribution,
      categories: dataset.categories,
      crossToleranceGroups: dataset.crossToleranceGroups,
      interactionGroups: dataset.interactionGroups,
      substances: const [],
    );

/// When the app plans, what with, and what a failure leaves
/// (docs/adr/0054-reminder-model-and-planner.md, Scheduling).
void main() {
  final start = DateTime.utc(2026, 12, 24, 12);
  const oral = DatasetRoute(AdministrationRoute.oral);
  late FakeLocalNotifications system;
  late FakeInitializationPorts ports;
  late FixedClock clock;
  late _Zone zone;
  late AppDatabase db;
  late ProviderContainer container;

  /// The inputs of the plans that needed the journal.
  late List<PlanInput> plans;
  late PlanRunner runner;

  /// Not in `setUp`, whose zone has another clock than the tests.
  void create() {
    system = FakeLocalNotifications();
    ports = FakeInitializationPorts(FakeDevice.onboarded());
    clock = FixedClock(start);
    zone = _Zone();
    db = openTestDatabase();
    plans = [];
    runner = (input) async => planRequests(input);
    container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        appDatabaseProvider.overrideWith(
          (ref) => ref.watch(launchControllerProvider) is LaunchReady
              ? db
              : throw StateError('not open'),
        ),
        localNotificationsProvider.overrideWithValue(system),
        clockProvider.overrideWithValue(clock),
        deviceTimeZoneProvider.overrideWithValue(zone),
        activeDatasetProvider.overrideWith(
          (ref) async =>
              ref.watch(chosenDatasetProvider)?.loaded.dataset ?? screenDataset,
        ),
        planRunnerProvider.overrideWithValue((input) {
          plans.add(input);
          return runner(input);
        }),
      ],
    );
  }

  /// Lets a burst end and the plan be written.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(ReminderScheduler.burst);
    for (var n = 0; n < 10; n++) {
      // The end of a stream's `first` is a microtask of the real zone.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(microseconds: 1));
    }
  }

  /// Longer than every retry, in steps that let each plan end in time.
  Future<void> waitForRetries(WidgetTester tester) async {
    for (var n = 0; n < 20; n++) {
      await tester.pump(const Duration(seconds: 15));
      await settle(tester);
    }
  }

  void testScheduler(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) => testWidgets(description, (tester) async {
    create();
    try {
      await body(tester);
    } finally {
      container.dispose();
      final closed = db.close();
      await settle(tester);
      await closed;
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  Future<void> startApp(WidgetTester tester) async {
    container.read(reminderSchedulerProvider);
    await settle(tester);
  }

  IngestionRepository journal() => container.read(ingestionRepositoryProvider);

  Future<Reminder> add(Reminder Function(String id) build) =>
      container.read(reminderRepositoryProvider).create(build);
  Reminder supplement(String id) => SupplementReminder(
    id: id,
    enabled: true,
    minuteOfDay: 15 * 60,
    label: 'Magnesium',
  );
  Reminder redose(String id) => RedoseAlert(id: id, enabled: true);
  Reminder planned(String id) => PlannedDoseReminder(id: id, enabled: true);
  Reminder hydration(String id) => HydrationReminder(id: id, enabled: true);
  Reminder often(String id) => FrequencyAlert(
    id: id,
    enabled: true,
    substanceRef: 'MDMA',
    uses: 1,
    windowDays: 7,
  );

  Future<Ingestion> log({
    String substance = 'MDMA',
    AdministrationRoute route = AdministrationRoute.oral,
    DateTime? at,
    bool isPlanned = false,
    String? consumer,
  }) async => (await journal().log(
    IngestionDraft(
      substanceRef: substance,
      route: DatasetRoute(route),
      units: 'mg',
      startAt: at ?? clock.now(),
      zoneId: 'Europe/Madrid',
      isPlanned: isPlanned,
      consumerName: consumer,
    ),
  )).ingestion;

  List<Duration> times() =>
      [for (final (_, at) in system.pending.values) at.difference(start)]
        ..sort();
  String pending() =>
      [for (final (n, _) in system.pending.values) n.body].join('\n');
  int writes() =>
      system.calls.where((call) => call == 'schedule' || call == 'show').length;

  /// The app goes to the background and comes back [after] that long.
  Future<void> comeBack(WidgetTester tester, Duration after) async {
    const out = [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    out.forEach(tester.binding.handleAppLifecycleStateChanged);
    clock.advance(after);
    out.reversed.skip(1).forEach(tester.binding.handleAppLifecycleStateChanged);
    await settle(tester);
  }

  /// A wipe from the tabs that is cancelled, with [meanwhile] during it.
  Future<void> cancelledWipe(
    WidgetTester tester, {
    required FutureOr<void> Function() meanwhile,
  }) async {
    final gate = Completer<void>();
    ports.pauses[PortOp.deleteKey] = gate.future;
    ports.failures[PortOp.deleteKey] = const KeyStoreUnavailable('locked');
    final wiped = container
        .read(launchControllerProvider.notifier)
        .wipeAllData();
    await settle(tester);
    await meanwhile();
    gate.complete();
    await settle(tester);
    expect(await wiped, isA<WipeCancelled>());
    expect(container.read(launchControllerProvider), isA<LaunchReady>());
  }

  group('plans', () {
    testScheduler('once the launch is ready, not before', (tester) async {
      final gate = Completer<void>();
      ports.pauses[PortOp.openDatabase] = gate.future;
      await startApp(tester);
      expect(system.calls, isEmpty);

      gate.complete();
      await settle(tester);
      await add(supplement);
      await settle(tester);
      expect(times(), hasLength(64));
      expect(times().first, const Duration(hours: 2), reason: '15:00, UTC+1');
      expect(pending(), contains('Magnesium'));
    });

    testScheduler(
      'again after a wipe that was cancelled, in the same process',
      (tester) async {
        await startApp(tester);
        await add(supplement);
        await add(redose);
        await log();
        await settle(tester);
        final before = times();
        expect(before, contains(const Duration(hours: 4)));

        await cancelledWipe(tester, meanwhile: system.pending.clear);
        expect(times(), before);
        // Known again, so a change of the names finds a plan to write.
        await container
            .read(settingsRepositoryProvider)
            .write(SettingKey.hideSubstanceNames, true);
        await settle(tester);
        expect(times(), before);
        expect(pending(), isNot(contains('Magnesium')));
      },
    );

    testScheduler('nothing that was read before a wipe began', (tester) async {
      await startApp(tester);
      await add(redose);
      await settle(tester);
      final gate = Completer<void>();
      runner = (input) async {
        await gate.future;
        return planRequests(input);
      };
      await log();
      await settle(tester);
      expect(plans, hasLength(2));

      runner = (input) async => planRequests(input);
      await cancelledWipe(
        tester,
        meanwhile: () => db.customStatement('DELETE FROM ingestion'),
      );
      gate.complete();
      await settle(tester);
      expect(plans, hasLength(3));
      expect(times(), isEmpty);
    });

    testScheduler('after a change of a reminder, a dose, a custom name and '
        'the dataset', (tester) async {
      await startApp(tester);
      final reminder = await add(redose);
      await settle(tester);
      expect(times(), isEmpty);

      final dose = await log();
      await settle(tester);
      expect(times(), [const Duration(hours: 4)]);

      await journal().log(
        IngestionDraft(
          substanceRef: 'MDMA',
          route: oral,
          units: 'mg',
          startAt: start.subtract(const Duration(hours: 1)),
          zoneId: 'Europe/Madrid',
        ),
      );
      await journal().delete(dose.id);
      await settle(tester);
      expect(times(), [const Duration(hours: 3)]);

      container.read(chosenDatasetProvider.notifier).inUse = ActiveDataset(
        loaded: LoadedDataset(
          dataset: _withoutSubstances(screenDataset),
          sha256: 'a' * 64,
        ),
        source: DatasetSource.downloaded,
      );
      await settle(tester);
      expect(times(), isEmpty, reason: 'nothing is known about MDMA any more');

      await container
          .read(reminderRepositoryProvider)
          .setEnabled(reminder.id, enabled: false);
      await settle(tester);
      expect(times(), isEmpty);
    });

    testScheduler('once for a burst of changes, and after one that never '
        'pauses', (tester) async {
      await startApp(tester);
      await add(redose);
      await settle(tester);
      plans.clear();
      for (var n = 0; n < 5; n++) {
        await log();
        await tester.pump(const Duration(milliseconds: 50));
      }
      await settle(tester);
      expect(plans, hasLength(1));

      plans.clear();
      for (var n = 0; n < 10; n++) {
        await log();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(plans, isNotEmpty);
    });

    testScheduler('again when something changes while a plan is made, and the '
        'last one wins', (tester) async {
      await startApp(tester);
      await add(redose);
      await settle(tester);
      final gate = Completer<void>();
      runner = (input) async {
        await gate.future;
        return planRequests(input);
      };
      await log();
      await settle(tester);
      clock.advance(const Duration(hours: 1));
      await log();
      await settle(tester);
      expect(times(), isEmpty);

      gate.complete();
      await settle(tester);
      expect(times(), [const Duration(hours: 5)]);
    });
  });

  group('back from the background', () {
    testScheduler('a plan that still holds is left alone', (tester) async {
      await startApp(tester);
      await add(redose);
      await add(supplement);
      await log();
      await settle(tester);
      system.calls.clear();
      await comeBack(tester, const Duration(minutes: 90));
      expect(system.calls, isEmpty);

      // The one that is due and not shown yet is not lost, nor is it when
      // only later supplements would be new.
      await comeBack(tester, const Duration(minutes: 31));
      expect(system.calls, isEmpty);
      expect(times().first, const Duration(hours: 2));
    });

    testScheduler('supplements that run out get more', (tester) async {
      await startApp(tester);
      await add(supplement);
      await settle(tester);
      await comeBack(tester, const Duration(days: 40));
      expect(times(), hasLength(64));
      expect(
        times().last,
        const Duration(days: 103, hours: 1),
        reason: 'summer time has begun',
      );
    });

    /// [count] supplements a day, from 15:00 on, 10 minutes apart.
    Future<void> addSupplements(int count) async {
      for (var n = 0; n < count; n++) {
        await add(
          (id) => SupplementReminder(
            id: id,
            enabled: true,
            minuteOfDay: 15 * 60 + 10 * n,
            label: 'Magnesium',
          ),
        );
      }
    }

    for (final (count, day) in [
      (1, 31),
      (2, 15),
      (8, 1),
      (8, 4),
      (8, 7),
      (8, 30),
      (32, 1),
    ]) {
      testScheduler('on day $day, $count supplements last as long as on the '
          'first', (tester) async {
        await startApp(tester);
        await addSupplements(count);
        await settle(tester);
        final last = times().last;
        await comeBack(tester, Duration(days: day));
        expect(times(), hasLength(64));
        // An hour less once summer time has begun.
        expect(
          times().last - last,
          anyOf(Duration(days: day), Duration(days: day, hours: -1)),
        );
      });
    }

    testScheduler('supplements share the places with hydration while it is '
        'active, and have them all again afterwards', (tester) async {
      await startApp(tester);
      await addSupplements(8);
      await add(
        (id) => HydrationReminder(id: id, enabled: true, everyMinutes: 30),
      );
      await log();
      await settle(tester);
      expect(times(), hasLength(64));
      final active = system.pending.values
          .where((entry) => entry.$1.body.contains('Magnesium'))
          .length;
      expect(active, inInclusiveRange(32, 63));
      await comeBack(tester, const Duration(days: 2));
      expect(
        system.pending.values.where(
          (entry) => entry.$1.body.contains('Magnesium'),
        ),
        hasLength(64),
      );
    });

    testScheduler('it is written once a day at most, and loses nothing that '
        'is due', (tester) async {
      await startApp(tester);
      await addSupplements(8);
      await settle(tester);
      // 15:05 the next day, with the one of 15:00 not shown yet.
      await comeBack(tester, const Duration(days: 1, hours: 2, minutes: 5));
      expect(times(), hasLength(64));
      expect(system.shown, isNotEmpty);
      system.calls.clear();
      for (var n = 0; n < 4; n++) {
        await comeBack(tester, const Duration(hours: 2));
      }
      expect(system.calls, isEmpty);
    });

    testScheduler('another zone moves the supplements', (tester) async {
      await startApp(tester);
      await add(supplement);
      await settle(tester);
      zone.zone = const DeviceZone('America/New_York');
      await comeBack(tester, const Duration(minutes: 1));
      expect(times().first, const Duration(hours: 8));
    });

    testScheduler('a permission given meanwhile is used', (tester) async {
      system.allowed = false;
      await startApp(tester);
      await add(supplement);
      await settle(tester);
      expect(writes(), 0);
      await waitForRetries(tester);
      expect(system.calls.where((call) => call == 'isAllowed'), hasLength(1));

      system.allowed = true;
      await comeBack(tester, Duration.zero);
      expect(times(), hasLength(64));
    });

    testScheduler('the user can have a failed plan made again at once', (
      tester,
    ) async {
      runner = (input) async => throw StateError('MDMA');
      await startApp(tester);
      await add(redose);
      await log();
      await waitForRetries(tester);
      expect(container.read(reminderSchedulerProvider), isTrue);
      expect(times(), isEmpty);

      runner = (input) async => planRequests(input);
      container.read(reminderSchedulerProvider.notifier).planAgain();
      await settle(tester);
      expect(container.read(reminderSchedulerProvider), isFalse);
      expect(times(), [const Duration(hours: 4)]);
    });
  });

  group('a frequency alert', () {
    testScheduler('comes at once with a dose just logged, once', (
      tester,
    ) async {
      await startApp(tester);
      await add(often);
      await settle(tester);
      await log();
      await settle(tester);
      expect(system.shown.values.single.body, contains('MDMA'));
      expect(times(), isEmpty);

      await comeBack(tester, const Duration(minutes: 5));
      await log(substance: 'Caffeine');
      await settle(tester);
      expect(system.shown, hasLength(1));

      await log();
      await settle(tester);
      expect(system.shown, hasLength(2));
    });

    testScheduler('never with an import, an edit or a restore', (tester) async {
      await startApp(tester);
      await add(often);
      await settle(tester);
      const experience = '0198c0de-0000-7000-8000-000000000001';
      const id = '0198c0de-0000-7000-8000-000000000002';
      await insertRawExperience(db, experience);
      await insertRawIngestion(
        db,
        id: id,
        experienceId: experience,
        substanceRef: 'MDMA',
        startAt: start.millisecondsSinceEpoch,
      );
      await settle(tester);

      await journal().edit(plans.last.journal.read().items.single);
      await settle(tester);

      final undo = container.read(journalUndoProvider);
      final deleted = await undo.deleteIngestion(
        id,
        deleteEmptiedExperience: true,
      );
      await settle(tester);
      await undo.restore(deleted.deleted!);
      await settle(tester);
      expect(plans, hasLength(greaterThan(3)));
      expect(system.shown, isEmpty);

      // One logged and deleted before it was planned is not logged again by
      // its restore.
      final dose = await log(at: start);
      final gone = await undo.deleteIngestion(dose.id);
      await settle(tester);
      await undo.restore(gone.deleted!);
      await settle(tester);
      expect(system.shown, isEmpty);
    });

    testScheduler('comes when a planned dose is marked as taken', (
      tester,
    ) async {
      await startApp(tester);
      await add(often);
      final planned = await log(isPlanned: true);
      await settle(tester);
      expect(system.shown, isEmpty);
      await journal().edit(markTaken(planned, clock.now()));
      await settle(tester);
      expect(system.shown, hasLength(1));
    });

    testScheduler('leaves the rest of the plan as it was', (tester) async {
      await startApp(tester);
      await add(redose);
      await add(
        (id) => FrequencyAlert(
          id: id,
          enabled: true,
          substanceRef: 'Caffeine',
          uses: 1,
          windowDays: 7,
        ),
      );
      await log();
      await settle(tester);
      system.calls.clear();
      await log(substance: 'Caffeine');
      await settle(tester);
      expect(system.shown, hasLength(1));
      expect(times(), [const Duration(hours: 4)]);
    });

    testScheduler('names a custom substance as the user does now', (
      tester,
    ) async {
      await startApp(tester);
      final substances = container.read(customSubstanceRepositoryProvider);
      final tea = await substances.createSubstance(name: 'Tea', units: 'ml');
      await add(
        (id) => FrequencyAlert(
          id: id,
          enabled: true,
          substanceRef: tea.id,
          uses: 1,
          windowDays: 7,
        ),
      );
      await settle(tester);
      final before = plans.length;
      await substances.updateSubstance(
        CustomSubstance(id: tea.id, name: 'Green tea', units: 'ml'),
      );
      await settle(tester);
      expect(plans, hasLength(before + 1));
      await log(substance: tea.id);
      await settle(tester);
      expect(system.shown.values.single.body, contains('Green tea'));
    });

    testScheduler('waits for a read that failed', (tester) async {
      await startApp(tester);
      await add(often);
      await settle(tester);
      runner = (input) async => throw StateError('MDMA');
      await log();
      await settle(tester);
      expect(system.shown, isEmpty);
      expect(container.read(reminderSchedulerProvider), isTrue);
      runner = (input) async => planRequests(input);
      await tester.pump(ReminderScheduler.retries.first);
      await settle(tester);
      expect(system.shown, hasLength(1));
      expect(container.read(reminderSchedulerProvider), isFalse);
    });
  });

  group('a redose alert that may be outdated', () {
    /// MDMA at 12:00, and it is 16:05: the alert of 16:00 is late.
    Future<(Reminder, Ingestion)> late(WidgetTester tester) async {
      await startApp(tester);
      final reminder = await add(redose);
      final dose = await log();
      await settle(tester);
      expect(times(), [const Duration(hours: 4)]);
      clock.advance(const Duration(hours: 4, minutes: 5));
      return (reminder, dose);
    }

    testScheduler('and is late goes with a dose without duration data', (
      tester,
    ) async {
      await late(tester);
      await log(route: AdministrationRoute.rectal);
      await settle(tester);
      expect(system.pending, isEmpty);
    });

    testScheduler('and is late goes when the reminder is switched off', (
      tester,
    ) async {
      final (reminder, _) = await late(tester);
      await container
          .read(reminderRepositoryProvider)
          .setEnabled(reminder.id, enabled: false);
      await settle(tester);
      expect(system.pending, isEmpty);
    });

    testScheduler('and is late goes when its dose is deleted', (tester) async {
      final (_, dose) = await late(tester);
      await journal().delete(dose.id, deleteEmptiedExperience: true);
      await settle(tester);
      expect(system.pending, isEmpty);
    });

    testScheduler('and is late goes when another dataset is in use', (
      tester,
    ) async {
      await late(tester);
      container.read(chosenDatasetProvider.notifier).inUse = ActiveDataset(
        loaded: LoadedDataset(
          dataset: _withoutSubstances(screenDataset),
          sha256: 'a' * 64,
        ),
        source: DatasetSource.downloaded,
      );
      await settle(tester);
      expect(system.pending, isEmpty);
    });

    testScheduler('stays, late, when the app only comes back or a custom '
        'substance gets a name', (tester) async {
      await late(tester);
      system.calls.clear();
      await comeBack(tester, const Duration(minutes: 1));
      await container
          .read(customSubstanceRepositoryProvider)
          .createSubstance(name: 'Tea', units: 'ml');
      await settle(tester);
      expect(times(), [const Duration(hours: 4)]);
      expect(system.calls, isEmpty);
    });

    testScheduler('goes before anything is planned, and the plan puts back '
        'what still holds', (tester) async {
      await startApp(tester);
      await add(redose);
      await add(supplement);
      final dose = await log();
      await settle(tester);
      expect(times(), hasLength(64));
      final before = plans.length;
      await log(substance: 'Caffeine');
      await tester.pump(const Duration(milliseconds: 1));
      expect(plans, hasLength(before));
      expect(pending(), isNot(contains('MDMA')));
      expect(times(), hasLength(63), reason: 'the supplements stay');

      await settle(tester);
      expect(pending(), contains('MDMA'));
      expect(times(), hasLength(64));
      expect(dose.startAt, start);
    });

    testScheduler('does not come back while the plan keeps failing, also '
        'when the texts are written again', (tester) async {
      await startApp(tester);
      await add(redose);
      await add(supplement);
      await log();
      await settle(tester);
      clock.advance(const Duration(hours: 1));
      runner = (input) async => throw StateError('MDMA');
      await log();
      await settle(tester);
      await waitForRetries(tester);
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settle(tester);
      expect(times(), isNot(contains(const Duration(hours: 4))));
      expect(pending(), isNot(contains('MDMA')));
      expect(pending(), contains('Magnesium'));

      runner = (input) async => planRequests(input);
      await comeBack(tester, Duration.zero);
      expect(times(), contains(const Duration(hours: 5)));
    });

    testScheduler('is not written by a plan that read the journal before the '
        'dose', (tester) async {
      await startApp(tester);
      await add(redose);
      await settle(tester);
      final gate = Completer<void>();
      runner = (input) async {
        await gate.future;
        return planRequests(input);
      };
      await log();
      await settle(tester);
      clock.advance(const Duration(hours: 1));
      runner = (input) async => throw StateError('MDMA');
      await log();
      await settle(tester);
      gate.complete();
      await settle(tester);
      await settle(tester);
      expect(system.calls, isNot(contains('schedule')));
      expect(times(), isEmpty);
    });

    /// What an earlier process left: nobody knows what it is about.
    void leaveOne() => system.pending[200] = (
      const LocalNotification(
        id: 200,
        title: 't',
        body: 'MDMA',
        channelName: 'c',
      ),
      start.add(const Duration(hours: 4)),
    );

    testScheduler('goes with all that an earlier process left when the first '
        'plan fails', (tester) async {
      await ReminderRepository(db).create(redose);
      leaveOne();
      runner = (input) async => throw StateError('MDMA');
      await startApp(tester);
      expect(system.pending, isEmpty);
    });

    testScheduler('goes with all that an earlier process left when a dose is '
        'logged before the first plan', (tester) async {
      await ReminderRepository(db).create(redose);
      leaveOne();
      container.read(reminderSchedulerProvider);
      for (var n = 0; n < 5; n++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(microseconds: 1));
      }
      expect(system.pending, hasLength(1));
      await log();
      await tester.pump(const Duration(milliseconds: 1));
      expect(plans, isEmpty);
      expect(system.pending, isEmpty);
    });

    testScheduler('stays when a later plan fails and nothing changed', (
      tester,
    ) async {
      await startApp(tester);
      await add(redose);
      await log();
      await settle(tester);
      runner = (input) async => throw StateError('MDMA');
      await comeBack(tester, const Duration(minutes: 5));
      expect(times(), [const Duration(hours: 4)]);
    });
  });

  group('a plan that never ends', () {
    testScheduler('counts as failed after a while, and its late result is '
        'not used', (tester) async {
      await startApp(tester);
      await add(often);
      await add(redose);
      await settle(tester);
      final gate = Completer<void>();
      runner = (input) async {
        await gate.future;
        return planRequests(input);
      };
      await log();
      await settle(tester);
      expect(plans, isNotEmpty);
      final before = plans.length;

      runner = (input) async => throw StateError('MDMA');
      await tester.pump(ReminderScheduler.limit);
      await tester.pump(ReminderScheduler.retries.first);
      await settle(tester);
      expect(plans, hasLength(before + 1));
      gate.complete();
      await settle(tester);
      expect(writes(), 0);

      runner = (input) async => planRequests(input);
      await tester.pump(ReminderScheduler.retries[1]);
      await settle(tester);
      expect(system.shown, hasLength(1));
      expect(times(), [const Duration(hours: 4)]);
    });

    testScheduler('does not block the plan of a later change', (tester) async {
      await startApp(tester);
      await add(redose);
      await settle(tester);
      runner = (input) => Completer<Never>().future;
      await log();
      await settle(tester);
      clock.advance(const Duration(hours: 1));
      await log();
      await settle(tester);
      runner = (input) async => planRequests(input);
      await tester.pump(ReminderScheduler.limit);
      await settle(tester);
      expect(times(), [const Duration(hours: 5)]);
    });
  });

  group('what cannot be read', () {
    testScheduler('a skipped dose silences the redose alert only', (
      tester,
    ) async {
      await startApp(tester);
      await add(redose);
      await add(hydration);
      final dose = await log();
      await settle(tester);
      expect(pending(), contains('MDMA'));
      await insertRawIngestion(
        db,
        id: '0198c0de-0000-7000-8000-000000000003',
        substanceRef: ' ',
        experienceId: dose.experienceId,
      );
      await settle(tester);
      expect(pending(), isNot(contains('MDMA')));
      expect(pending(), contains('water'));
    });

    testScheduler('a zone read as UTC skips no dose', (tester) async {
      await startApp(tester);
      await add(redose);
      final dose = await log();
      await db.customStatement("UPDATE ingestion SET tz = '?'");
      await journal().log(
        IngestionDraft(
          substanceRef: 'Caffeine',
          route: oral,
          units: 'mg',
          startAt: dose.startAt,
          zoneId: 'Europe/Madrid',
        ),
      );
      await settle(tester);
      expect(pending(), contains('MDMA'));
    });

    testScheduler('an unreadable reminder is skipped, and the others stay', (
      tester,
    ) async {
      await startApp(tester);
      final broken = await add(redose);
      await add(supplement);
      await log();
      await settle(tester);
      expect(pending(), contains('MDMA'));
      await db.customUpdate(
        "UPDATE reminder SET params = '{\"x\": 1}' WHERE id = '${broken.id}'",
        updates: {db.reminders},
      );
      await settle(tester);
      expect(pending(), isNot(contains('MDMA')));
      expect(times(), hasLength(63), reason: 'enough to leave them alone');
    });

    testScheduler('a journal that cannot be read leaves the supplements, and '
        'is read a limited number of times', (tester) async {
      await startApp(tester);
      await add(redose);
      await add(supplement);
      await log();
      await settle(tester);
      expect(times(), hasLength(64));

      await db.customStatement('ALTER TABLE ingestion RENAME TO away');
      await add(hydration);
      await settle(tester);
      await waitForRetries(tester);
      expect(times(), hasLength(63));
      expect(pending(), isNot(contains('MDMA')));
    });

    testScheduler('and names that an earlier process left are removed all the '
        'same', (tester) async {
      await ReminderRepository(db).create(redose);
      await storeSetting(db, 'privacy.hideSubstanceNames', 'true');
      runner = (input) async => throw StateError('MDMA');
      const old = LocalNotification(
        id: 200,
        title: 't',
        body: 'MDMA',
        channelName: 'c',
      );
      system.shown[200] = old;
      await startApp(tester);
      expect(plans, hasLength(1));
      expect(system.shown, isEmpty);
    });

    testScheduler('a plan that keeps failing is made four times', (
      tester,
    ) async {
      await startApp(tester);
      await add(redose);
      await settle(tester);
      plans.clear();
      runner = (input) async => throw StateError('MDMA');
      await log();
      await settle(tester);
      await waitForRetries(tester);
      expect(plans, hasLength(1 + ReminderScheduler.retries.length));
    });
  });

  group('the system', () {
    testScheduler('that refuses is asked a limited number of times', (
      tester,
    ) async {
      await startApp(tester);
      system.failing.add('schedule');
      await add(supplement);
      await settle(tester);
      await waitForRetries(tester);
      expect(
        system.calls.where((call) => call == 'schedule'),
        hasLength(1 + ReminderScheduler.retries.length),
      );
      system.failing.clear();
      await comeBack(tester, Duration.zero);
      expect(times(), hasLength(64));
    });

    testScheduler('that does not answer blocks no later plan', (tester) async {
      await startApp(tester);
      var isStuck = false;
      system.onCall = (call) {
        if (call != 'schedule' || isStuck) return null;
        isStuck = true;
        return Completer<void>().future;
      };
      await add(supplement);
      await settle(tester);
      expect(times(), isEmpty);
      await waitForRetries(tester);
      expect(times(), hasLength(64));
      expect(
        container.read(notificationGatewayProvider),
        NotificationOutcome.unknown,
      );
    });

    testScheduler('is given nothing and asked nothing when no reminder is on, '
        'and what was pending goes', (tester) async {
      await startApp(tester);
      await add((id) => RedoseAlert(id: id));
      await log();
      const old = LocalNotification(
        id: 200,
        title: 't',
        body: 'b',
        channelName: 'c',
      );
      system.pending[200] = (old, start.add(const Duration(hours: 1)));
      await comeBack(tester, Duration.zero);
      system.calls.clear();
      container.invalidate(notificationGatewayProvider);
      await comeBack(tester, Duration.zero);
      expect(times(), isEmpty);
      expect(writes(), 0);
      expect(system.calls, isNot(contains('ask')));
      expect(plans, isEmpty, reason: 'the journal is not even read');
    });
  });

  group('a planned dose', () {
    const ahead = Duration(days: 6);
    Ingestion changed(Ingestion dose, {DateTime? at, bool isPlanned = true}) =>
        Ingestion(
          id: dose.id,
          experienceId: dose.experienceId,
          substanceRef: dose.substanceRef,
          route: dose.route,
          units: dose.units,
          startAt: at ?? dose.startAt,
          zoneId: dose.zoneId,
          isPlanned: isPlanned,
        );

    testScheduler('is reminded at its time, which moves with it', (
      tester,
    ) async {
      await startApp(tester);
      await add(planned);
      final dose = await log(at: start.add(ahead), isPlanned: true);
      await settle(tester);
      expect(times(), [ahead]);
      expect(pending(), contains('MDMA'));
      expect(
        system.pending.values.single.$1.link?.text,
        'experience:${dose.experienceId}',
      );

      const later = Duration(days: 9);
      await journal().edit(changed(dose, at: start.add(later)));
      await settle(tester);
      expect(times(), [later]);
    });

    testScheduler('has none once it is marked as taken, nor after its time', (
      tester,
    ) async {
      await startApp(tester);
      await add(planned);
      final dose = await log(at: start.add(ahead), isPlanned: true);
      await log(
        at: start.add(const Duration(hours: 1)),
        substance: 'Caffeine',
        isPlanned: true,
      );
      await settle(tester);
      expect(times(), [const Duration(hours: 1), ahead]);

      clock.advance(const Duration(hours: 2));
      system.pending.removeWhere((_, value) => !value.$2.isAfter(clock.now()));
      await journal().edit(changed(dose, at: clock.now(), isPlanned: false));
      await settle(tester);
      expect(times(), isEmpty);
      expect(system.shown, isEmpty);
    });

    testScheduler('loses it with its experience, and has it again with the '
        'undo', (tester) async {
      await startApp(tester);
      await add(planned);
      final dose = await log(at: start.add(ahead), isPlanned: true);
      await settle(tester);
      final undo = container.read(journalUndoProvider);
      final result = await undo.deleteIngestion(
        dose.id,
        deleteEmptiedExperience: true,
      );
      await settle(tester);
      expect(times(), isEmpty);

      await undo.restore(result.deleted!);
      await settle(tester);
      expect(times(), [ahead]);
    });

    testScheduler('of a companion, or with the reminder off, has none', (
      tester,
    ) async {
      await startApp(tester);
      final reminder = await add(planned);
      await log(at: start.add(ahead), isPlanned: true, consumer: 'Alex');
      await settle(tester);
      expect(times(), isEmpty);
      await log(at: start.add(ahead), isPlanned: true);
      await settle(tester);
      expect(times(), [ahead]);
      await container
          .read(reminderRepositoryProvider)
          .setEnabled(reminder.id, enabled: false);
      await settle(tester);
      expect(times(), isEmpty);
    });

    testScheduler('keeps the instant when the device moves to another zone, '
        'and the time of its own', (tester) async {
      await startApp(tester);
      await add(planned);
      await log(at: DateTime.utc(2026, 12, 30, 9), isPlanned: true);
      await settle(tester);
      final before = times();
      expect(pending(), contains('10:00 AM'));

      zone.zone = const DeviceZone('America/New_York');
      await comeBack(tester, const Duration(hours: 13));
      expect(times(), before);
      expect(pending(), contains('10:00 AM'));
    });

    testScheduler('that can be read is reminded next to one that cannot', (
      tester,
    ) async {
      await startApp(tester);
      await add(planned);
      final dose = await log(at: start.add(ahead), isPlanned: true);
      await insertRawIngestion(
        db,
        id: '0198c0de-0000-7000-8000-000000000003',
        substanceRef: ' ',
        experienceId: dose.experienceId,
      );
      await settle(tester);
      expect(times(), [ahead]);
    });

    testScheduler('stored in another way than by logging it, as an import '
        'does, is reminded', (tester) async {
      await ReminderRepository(db).create(planned);
      await startApp(tester);
      final dose = await log(isPlanned: true, at: start.add(ahead * 2));
      await insertRawIngestion(
        db,
        id: '0198c0de-0000-7000-8000-000000000003',
        experienceId: dose.experienceId,
        startAt: start.add(ahead).millisecondsSinceEpoch,
        isPlanned: true,
      );
      await settle(tester);
      expect(times(), [ahead, ahead * 2]);
    });

    testScheduler('months ahead has its place next to many supplements', (
      tester,
    ) async {
      await startApp(tester);
      await add(planned);
      await add(supplement);
      await settle(tester);
      expect(times(), hasLength(64));
      const months = Duration(days: 120);
      await log(at: start.add(months), isPlanned: true);
      await settle(tester);
      expect(times(), hasLength(64));
      expect(times().last, months);
    });
  });

  testScheduler('custom names and labels follow the hidden names', (
    tester,
  ) async {
    await startApp(tester);
    await add(supplement);
    await container
        .read(settingsRepositoryProvider)
        .write(SettingKey.hideSubstanceNames, true);
    await settle(tester);
    expect(system.pending, hasLength(64));
    expect(pending(), isNot(contains('Magnesium')));
  });

  testScheduler('logging a dose waits for no plan', (tester) async {
    await startApp(tester);
    await add(redose);
    await settle(tester);
    runner = (input) => Completer<Never>().future;
    await log();
    await settle(tester);
    expect(plans, isNotEmpty);
    // Nor for the removal of the alert it can move.
    runner = (input) async => planRequests(input);
    await tester.pump(ReminderScheduler.limit);
    await tester.pump(ReminderScheduler.retries.first);
    await settle(tester);
    expect(times(), isNotEmpty);
    system.onCall = (call) => Completer<void>().future;
    expect((await log()).substanceRef, 'MDMA');
  });
}
