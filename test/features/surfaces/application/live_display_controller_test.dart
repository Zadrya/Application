// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, TableUpdate;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/features/surfaces/application/surface_content_provider.dart';
import 'package:zadrya/features/surfaces/data/android_live_display.dart';
import 'package:zadrya/features/surfaces/data/live_activity_channel.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/domain/live_display_record.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/data/journal_test_support.dart';
import '../../journal/domain/fixture_ingestions.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../../settings/settings_test_support.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../data/fake_live_display.dart';
import 'provider_updates.dart';

/// When the live display starts, changes and ends, and what a failure leaves
/// (docs/adr/0062-live-display.md, "The controller").
void main() {
  final start = DateTime.utc(2026, 12, 5, 21);
  final taken = DateTime.utc(2026, 12, 5, 20);
  late FakeLiveDisplay display;
  late FakeInitializationPorts ports;
  late FixedClock clock;
  late AppDatabase db;
  late _FailingReads faults;
  late SurfaceRunner runner;
  late ProviderContainer container;

  /// A process of the app over the same journal and live display.
  ProviderContainer newProcess({
    LiveDisplayPort? over,
    List<Override> overrides = const [],
  }) => ProviderContainer(
    overrides: [
      ...overrides,
      initializationPortsProvider.overrideWithValue(ports),
      appDatabaseProvider.overrideWith(
        (ref) => ref.watch(launchControllerProvider) is LaunchReady
            ? db
            : throw StateError('not open'),
      ),
      localNotificationsProvider.overrideWithValue(FakeLocalNotifications()),
      liveDisplayPortProvider.overrideWithValue(over ?? display),
      clockProvider.overrideWithValue(clock),
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
      surfaceRunnerProvider.overrideWithValue((i, now) => runner(i, now)),
    ],
  );

  /// Not in `setUp`, whose zone has another clock than the tests.
  void create() {
    display = FakeLiveDisplay();
    ports = FakeInitializationPorts(FakeDevice.onboarded());
    clock = FixedClock(start);
    faults = _FailingReads();
    db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
      ).interceptWith(faults),
    );
    runner = (input, now) async => surfaceContentOf(input, now);
    container = newProcess();
  }

  /// Lets reads, computations and calls end, without the time of a burst.
  Future<void> spin(WidgetTester tester) async {
    for (var n = 0; n < 12; n++) {
      // Some of the database ends in microtasks of the real zone.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(microseconds: 1));
    }
  }

  /// Also lets a burst end.
  Future<void> settle(WidgetTester tester) async {
    await spin(tester);
    await tester.pump(LiveDisplayController.burst);
    await spin(tester);
  }

  void testDisplay(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) => testWidgets(description, (tester) async {
    create();
    try {
      await insertRawExperience(db, uuid('e1'));
      await body(tester);
    } finally {
      container.dispose();
      final closed = db.close();
      await spin(tester);
      await closed;
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  Future<void> startApp(WidgetTester tester) async {
    container.read(liveDisplayControllerProvider);
    await settle(tester);
  }

  Future<void> dose(
    String id, {
    String substance = 'MDMA',
    String experience = 'e1',
    DateTime? at,
  }) => insertRawIngestion(
    db,
    id: uuid(id),
    experienceId: uuid(experience),
    substanceRef: substance,
    startAt: (at ?? taken).millisecondsSinceEpoch,
  );

  Future<void> hideNames({bool hide = true}) => container
      .read(settingsRepositoryProvider)
      .write(SettingKey.hideSubstanceNames, hide);

  int count(String call) => display.calls.where((c) => c == call).length;
  String? shownName() => switch (display.shown) {
    ActiveWithNames(:final substance) => substance,
    _ => null,
  };

  /// The app goes to the background and comes back [after] that long.
  Future<void> comeBack(
    WidgetTester tester, [
    Duration after = Duration.zero,
  ]) async {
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

  Future<void> want({bool wanted = true}) => container
      .read(settingsRepositoryProvider)
      .write(SettingKey.liveDisplayWanted, wanted);

  Future<LiveDisplayRecord> record() async =>
      (await SettingsRepository(db).read(SettingKey.liveDisplayRecord)).value;

  /// The app over a journal whose user wants the live display.
  Future<void> startWanted(WidgetTester tester) async {
    await SettingsRepository(db).write(SettingKey.liveDisplayWanted, true);
    await startApp(tester);
  }

  testDisplay('before the launch is ready nothing is given to the system, and '
      'one left behind ends', (tester) async {
    display.shown = ActiveWithoutNames(
      lastTakenAt: taken,
      showUntil: start.add(const Duration(hours: 1)),
    );
    ports = FakeInitializationPorts(FakeDevice());
    container.dispose();
    container = newProcess();
    await SettingsRepository(db).write(SettingKey.liveDisplayWanted, true);
    await dose('i1');
    await startApp(tester);
    expect(container.read(launchControllerProvider), isNot(isA<LaunchReady>()));
    await comeBack(tester);
    expect(display.shown, isNull);
    expect(display.calls.toSet(), {'look', 'end'});

    final launch = container.read(launchControllerProvider.notifier);
    unawaited(launch.confirmWelcome());
    await settle(tester);
    expect(display.calls.toSet(), {'look', 'end'});
    unawaited(launch.startFresh());
    await settle(tester);
    expect(shownName(), 'MDMA');
  });

  group('without a live display on this platform', () {
    testDisplay('nothing is shown, read or remembered, whatever the user '
        'answered', (tester) async {
      container.dispose();
      container = newProcess(over: const NoLiveDisplay());
      await dose('i1');
      await startWanted(tester);
      await hideNames();
      await settle(tester);
      await comeBack(tester);
      expect(
        container.read(liveDisplayControllerProvider),
        LiveDisplayState.unsupported,
      );
      expect(container.read(surfaceContentProvider.exists), isFalse);
      expect(await record(), LiveDisplayRecord.empty);
    });

    test('which is every platform but iOS and Android', () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final platform in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = platform;
        final app = ProviderContainer();
        expect(app.read(liveDisplayPortProvider), switch (platform) {
          TargetPlatform.iOS => isA<LiveActivityChannel>(),
          TargetPlatform.android => isA<AndroidLiveDisplay>(),
          _ => isA<NoLiveDisplay>(),
        }, reason: '$platform');
        app.dispose();
      }
    });

    test('and its port shows nothing', () async {
      const port = NoLiveDisplay();
      final content = ActiveWithoutNames(lastTakenAt: taken, showUntil: start);
      expect(port.maxLife, isNull);
      await port.askPermission();
      expect(await port.look(), LiveDisplayState.unsupported);
      expect(await port.start(content), LiveDisplayResult.refused);
      expect(await port.update(content), LiveDisplayResult.gone);
      expect(await port.end(), LiveDisplayResult.done);
    });
  });

  group('the answer', () {
    testDisplay('is waited for: until then nothing is shown and the journal '
        'is not read', (tester) async {
      await dose('i1');
      await startApp(tester);
      await comeBack(tester);
      expect(display.calls.toSet(), {'look'});
      expect(container.read(surfaceContentProvider.exists), isFalse);
      expect(
        container.read(liveDisplayControllerProvider),
        LiveDisplayState.nothing,
      );

      await want();
      await settle(tester);
      expect(shownName(), 'MDMA');
      expect(
        container.read(liveDisplayControllerProvider),
        LiveDisplayState.onShow,
      );

      await want(wanted: false);
      await settle(tester);
      expect(display.shown, isNull);
      expect(container.read(surfaceContentProvider.exists), isFalse);
      expect(await record(), LiveDisplayRecord.empty);
    });

    testDisplay('that cannot be understood or read shows nothing', (
      tester,
    ) async {
      await storeSetting(db, 'liveDisplay.wanted', '"yes"');
      await dose('i1');
      await startApp(tester);
      expect(count('start'), 0);
      await want();
      await settle(tester);
      expect(shownName(), 'MDMA');
      await hideTable(db, 'setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
      await settle(tester);
      // Riverpod reads it again for less than a minute.
      for (var n = 0; n < 12; n++) {
        await tester.pump(const Duration(seconds: 7));
        await spin(tester);
      }
      expect(display.shown, isNull);
    });

    testDisplay('has the system ask for its permission, once, and only when '
        'it was given now', (tester) async {
      display.state = LiveDisplayState.notAllowed;
      await dose('i1');
      await startApp(tester);
      expect(count('ask'), 0);
      await want();
      await settle(tester);
      expect(count('ask'), 1);
      expect(count('start'), 0);
      expect(
        container.read(liveDisplayControllerProvider),
        LiveDisplayState.notAllowed,
      );
      expect(container.read(surfaceContentProvider.exists), isFalse);
      await comeBack(tester);
      expect(count('ask'), 1);

      // Not at the next start either.
      container.dispose();
      container = newProcess();
      await startApp(tester);
      expect(count('ask'), 1);

      // Allowed in the system's settings meanwhile.
      display.state = null;
      await comeBack(tester);
      expect(shownName(), 'MDMA');

      display
        ..state = LiveDisplayState.notAllowed
        ..allowsWhenAsked = true;
      await want(wanted: false);
      await settle(tester);
      await want();
      await settle(tester);
      expect(count('ask'), 2);
      expect(display.shown, isNotNull);
    });
  });

  testDisplay('an answer that is read again after a failed read is no new one: '
      'the system does not ask', (tester) async {
    const yes = SettingRead(true, SettingSource.stored);
    var isBroken = false;
    final answers = StreamController<SettingRead<bool>>.broadcast();
    addTearDown(answers.close);
    container.dispose();
    container = newProcess(
      overrides: [
        liveDisplayWantedSettingProvider.overrideWith((ref) {
          if (isBroken) {
            scheduleMicrotask(
              () => answers.addError(const FormatException('x')),
            );
          }
          return answers.stream;
        }),
      ],
    );
    display.state = LiveDisplayState.notAllowed;
    await dose('i1');
    await startApp(tester);
    answers.add(yes);
    await settle(tester);
    isBroken = true;
    answers.addError(const FormatException('x'));
    // Until Riverpod gives up: before that it counts as loading.
    for (var n = 0; n < 12; n++) {
      await tester.pump(const Duration(seconds: 7));
      await spin(tester);
    }
    final failed = container.read(liveDisplayWantedSettingProvider);
    expect(failed.hasError && !failed.isLoading, isTrue);
    isBroken = false;
    answers.add(yes);
    await settle(tester);
    expect(count('ask'), 0);

    answers.add(const SettingRead(false, SettingSource.stored));
    await settle(tester);
    answers.add(yes);
    await settle(tester);
    expect(count('ask'), 1);
  });

  testDisplay('without names never shows one, although the wish for it is told '
      'before the names are', (tester) async {
    container.dispose();
    container = newProcess(
      overrides: [
        hideSubstanceNamesSettingProvider.overrideWith(
          (ref) => Stream.value(const SettingRead(false, SettingSource.absent)),
        ),
      ],
    );
    await dose('i1');
    await startApp(tester);
    await container
        .read(settingsRepositoryProvider)
        .writeLiveDisplayAnswer(isWanted: true, hideNames: true);
    await settle(tester);
    expect(container.read(substanceNamesVisibleProvider), isTrue);
    expect(shownName(), isNull);
    expect(count('start'), 0);
  });

  group('the content', () {
    testDisplay('follows the journal, and ends with the effects', (
      tester,
    ) async {
      await startWanted(tester);
      expect(display.shown, isNull);
      expect(count('start') + count('update'), 0);
      await dose('i1');
      await settle(tester);
      expect(shownName(), 'MDMA');
      await dose('i2', at: start, substance: 'Caffeine');
      await settle(tester);
      expect(shownName(), 'Caffeine');
      expect(count('start'), 1);
      expect(count('update'), 1);

      final left = display.shown!.showUntil.difference(clock.now());
      clock.advance(left);
      await tester.pump(left);
      await settle(tester);
      expect(display.shown, isNull);
      expect((await record()).shown, isNull);
    });

    testDisplay('loses its name at once when names are hidden', (tester) async {
      await dose('i1');
      await startWanted(tester);
      final gate = Completer<void>();
      runner = (input, now) async {
        await gate.future;
        return surfaceContentOf(input, now);
      };
      await hideNames();
      await spin(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      expect((await record()).shown!.isNamed, isFalse);
      gate.complete();
      await settle(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      await hideNames(hide: false);
      await settle(tester);
      expect(shownName(), 'MDMA');
    });

    testDisplay('waits for the foreground to start, not to change', (
      tester,
    ) async {
      await startWanted(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await dose('i1');
      await settle(tester);
      expect(count('start'), 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(shownName(), 'MDMA');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await dose('i2', at: start, substance: 'Caffeine');
      await settle(tester);
      expect(shownName(), 'Caffeine');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
    });
  });

  group('one left by an earlier process', () {
    for (final change in ['the names', 'the answer', 'the journal']) {
      testDisplay('is put right at the start: $change changed before it was '
          'killed', (tester) async {
        await dose('i1');
        await startWanted(tester);
        expect(shownName(), 'MDMA');
        container.dispose();
        final settings = SettingsRepository(db);
        switch (change) {
          case 'the names':
            await settings.write(SettingKey.hideSubstanceNames, true);
          case 'the answer':
            await settings.write(SettingKey.liveDisplayWanted, false);
          case _:
            await db.delete(db.ingestions).go();
        }
        container = newProcess();
        await startApp(tester);
        expect(
          display.shown,
          change == 'the names' ? isA<ActiveWithoutNames>() : isNull,
        );
      });
    }

    testDisplay('is written again even when nothing changed', (tester) async {
      await dose('i1');
      await startWanted(tester);
      container.dispose();
      final before = count('update');
      container = newProcess();
      await startApp(tester);
      expect(count('update'), before + 1);
      expect(count('start'), 1);
    });

    testDisplay('and killed before it could be remembered is put right '
        'too', (tester) async {
      await dose('i1');
      await startWanted(tester);
      container.dispose();
      await SettingsRepository(db)
          .write(SettingKey.liveDisplayRecord, LiveDisplayRecord.empty);
      await SettingsRepository(db).write(SettingKey.hideSubstanceNames, true);
      container = newProcess();
      await startApp(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      expect((await record()).shown, isNotNull);
    });
  });

  group('ended by hand', () {
    testDisplay('stays away until a new dose, also after a new start', (
      tester,
    ) async {
      await dose('i1');
      await startWanted(tester);
      display.endByHand();
      await comeBack(tester);
      await insertRawExperience(db, uuid('e2'));
      await dose(
        'i2',
        experience: 'e2',
        at: taken.subtract(const Duration(minutes: 5)),
      );
      await settle(tester);
      expect(display.shown, isNull);
      expect((await record()).endedFor, taken);

      container.dispose();
      display.whenNothing = LiveDisplayState.nothing;
      container = newProcess();
      await startApp(tester);
      expect(display.shown, isNull);
      expect(count('start'), 1);

      await dose('i3', at: start);
      await settle(tester);
      expect(display.shown, isNotNull);
    });

    testDisplay('while the app was closed, and the system does not say so', (
      tester,
    ) async {
      await dose('i1');
      await startWanted(tester);
      container.dispose();
      display.endByHand(isTold: false);
      container = newProcess();
      await startApp(tester);
      expect(display.shown, isNull);
      expect((await record()).endedFor, taken);
    });

    testDisplay('between the look and a change is not a failure', (
      tester,
    ) async {
      await dose('i1');
      await startWanted(tester);
      display.onCall = (call) {
        if (call == 'update') display.endByHand();
        return null;
      };
      await hideNames();
      await settle(tester);
      expect(display.shown, isNull);
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(display.shown, isNull);
      expect((await record()).endedFor, taken);
    });
  });

  testDisplay('one with a limited life is renewed when the app comes '
      'back', (tester) async {
    display.maxLife = const Duration(hours: 4);
    await dose('i1');
    await startWanted(tester);
    expect(count('start'), 1);
    await comeBack(tester, const Duration(minutes: 29));
    expect(count('start'), 1);
    await comeBack(tester, const Duration(minutes: 1));
    expect(count('start'), 2);
    expect(
      (await record()).shown!.startedAt,
      start.add(const Duration(minutes: 30)),
    );
  });

  group('the system', () {
    testDisplay('refuses to start one: tried again with the next return, not '
        'by a timer', (tester) async {
      display.results['start'] = LiveDisplayResult.refused;
      await dose('i1');
      await startWanted(tester);
      final before = count('start');
      expect(before, greaterThan(0));
      await tester.pump(const Duration(minutes: 10));
      await settle(tester);
      expect(count('start'), before);
      expect(await record(), LiveDisplayRecord.empty);
      display.results.clear();
      await comeBack(tester);
      expect(shownName(), 'MDMA');
    });

    testDisplay('refuses to renew one: it is changed instead', (tester) async {
      display.maxLife = const Duration(hours: 4);
      await dose('i1');
      await startWanted(tester);
      display.results['start'] = LiveDisplayResult.refused;
      await dose('i2', at: start, substance: 'Caffeine');
      clock.advance(const Duration(hours: 1));
      await settle(tester);
      expect(count('start'), 2);
      expect(shownName(), 'Caffeine');
      expect(count('end'), 0);
      expect((await record()).shown!.startedAt, start);
    });

    testDisplay('no longer allows a change: what may be left is '
        'ended', (tester) async {
      await dose('i1');
      await startWanted(tester);
      display.results['update'] = LiveDisplayResult.notAllowed;
      await hideNames();
      await settle(tester);
      expect(count('end'), 1);
      expect(display.shown, isNot(isA<ActiveWithNames>()));
    });

    testDisplay('no longer allows it: that is told, and it was not ended by '
        'hand', (tester) async {
      await startWanted(tester);
      display.results['start'] = LiveDisplayResult.notAllowed;
      await dose('i1');
      await settle(tester);
      expect(
        container.read(liveDisplayControllerProvider),
        LiveDisplayState.notAllowed,
      );
      display.results.clear();
      await comeBack(tester);
      expect(shownName(), 'MDMA');
    });

    for (final throws in [false, true]) {
      testDisplay('fails to change one (${throws ? 'throws' : 'says so'}): it '
          'ends, and is tried again, waiting longer', (tester) async {
        await dose('i1');
        await startWanted(tester);
        display.onCall = (call) {
          if (call != 'update' && call != 'start') return null;
          if (throws) throw StateError('MDMA');
          display.results[call] = LiveDisplayResult.failed;
          return null;
        };
        await hideNames();
        await spin(tester);
        expect(display.shown, isNull);
        var tries = count('start') + count('update');
        await settle(tester);
        for (final wait in [
          ...LiveDisplayController.retries,
          LiveDisplayController.retries.last,
        ]) {
          tries = count('start') + count('update');
          await tester.pump(wait - const Duration(seconds: 1));
          await spin(tester);
          expect(count('start') + count('update'), tries, reason: '$wait');
          await tester.pump(const Duration(seconds: 1));
          await spin(tester);
          expect(count('start') + count('update'), tries + 1);
        }
        display
          ..onCall = null
          ..results.clear();
        await comeBack(tester);
        expect(display.shown, isA<ActiveWithoutNames>());
      });
    }

    testDisplay('fails to end one: it is tried again', (tester) async {
      await dose('i1');
      await startWanted(tester);
      display.results['end'] = LiveDisplayResult.failed;
      await want(wanted: false);
      await settle(tester);
      expect(display.shown, isNotNull);
      display.results.clear();
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(display.shown, isNull);
    });

    testDisplay('does not say what is on show: nothing starts, and a name '
        'that is hidden goes', (tester) async {
      await dose('i1');
      await startWanted(tester);
      display.onCall = (call) =>
          call == 'look' ? Completer<void>().future : null;
      await hideNames();
      await spin(tester);
      expect(shownName(), 'MDMA');
      await tester.pump(LiveDisplayController.lookLimit);
      await spin(tester);
      expect(display.shown, isNull);
      expect(count('start'), 1);
      // The last known answer stays.
      expect(
        container.read(liveDisplayControllerProvider),
        LiveDisplayState.onShow,
      );
      await tester.pump(LiveDisplayController.lookLimit);
      await spin(tester);
      display.onCall = null;
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
    });
  });

  group('a hidden name', () {
    testDisplay('goes from one that the system has ended, also when it '
        'refuses to start another', (tester) async {
      for (final result in [
        LiveDisplayResult.refused,
        LiveDisplayResult.notAllowed,
      ]) {
        await dose('i1');
        await startWanted(tester);
        expect(shownName(), 'MDMA');
        display
          ..state = LiveDisplayState.endedBySystem
          ..results['start'] = result;
        await hideNames();
        await settle(tester);
        expect(display.shown, isNull, reason: '$result');
        display
          ..state = null
          ..results.clear();
        await db.delete(db.ingestions).go();
        await hideNames(hide: false);
        await settle(tester);
      }
    });

    testDisplay('goes also when the change that showed it failed after it '
        'was on the screen, and so did the end', (tester) async {
      await SettingsRepository(db).write(SettingKey.hideSubstanceNames, true);
      await dose('i1');
      await startWanted(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      display
        ..failsAfterwards.add('update')
        ..results['end'] = LiveDisplayResult.failed;
      await hideNames(hide: false);
      await settle(tester);
      expect(shownName(), 'MDMA');

      display
        ..results.clear()
        ..state = LiveDisplayState.unknown;
      await hideNames();
      await settle(tester);
      expect(display.shown, isNull);
    });

    testDisplay('goes also when the app was killed right after the change '
        'that showed it', (tester) async {
      await SettingsRepository(db).write(SettingKey.hideSubstanceNames, true);
      await dose('i1');
      await startWanted(tester);
      final killed = Completer<void>();
      display.onCall = (call) {
        if (call != 'update') return null;
        // On the screen, and the app never hears of it.
        display.shown = ActiveWithNames(
          lastTakenAt: taken,
          showUntil: display.shown!.showUntil,
          substance: 'MDMA',
          isEndKnown: true,
        );
        return killed.future;
      };
      await hideNames(hide: false);
      await settle(tester);
      expect(shownName(), 'MDMA');
      expect((await record()).shown!.isNamed, isTrue);
      container.dispose();
      await SettingsRepository(db).write(SettingKey.hideSubstanceNames, true);
      display
        ..onCall = null
        ..state = LiveDisplayState.unknown;
      container = newProcess();
      await startApp(tester);
      expect(display.shown, isNull);
    });

    testDisplay('is not given to the system while the note of it cannot be '
        'stored', (tester) async {
      await SettingsRepository(db).write(SettingKey.hideSubstanceNames, true);
      await dose('i1');
      await startWanted(tester);
      await db.customStatement(
        'CREATE TRIGGER stuck BEFORE UPDATE ON setting '
        "WHEN new.key = 'liveDisplay.record' "
        "BEGIN SELECT RAISE(ABORT, 'x'); END",
      );
      await hideNames(hide: false);
      await settle(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      await db.customStatement('DROP TRIGGER stuck');
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(shownName(), 'MDMA');
    });

    testDisplay('that is hidden while the note is stored is not given to the '
        'system', (tester) async {
      var isVisible = false;
      container.dispose();
      container = newProcess(
        overrides: [
          substanceNamesVisibleProvider.overrideWith((ref) => isVisible),
        ],
      );
      await dose('i1');
      await startWanted(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      final names = <String?>[];
      display.onCall = (call) {
        names.add(shownName());
        return null;
      };
      final gate = faults.gate = Completer<void>();
      isVisible = true;
      container.invalidate(substanceNamesVisibleProvider);
      await settle(tester);
      expect(faults.isWaiting, isTrue);
      isVisible = false;
      container.invalidate(substanceNamesVisibleProvider);
      gate.complete();
      await settle(tester);
      await comeBack(tester);
      expect(names, everyElement(isNull));
      expect(display.shown, isA<ActiveWithoutNames>());
    });

    testDisplay('that is hidden while the note is stored is not given to the '
        'system either when only the database says so', (tester) async {
      var isVisible = false;
      container.dispose();
      container = newProcess(
        overrides: [
          substanceNamesVisibleProvider.overrideWith((ref) => isVisible),
        ],
      );
      await dose('i1');
      await startWanted(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
      final names = <String?>[];
      display.onCall = (call) {
        names.add(shownName());
        return null;
      };
      final gate = faults.gate = Completer<void>();
      isVisible = true;
      container.invalidate(substanceNamesVisibleProvider);
      await settle(tester);
      expect(faults.isWaiting, isTrue);
      final hidden = hideNames();
      gate.complete();
      await settle(tester);
      await hidden;
      await comeBack(tester);
      expect(container.read(substanceNamesVisibleProvider), isTrue);
      expect(names, everyElement(isNull));
      expect(display.shown, isA<ActiveWithoutNames>());
    });

    testDisplay('is not shown while the database does not say whether names '
        'are hidden', (tester) async {
      container.dispose();
      container = newProcess(
        overrides: [
          hideSubstanceNamesSettingProvider.overrideWith(
            (ref) =>
                Stream.value(const SettingRead(false, SettingSource.absent)),
          ),
        ],
      );
      await SettingsRepository(db).write(SettingKey.liveDisplayWanted, true);
      faults.key = SettingKey.hideSubstanceNames.name;
      await dose('i1');
      await startApp(tester);
      expect(container.read(substanceNamesVisibleProvider), isTrue);
      expect(count('look'), greaterThan(0));
      expect(count('start'), 0);

      faults.key = null;
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(shownName(), 'MDMA');
    });
  });

  group('what is remembered', () {
    testDisplay('is read again by itself after a read that failed', (
      tester,
    ) async {
      faults.key = SettingKey.liveDisplayRecord.name;
      await dose('i1');
      await startWanted(tester);
      expect(count('start'), 0);
      faults.key = null;
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(shownName(), 'MDMA');
    });

    testDisplay('does not take one that the app ended before it could read '
        'the record for one ended by hand', (tester) async {
      await dose('i1');
      await startWanted(tester);
      container.dispose();
      final settings = SettingsRepository(db);
      await settings.write(SettingKey.hideSubstanceNames, true);
      faults.key = SettingKey.liveDisplayRecord.name;
      container = newProcess();
      await startApp(tester);
      expect(display.shown, isNull);
      faults.key = null;
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
    });

    testDisplay('is read again after a read that failed: one ended by hand '
        'does not come back', (tester) async {
      final settings = SettingsRepository(db);
      await settings.write(SettingKey.liveDisplayWanted, true);
      await settings.write(
        SettingKey.liveDisplayRecord,
        LiveDisplayRecord(endedFor: taken),
      );
      faults.key = SettingKey.liveDisplayRecord.name;
      await dose('i1');
      await startApp(tester);
      expect(count('look'), greaterThan(0));
      expect(count('start'), 0);
      faults.key = null;
      await tester.pump(LiveDisplayController.retries.first);
      await settle(tester);
      expect(count('start'), 0);
      await dose('i2', at: start);
      await settle(tester);
      expect(display.shown, isNotNull);
    });
  });

  testDisplay('"not at all" and then yes brings back one that was ended by '
      'hand', (tester) async {
    await dose('i1');
    await startWanted(tester);
    display.endByHand();
    await comeBack(tester);
    expect(display.shown, isNull);
    await want(wanted: false);
    await settle(tester);
    await want();
    await settle(tester);
    expect(shownName(), 'MDMA');
  });

  testDisplay('the system asks also when it did not say at first that it is '
      'not allowed', (tester) async {
    await dose('i1');
    await startApp(tester);
    display.state = LiveDisplayState.unknown;
    await want();
    await settle(tester);
    expect(count('ask'), 0);
    display
      ..state = LiveDisplayState.notAllowed
      ..allowsWhenAsked = true;
    await tester.pump(LiveDisplayController.retries.first);
    await settle(tester);
    expect(count('ask'), 1);
    expect(display.shown, isNotNull);
  });

  group('a provider that throws', () {
    testDisplay('for the content does not end the controller: a name that is '
        'hidden still goes, and the content comes back', (tester) async {
      var isBroken = false;
      container.dispose();
      container = newProcess(
        overrides: [
          surfaceReadingProvider.overrideWith(
            (ref) => isBroken ? throw StateError('MDMA') : surfaceReading(ref),
          ),
        ],
      );
      await dose('i1');
      await startWanted(tester);
      final looked = count('look');
      isBroken = true;
      container.invalidate(surfaceReadingProvider);
      await spin(tester);
      expect(count('look'), greaterThan(looked));
      expect(shownName(), 'MDMA');
      await hideNames();
      await spin(tester);
      expect(display.shown, isA<ActiveWithoutNames>());

      isBroken = false;
      await hideNames(hide: false);
      await comeBack(tester);
      expect(shownName(), 'MDMA');
      expect(
        await tester.runAsync(container.read(workInFlightProvider).stopAll),
        isTrue,
      );
    });

    testDisplay('for the names hides them', (tester) async {
      var isBroken = false;
      container.dispose();
      container = newProcess(
        overrides: [
          substanceNamesVisibleProvider.overrideWith(
            (ref) => isBroken
                ? throw StateError('MDMA')
                : substanceNamesVisible(ref),
          ),
        ],
      );
      await dose('i1');
      await startWanted(tester);
      isBroken = true;
      container.invalidate(substanceNamesVisibleProvider);
      await spin(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
    });
  });

  group('without a journal', () {
    final leftover = ActiveWithNames(
      lastTakenAt: taken,
      showUntil: start.add(const Duration(hours: 5)),
      substance: 'MDMA',
      isEndKnown: true,
    );

    /// A device without a journal, with [leftover] on show.
    void empty({LiveDisplayPort? over}) {
      container.dispose();
      ports = FakeInitializationPorts(FakeDevice());
      container = newProcess(over: over);
      display.shown = leftover;
    }

    testDisplay('one that a wipe left ends at the welcome screen, also one '
        'that is listed late, and then nobody looks', (tester) async {
      empty();
      await startApp(tester);
      expect(container.read(launchControllerProvider), isA<LaunchWelcome>());
      expect(display.calls, ['look', 'end']);
      expect(display.shown, isNull);

      for (final wait in LiveDisplayController.leftoverLooks) {
        display.shown = leftover;
        await tester.pump(wait);
        await spin(tester);
        expect(display.shown, isNull);
      }
      display.shown = leftover;
      await tester.pump(const Duration(hours: 1));
      await spin(tester);
      expect(count('look'), 3);

      await comeBack(tester);
      expect(display.shown, isNull);
      expect(display.calls.toSet(), {'look', 'end'});
    });

    testDisplay('and at the choice after it', (tester) async {
      empty();
      await startApp(tester);
      final launch = container.read(launchControllerProvider.notifier);
      await launch.confirmWelcome();
      expect(container.read(launchControllerProvider), isA<LaunchChoice>());
      display.shown = leftover;
      await settle(tester);
      expect(display.shown, isNull);
    });

    testDisplay('one that the system ended goes too', (tester) async {
      empty();
      display.state = LiveDisplayState.endedBySystem;
      await startApp(tester);
      expect(display.calls, ['look', 'end']);
    });

    testDisplay('an end that fails is tried at the next look, and holds up '
        'nothing', (tester) async {
      empty();
      display.onCall = (call) =>
          call == 'end' ? throw StateError('MDMA') : null;
      await startApp(tester);
      expect(container.read(launchControllerProvider), isA<LaunchWelcome>());
      expect(display.shown, isNotNull);
      display.onCall = null;
      await tester.pump(LiveDisplayController.leftoverLooks.first);
      await spin(tester);
      expect(display.shown, isNull);
    });

    testDisplay('nothing is ended where nothing is on show, or nothing is '
        'said', (tester) async {
      for (final state in [
        LiveDisplayState.nothing,
        LiveDisplayState.notAllowed,
        LiveDisplayState.endedByUser,
        LiveDisplayState.unknown,
      ]) {
        empty();
        display.state = state;
        await startApp(tester);
      }
      expect(display.calls.toSet(), {'look'});
    });

    testDisplay('a phone that can have none is asked once', (tester) async {
      empty();
      display.state = LiveDisplayState.unsupported;
      await startApp(tester);
      await tester.pump(const Duration(minutes: 1));
      await spin(tester);
      expect(display.calls, ['look']);
    });

    testDisplay('a look under way when the user goes on ends nothing, and the '
        'journal waits for it', (tester) async {
      empty();
      final gate = Completer<void>();
      display.onCall = (call) => call == 'look' ? gate.future : null;
      await startApp(tester);
      final launch = container.read(launchControllerProvider.notifier);
      await launch.confirmWelcome();
      await launch.startFresh();
      await settle(tester);
      expect(display.calls, ['look']);
      display.onCall = null;
      gate.complete();
      await settle(tester);
      // No answer is stored: the first look of the journal ends it.
      expect(display.calls.take(3), ['look', 'look', 'end']);
      expect(display.shown, isNull);
      await tester.pump(const Duration(minutes: 1));
      await settle(tester);
      expect(count('end'), 1);
    });

    testDisplay('none is looked for while the start fails: there may be a '
        'journal', (tester) async {
      container.dispose();
      ports = FakeInitializationPorts(
        FakeDevice.onboarded()..databaseUnreadable = true,
      );
      container = newProcess();
      display.shown = leftover;
      await startApp(tester);
      await comeBack(tester);
      expect(container.read(launchControllerProvider), isA<LaunchFailed>());
      expect(display.calls, isEmpty);
    });
  });

  group('the stop', () {
    testDisplay('waits for the call under way, and nothing begins after '
        'it', (tester) async {
      await startWanted(tester);
      final gate = Completer<void>();
      display.onCall = (call) => call == 'start' ? gate.future : null;
      await dose('i1');
      await settle(tester);
      await hideNames();
      await spin(tester);
      final before = display.calls.length;
      final work = container.read(workInFlightProvider);
      bool? ended;
      unawaited(work.stopAll().then((all) => ended = all));
      await spin(tester);
      expect(ended, isNull);
      gate.complete();
      await spin(tester);
      expect(ended, isTrue);
      await dose('i2', at: start);
      await settle(tester);
      await comeBack(tester);
      await tester.pump(const Duration(hours: 13));
      await settle(tester);
      expect(display.calls, hasLength(before));
      // The end of the display is the wipe's.
      expect(await record(), LiveDisplayRecord.empty);
    });

    testDisplay('does not say that it ended while the system has not '
        'answered', (tester) async {
      await startWanted(tester);
      display.onCall = (call) =>
          call == 'start' ? Completer<void>().future : null;
      await dose('i1');
      await settle(tester);
      final work = container.read(workInFlightProvider);
      bool? ended;
      unawaited(work.stopAll().then((all) => ended = all));
      await tester.pump(work.timeout);
      await spin(tester);
      expect(ended, isFalse);
    });

    testDisplay('after a look that was under way begins nothing', (
      tester,
    ) async {
      await dose('i1');
      await startWanted(tester);
      final gate = Completer<void>();
      display.onCall = (call) => call == 'look' ? gate.future : null;
      await hideNames();
      await spin(tester);
      final before = display.calls.length;
      final stopped = container
          .read(liveDisplayControllerProvider.notifier)
          .stop();
      gate.complete();
      await spin(tester);
      await stopped;
      expect(display.calls, hasLength(before));
    });

    testDisplay('with a pass that waits for its turn: after a wipe that was '
        'cancelled the controller works again', (tester) async {
      await startWanted(tester);
      final gate = Completer<void>();
      display.onCall = (call) => call == 'start' ? gate.future : null;
      await dose('i1');
      await settle(tester);
      await hideNames();
      await spin(tester);
      ports.failures[PortOp.closeDatabase] = const StorageFailed('x');
      final outcome = container
          .read(launchControllerProvider.notifier)
          .wipeAllData();
      await spin(tester);
      display.onCall = null;
      gate.complete();
      await settle(tester);
      expect(await outcome, isA<WipeCancelled>());
      await settle(tester);
      expect(display.shown, isA<ActiveWithoutNames>());
    });
  });
}

/// Fails every read of the setting [key], and makes the writes of the record
/// wait for [gate].
final class _FailingReads extends QueryInterceptor {
  String? key;
  Completer<void>? gate;

  /// Whether a write has come to the [gate].
  bool isWaiting = false;

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (gate case final gate?
        when args.contains(SettingKey.liveDisplayRecord.name)) {
      isWaiting = true;
      await gate.future;
    }
    return await executor.runInsert(statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => args.contains(key) && key != null
      ? Future.error(const FormatException('MDMA'))
      : executor.runSelect(statement, args);
}
