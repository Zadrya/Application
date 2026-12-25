// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';

import '../fake_initialization_ports.dart';

const _workTimeout = Duration(seconds: 10);

/// A running app: a container over [ports], with every state it went through.
final class _App {
  /// Only a test whose work never ends shortens [workTimeout]: a busy machine
  /// can take longer than any short one.
  new(this.ports, {Duration workTimeout = _workTimeout})
    : work = WorkInFlight(timeout: workTimeout) {
    container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(ports),
        workInFlightProvider.overrideWithValue(work),
      ],
    );
    container.listen(
      launchControllerProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
  }

  final FakeInitializationPorts ports;
  final WorkInFlight work;
  late final ProviderContainer container;
  final List<LaunchState> states = [];

  LaunchController get controller =>
      container.read(launchControllerProvider.notifier);

  LaunchState get state => container.read(launchControllerProvider);

  /// Lets the pending work finish and returns the state it ends in.
  Future<LaunchState> settled() async {
    for (var i = 0; i < 100; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return state;
  }
}

void main() {
  final apps = <_App>[];

  _App start(
    FakeDevice device, {
    Map<PortOp, InitializationFailure>? fail,
    Duration workTimeout = _workTimeout,
  }) {
    final app = _App(
      FakeInitializationPorts(device, failures: fail),
      workTimeout: workTimeout,
    );
    apps.add(app);
    return app;
  }

  tearDown(() {
    for (final app in apps) {
      app.container.dispose();
    }
    apps.clear();
  });

  test('an unfinished database whose key was lost is deleted, and the '
      'welcome screen comes again', () async {
    final device = FakeDevice(hasDatabase: true, onboardingPending: true);
    final app = start(device);

    expect(await app.settled(), isA<LaunchWelcome>());
    expect(device.databaseDiscards, 1);
    expect(device.keyWrites, 1);

    await app.controller.confirmWelcome();
    expect(app.state, isA<LaunchChoice>());
    await app.controller.startFresh();
    expect(app.state, isA<LaunchReady>());
    expect(device.onboardingPending, isFalse);
  });

  test('a database without its key and without the marker stops at the '
      'missing key and is kept', () async {
    final device = FakeDevice(hasDatabase: true, onboardingDone: true);
    final app = start(device);

    expect(
      await app.settled(),
      isA<LaunchFailed>().having(
        (s) => s.failure,
        'failure',
        isA<KeyMissingForExistingDatabase>(),
      ),
    );
    expect(device.hasDatabase, isTrue);
    expect(device.databaseDiscards, 0);
  });

  test('a fresh install shows the welcome screen before creating a key, '
      'then the choice, then the tabs', () async {
    final device = FakeDevice();
    final app = start(device);

    expect(app.state, isA<LaunchChecking>());
    expect(await app.settled(), isA<LaunchWelcome>());
    expect(app.ports.calls, [
      PortOp.isWipePending,
      PortOp.discardRetiredMarker,
      PortOp.databaseExists,
      PortOp.oldWidgetRemains,
      PortOp.wasWipeCompleted,
    ]);
    expect(app.container.read(lastWipeProvider), isNull);
    expect(device.keyWrites, 0);

    await app.controller.confirmWelcome();
    expect(app.state, isA<LaunchChoice>());
    expect(device.keyWrites, 1);
    expect(app.states.whereType<LaunchInitializing>().map((s) => s.step), [
      null,
      // The wipe step is announced only when a wipe is pending.
      ...InitializationStep.values.skip(1).take(5),
    ]);

    await app.controller.startFresh();
    expect(app.state, isA<LaunchReady>());
    expect(device.onboardingDone, isTrue);
  });

  test('a later launch runs the check and goes straight to the tabs', () async {
    final device = FakeDevice.onboarded();
    final app = start(device);

    expect(await app.settled(), isA<LaunchReady>());
    expect(app.ports.calls, contains(PortOp.openDatabase));
    expect(app.states.whereType<LaunchWelcome>(), isEmpty);
  });

  test('an onboarding left halfway shows the welcome screen again', () async {
    final device = FakeDevice(hasKey: true, hasDatabase: true);
    final app = start(device);

    expect(await app.settled(), isA<LaunchWelcome>());
    await app.controller.confirmWelcome();

    expect(app.state, isA<LaunchChoice>());
    expect(device.keyWrites, 0);
  });

  test(
    'an iOS reinstall shows the welcome screen and reuses the key',
    () async {
      final device = FakeDevice(hasKey: true);
      final app = start(device);

      expect(await app.settled(), isA<LaunchWelcome>());
      await app.controller.confirmWelcome();

      expect(app.state, isA<LaunchChoice>());
      expect(device.keyWrites, 0);
      expect(device.hasDatabase, isTrue);
    },
  );

  test('a database without its key fails closed at every retry', () async {
    final device = FakeDevice(hasDatabase: true);
    final app = start(device);

    final failed = await app.settled();
    expect(
      failed,
      isA<LaunchFailed>()
          .having((s) => s.step, 'step', InitializationStep.key)
          .having(
            (s) => s.failure,
            'failure',
            isA<KeyMissingForExistingDatabase>(),
          ),
    );

    await app.controller.retry();
    expect(app.state, isA<LaunchFailed>());
    expect(device.keyWrites, 0);
    expect(device.hasDatabase, isTrue);
  });

  test('a key store failure after the welcome screen can be retried', () async {
    final device = FakeDevice();
    final app = start(
      device,
      fail: {PortOp.createKey: const KeyStoreUnavailable('locked')},
    );
    await app.settled();

    await app.controller.confirmWelcome();
    expect(
      app.state,
      isA<LaunchFailed>().having(
        (s) => s.failure,
        'failure',
        isA<KeyStoreUnavailable>(),
      ),
    );

    app.ports.failures.clear();
    await app.controller.retry();
    expect(app.state, isA<LaunchChoice>());
  });

  test('a failed check at start can be retried', () async {
    final device = FakeDevice();
    final app = start(
      device,
      fail: {PortOp.databaseExists: const StorageFailed('no directory')},
    );
    expect(await app.settled(), isA<LaunchFailed>());

    app.ports.failures.clear();
    await app.controller.retry();

    expect(app.state, isA<LaunchWelcome>());
  });

  test('a failed check on a later launch can be retried', () async {
    final device = FakeDevice.onboarded();
    final app = start(
      device,
      fail: {PortOp.excludeFromBackup: const BackupExclusionFailed('set')},
    );
    expect(
      await app.settled(),
      isA<LaunchFailed>().having(
        (s) => s.step,
        'step',
        InitializationStep.backupExclusion,
      ),
    );

    app.ports.failures.clear();
    await app.controller.retry();

    expect(app.state, isA<LaunchReady>());
  });

  test('a failed "Start fresh" can be retried', () async {
    final device = FakeDevice();
    final app = start(device);
    await app.settled();
    await app.controller.confirmWelcome();
    app.ports.failures[PortOp.markOnboardingDone] = const StorageFailed('full');

    await app.controller.startFresh();
    expect(
      app.state,
      isA<LaunchFailed>().having(
        (s) => s.step,
        'step',
        InitializationStep.onboarding,
      ),
    );

    app.ports.failures.clear();
    await app.controller.retry();
    expect(app.state, isA<LaunchReady>());
  });

  group('an import that ends the onboarding (ADR 0051)', () {
    Future<_App> atChoice([FakeDevice? device]) async {
      final app = start(device ?? FakeDevice());
      await app.settled();
      await app.controller.confirmWelcome();
      expect(app.state, isA<LaunchChoice>());
      return app;
    }

    test(
      'opens the tabs once it is committed and the marker is gone',
      () async {
        final app = await atChoice();
        expect(
          await app.controller.finishWithImport(app.ports.importJournal),
          isTrue,
        );
        expect(app.state, isA<LaunchReady>());
        final device = app.ports.device;
        expect(device.imported && device.onboardingDone, isTrue);
        expect(device.onboardingPending, isFalse);
      },
    );

    test('is refused anywhere but at the choice', () async {
      Future<bool> commit(Future<void> Function() markDone) async =>
          fail('nothing may be written');
      final app = start(FakeDevice());
      expect(await app.controller.finishWithImport(commit), isFalse);
      expect(await app.settled(), isA<LaunchWelcome>());
      expect(await app.controller.finishWithImport(commit), isFalse);
      await app.controller.confirmWelcome();
      await app.controller.startFresh();
      expect(app.state, isA<LaunchReady>());
      expect(await app.controller.finishWithImport(commit), isFalse);
    });

    test('keeps every other action out while it is written', () async {
      final app = await atChoice();
      final hold = Completer<void>();
      final finishing = app.controller.finishWithImport((markDone) async {
        await hold.future;
        return false;
      });
      await app.controller.startFresh();
      expect(await app.controller.finishWithImport((_) async => true), isFalse);
      expect(app.state, isA<LaunchChoice>());
      expect(app.ports.calls, isNot(contains(PortOp.markOnboardingDone)));

      hold.complete();
      expect(await finishing, isTrue);
      expect(app.state, isA<LaunchChoice>(), reason: 'nothing was written');
      await app.controller.startFresh();
      expect(app.state, isA<LaunchReady>());
    });

    test('that fails is thrown on, and the choice stays', () async {
      final app = await atChoice();
      app.ports.failures[PortOp.commitImport] = const StorageFailed('full');
      await expectLater(
        app.controller.finishWithImport(app.ports.importJournal),
        throwsA(isA<StorageFailed>()),
      );
      expect(app.state, isA<LaunchChoice>());
      expect(app.ports.device.onboardingDone, isFalse);
      await app.controller.startFresh();
      expect(app.state, isA<LaunchReady>());
    });

    test('whose marker cannot be removed is retried without a second '
        'import', () async {
      final app = await atChoice();
      app.ports.failures[PortOp.clearOnboardingPending] = const StorageFailed(
        'read-only',
      );
      expect(
        await app.controller.finishWithImport(app.ports.importJournal),
        isTrue,
      );
      expect(
        app.state,
        isA<LaunchFailed>().having(
          (s) => s.step,
          'step',
          InitializationStep.onboarding,
        ),
      );
      app.ports.failures.clear();
      await app.controller.retry();
      expect(app.state, isA<LaunchReady>());
      expect(
        app.ports.calls.where((op) => op == PortOp.importRows),
        hasLength(1),
      );
    });

    test('is not reported as failed for an unexpected error after the '
        'commit', () async {
      final app = await atChoice();
      app.ports.crashAfter = PortOp.clearOnboardingPending;
      expect(
        await app.controller.finishWithImport(app.ports.importJournal),
        isTrue,
      );
      expect(app.state, isA<LaunchFailed>());
      app.ports.crashAfter = null;
      await app.controller.retry();
      expect(app.state, isA<LaunchReady>());
    });
  });

  test('a failure a retry cannot fix offers no retry', () async {
    final device = FakeDevice.onboarded();
    final app = start(
      device,
      fail: {PortOp.openDatabase: const DatabaseFromNewerApp('v2')},
    );
    final failed = await app.settled();
    final calls = app.ports.calls.length;

    await app.controller.retry();

    expect(app.state, same(failed));
    expect(app.ports.calls, hasLength(calls));
  });

  test('an unexpected error becomes a failure that can be retried', () async {
    final device = FakeDevice();
    final app = start(device);
    await app.settled();
    app.ports.crashAfter = PortOp.excludeFromBackup;

    await app.controller.confirmWelcome();
    expect(
      app.state,
      isA<LaunchFailed>()
          .having((s) => s.step, 'step', InitializationStep.backupExclusion)
          .having((s) => s.failure, 'failure', isA<StorageFailed>())
          .having(
            (s) => s.failure.detail,
            'detail',
            'unexpected SimulatedCrash',
          ),
    );

    app.ports.crashAfter = null;
    await app.controller.retry();
    expect(app.state, isA<LaunchChoice>());
  });

  test(
    'an unexpected error at start or on "Start fresh" is a failure too',
    () async {
      final first = start(FakeDevice());
      first.ports.crashAfter = PortOp.databaseExists;
      expect(
        await first.settled(),
        isA<LaunchFailed>().having(
          (s) => s.step,
          'step',
          InitializationStep.key,
        ),
      );

      final second = start(FakeDevice());
      await second.settled();
      await second.controller.confirmWelcome();
      second.ports.crashAfter = PortOp.markOnboardingDone;
      await second.controller.startFresh();
      expect(
        second.state,
        isA<LaunchFailed>().having(
          (s) => s.step,
          'step',
          InitializationStep.onboarding,
        ),
      );
    },
  );

  test('actions out of turn are ignored', () async {
    final device = FakeDevice();
    final gate = Completer<void>();
    final app = _App(
      FakeInitializationPorts(
        device,
        pauses: {PortOp.openDatabase: gate.future},
      ),
    );
    apps.add(app);
    await app.settled();

    await app.controller.startFresh();
    await app.controller.retry();
    expect(app.state, isA<LaunchWelcome>());

    final running = app.controller.confirmWelcome();
    await app.settled();
    expect(app.state, isA<LaunchInitializing>());
    await app.controller.confirmWelcome();
    await app.controller.startFresh();

    gate.complete();
    await running;
    expect(app.state, isA<LaunchChoice>());
    expect(device.keyWrites, 1);
    expect(device.databaseOpens, 1);
  });

  group('wipeAllData (ADR 0043)', () {
    test('from the tabs, wipes everything and returns to the welcome screen '
        'before creating a key', () async {
      final device = FakeDevice.onboarded()..privateFiles = true;
      final app = start(device);
      expect(await app.settled(), isA<LaunchReady>());
      app.states.clear();

      expect(await app.controller.wipeAllData(), const WipeCompleted());

      expect(app.state, isA<LaunchWelcome>());
      expect(app.states.first, isA<LaunchInitializing>());
      expect(
        (app.states.first as LaunchInitializing).step,
        InitializationStep.wipe,
      );
      expect(device.hasKey || device.hasDatabase, isFalse);
      expect(device.privateFiles || device.wipePending, isFalse);

      await app.controller.confirmWelcome();
      await app.controller.startFresh();
      expect(app.state, isA<LaunchReady>());
      expect(device.keyWrites, 1);
    });

    test('stops the work in flight while the tabs still serve it, and closes '
        'the database only when it has ended', () async {
      final app = start(FakeDevice.onboarded());
      expect(await app.settled(), isA<LaunchReady>());
      final ended = Completer<void>();
      LaunchState? atStop;
      app.work.register(() {
        atStop = app.state;
        return ended.future;
      });
      app.ports.calls.clear();

      final wipe = app.controller.wipeAllData();
      await pumpEventQueue();
      expect(atStop, isA<LaunchReady>());
      expect(app.state, isA<LaunchInitializing>(), reason: 'no tab is left');
      expect(app.ports.calls, [PortOp.isWipePending]);
      expect(app.work.isHeld, isTrue);

      ended.complete();
      expect(await wipe, const WipeCompleted());
      expect(app.work.isHeld, isFalse, reason: 'the wipe is over');
    });

    test('a cancelled wipe lets the features work again', () async {
      final app = start(
        FakeDevice.onboarded(),
        fail: {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
      );
      expect(await app.settled(), isA<LaunchReady>());
      expect(await app.controller.wipeAllData(), isA<WipeCancelled>());
      expect(app.work.isHeld, isFalse);
    });

    for (final (name, stop) in <(String, StopWork)>[
      ('throws', () async => throw StateError('x')),
      ('never returns', () => Completer<void>().future),
    ]) {
      test('a stop that $name does not keep the data: the key and the files '
          'go, and the wipe is finished once the work has ended', () async {
        final device = FakeDevice.onboarded()..privateFiles = true;
        final app = start(
          device,
          workTimeout: const Duration(milliseconds: 20),
        );
        expect(await app.settled(), isA<LaunchReady>());
        final remove = app.work.register(stop);

        expect(
          await app.controller.wipeAllData(),
          const WipeUnfinished(WipeStep.files, WorkStillRunning()),
        );
        expect(device.hasKey || device.hasDatabase, isFalse);
        expect(device.privateFiles, isFalse);
        expect(device.wipePending, isTrue);
        expect(app.state, isA<LaunchFailed>());
        expect(app.work.isHeld, isTrue);

        // It may have written a file meanwhile. Trying again does not help
        // while it goes on.
        device.privateFiles = true;
        await app.controller.retry();
        expect(app.state, isA<LaunchFailed>());
        expect(device.keyWrites, 0);

        device.privateFiles = true;
        remove();
        await app.controller.retry();
        expect(app.state, isA<LaunchWelcome>());
        expect(device.privateFiles || device.wipePending, isFalse);
        expect(app.work.isHeld, isFalse);
      });
    }

    test('work that ends late lets the start finish the wipe, which is then '
        'reported as completed', () async {
      final device = FakeDevice.onboarded()..privateFiles = true;
      final app = start(device);
      expect(await app.settled(), isA<LaunchReady>());
      var asked = 0;
      app.work.register(() async {
        if (asked++ == 0) throw StateError('still writing');
      });

      expect(await app.controller.wipeAllData(), const WipeCompleted());

      expect(asked, 2, reason: 'the wipe, then the start');
      expect(app.state, isA<LaunchWelcome>());
      expect(device.hasKey || device.hasDatabase, isFalse);
      expect(device.privateFiles || device.wipePending, isFalse);
      expect(app.work.isHeld, isFalse);
    });

    test('a file deleted only by the start that follows is a completed wipe, '
        'also when that start then fails', () async {
      final device = FakeDevice.onboarded();
      final app = start(device);
      expect(await app.settled(), isA<LaunchReady>());
      var stops = 0;
      app.work.register(() async {
        if (stops++ == 0) throw StateError('still writing');
        app.ports.crashAfter = PortOp.databaseExists;
      });

      expect(await app.controller.wipeAllData(), const WipeCompleted());
      expect(app.state, isA<LaunchFailed>());
      expect(device.wipePending, isFalse);
    });

    test('a key that cannot be deleted goes back to the tabs with the data '
        'intact', () async {
      final device = FakeDevice.onboarded();
      final app = start(
        device,
        fail: {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
      );
      expect(await app.settled(), isA<LaunchReady>());

      expect(
        await app.controller.wipeAllData(),
        const WipeCancelled(WipeStep.key, KeyStoreUnavailable('locked')),
      );

      expect(app.state, isA<LaunchReady>());
      expect(device.hasKey && device.hasDatabase, isTrue);
      expect(device.wipePending, isFalse);
      expect(device.keyWrites, 0);
    });

    test('a wipe stopped after the key stops at its failure, and a retry '
        'finishes it', () async {
      final device = FakeDevice.onboarded();
      final app = start(
        device,
        fail: {PortOp.deletePrivateFiles: const StorageFailed('busy')},
      );
      expect(await app.settled(), isA<LaunchReady>());

      expect(
        await app.controller.wipeAllData(),
        const WipeUnfinished(WipeStep.files, StorageFailed('busy')),
      );
      expect(
        app.state,
        isA<LaunchFailed>().having(
          (s) => s.step,
          'step',
          InitializationStep.wipe,
        ),
      );
      expect(device.hasKey, isFalse);
      expect(device.wipePending, isTrue);
      expect(device.keyWrites, 0);

      app.ports.failures.clear();
      await app.controller.retry();
      expect(app.state, isA<LaunchWelcome>());
      expect(device.hasDatabase || device.wipePending, isFalse);
    });

    test('is the way out of a database whose key is lost', () async {
      final device = FakeDevice(hasDatabase: true, onboardingDone: true);
      final app = start(device);
      expect(await app.settled(), isA<LaunchFailed>());

      expect(await app.controller.wipeAllData(), const WipeCompleted());

      expect(app.state, isA<LaunchWelcome>());
      expect(device.hasDatabase, isFalse);
    });

    group('the outcome to tell', () {
      WipeOutcome? told(_App app) => app.container.read(lastWipeProvider);

      test('never says that everything was deleted when the file of the '
          'widgets may be left', () async {
        const left = WipeCompleted(left: WidgetRemains.file);
        final atOnce = start(
          FakeDevice.onboarded()..widgetRemains = WidgetRemains.file,
        );
        await atOnce.settled();
        expect(await atOnce.controller.wipeAllData(), left);
        expect(told(atOnce), left);
        expect(
          atOnce.ports.calls,
          isNot(contains(PortOp.oldWidgetRemains)),
          reason: 'what the wipe said is not asked again',
        );
        expect(atOnce.state, isA<LaunchWelcome>());

        final byTheStart = start(
          FakeDevice.onboarded()
            ..wipePending = true
            ..widgetRemains = WidgetRemains.file,
        );
        expect(await byTheStart.settled(), isA<LaunchWelcome>());
        expect(told(byTheStart), left);

        final late = start(
          FakeDevice.onboarded()..widgetRemains = WidgetRemains.file,
        );
        await late.settled();
        var asked = 0;
        late.work.register(() async {
          if (asked++ == 0) throw StateError('still writing');
        });
        expect(await late.controller.wipeAllData(), left);
        expect(told(late), left);
      });

      for (final remains in [WidgetRemains.file, WidgetRemains.drawing]) {
        test('comes again at each start, until the onboarding is done, while '
            'the ${remains.name} of a widget may be left', () async {
          final left = WipeCompleted(left: remains);
          final device = FakeDevice.onboarded()
            ..wipePending = true
            ..widgetRemains = remains;
          // Killed once the wipe is over, before the welcome screen.
          final killed = start(device);
          killed.ports.crashAfter = PortOp.clearWipeMarkers;
          await killed.settled();
          expect(device.wipePending, isFalse);

          for (var i = 0; i < 2; i++) {
            final next = start(device);
            expect(await next.settled(), isA<LaunchWelcome>());
            expect(told(next), left);
          }

          // Killed after Continue, with the choice still to make.
          final chosen = start(device);
          await chosen.settled();
          await chosen.controller.confirmWelcome();
          expect(chosen.state, isA<LaunchChoice>());
          expect(told(chosen), isNull);
          final again = start(device);
          expect(await again.settled(), isA<LaunchWelcome>());
          expect(told(again), left);

          await again.controller.confirmWelcome();
          await again.controller.startFresh();
          final done = start(device);
          expect(await done.settled(), isA<LaunchReady>());
          expect(told(done), isNull);
        });
      }

      test('ends when the file of the widgets is gone', () async {
        final app = start(FakeDevice());
        expect(await app.settled(), isA<LaunchWelcome>());
        expect(told(app), isNull);
      });

      test('is the true one after each kind of wipe', () async {
        for (final (fail, outcome) in [
          (null, isA<WipeCompleted>()),
          (
            {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
            isA<WipeCancelled>(),
          ),
          (
            {PortOp.deletePrivateFiles: const StorageFailed('busy')},
            isA<WipeUnfinished>(),
          ),
        ]) {
          final app = start(FakeDevice.onboarded(), fail: fail);
          expect(await app.settled(), isA<LaunchReady>());
          expect(told(app), isNull);

          expect(await app.controller.wipeAllData(), outcome);
          expect(told(app), outcome);
        }
      });

      test('is over when a new wipe starts', () async {
        final app = start(
          FakeDevice.onboarded(),
          fail: {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
        );
        expect(await app.settled(), isA<LaunchReady>());
        await app.controller.wipeAllData();
        expect(told(app), isA<WipeCancelled>());

        final gate = Completer<void>();
        app.ports.failures.clear();
        app.ports.pauses[PortOp.closeDatabase] = gate.future;
        final second = app.controller.wipeAllData();
        await pumpEventQueue();
        expect(app.state, isA<LaunchInitializing>());
        expect(told(app), isNull);

        gate.complete();
        expect(await second, const WipeCompleted());
      });

      test('becomes completed when a retry finishes the wipe, and is over '
          'once the user goes on', () async {
        final app = start(
          FakeDevice.onboarded(),
          fail: {PortOp.deletePrivateFiles: const StorageFailed('busy')},
        );
        expect(await app.settled(), isA<LaunchReady>());
        await app.controller.wipeAllData();
        expect(told(app), isA<WipeUnfinished>());

        app.ports.failures.clear();
        await app.controller.retry();
        expect(app.state, isA<LaunchWelcome>());
        expect(told(app), const WipeCompleted());

        await app.controller.confirmWelcome();
        expect(told(app), isNull);
      });
    });

    test('does not start when the lost key can be read again, and the journal '
        'opens', () async {
      final device = FakeDevice.onboarded()..hasKey = false;
      final app = start(device);
      expect(await app.settled(), isA<LaunchFailed>());

      device.hasKey = true;
      expect(
        await app.controller.wipeAllData(),
        const WipeNotStarted(JournalLoss.key),
      );

      expect(app.state, isA<LaunchReady>());
      expect(device.hasKey && device.hasDatabase, isTrue);
      expect(device.wipePending, isFalse);
      expect(app.work.isHeld, isFalse);
    });

    test('does not start when the key store no longer answers about a lost '
        'key', () async {
      final device = FakeDevice.onboarded()..hasKey = false;
      final app = start(device);
      expect(await app.settled(), isA<LaunchFailed>());

      const failure = KeyStoreUnavailable('locked');
      app.ports.failures[PortOp.storedKeyState] = failure;
      expect(
        await app.controller.wipeAllData(),
        const WipeNotStarted(JournalLoss.key, failure),
      );

      expect(
        app.state,
        isA<LaunchFailed>()
            .having((s) => s.failure, 'failure', isA<KeyStoreUnavailable>())
            .having((s) => s.wipePending, 'wipePending', isFalse),
      );
      expect(device.hasDatabase, isTrue);
      expect(device.wipePending, isFalse);
    });

    test('from a database that cannot be read, ends on the welcome '
        'screen', () async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final app = start(device);
      expect(
        await app.settled(),
        isA<LaunchFailed>().having(
          (s) => s.failure,
          'failure',
          isA<DatabaseUnreadable>(),
        ),
      );
      expect(device.hasKey && device.hasDatabase, isTrue);
      expect(app.ports.calls, isNot(contains(PortOp.markWipePending)));

      expect(await app.controller.wipeAllData(), const WipeCompleted());

      expect(app.state, isA<LaunchWelcome>());
      expect(device.hasKey || device.hasDatabase, isFalse);
      expect(device.wipePending, isFalse);
    });

    test('does not start when the database can be read after all, and the '
        'journal opens', () async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final app = start(device);
      expect(await app.settled(), isA<LaunchFailed>());

      device.databaseUnreadable = false;
      expect(
        await app.controller.wipeAllData(),
        const WipeNotStarted(JournalLoss.database),
      );

      expect(app.state, isA<LaunchReady>());
      expect(device.hasKey && device.hasDatabase, isTrue);
      expect(device.wipePending, isFalse);
    });

    test('a retry opens a database that can be read again', () async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final app = start(device);
      expect(await app.settled(), isA<LaunchFailed>());

      await app.controller.retry();
      expect(app.state, isA<LaunchFailed>());
      device.databaseUnreadable = false;
      await app.controller.retry();
      expect(app.state, isA<LaunchReady>());
    });

    test('a failed start says whether a wipe was really pending', () async {
      for (final (op, pending) in [
        (PortOp.isWipePending, false),
        (PortOp.deletePrivateFiles, true),
      ]) {
        final app = start(
          FakeDevice.onboarded()..wipePending = pending,
          fail: {op: const StorageFailed('x')},
        );
        expect(
          await app.settled(),
          isA<LaunchFailed>()
              .having((s) => s.step, 'step', InitializationStep.wipe)
              .having((s) => s.wipePending, 'wipePending', pending),
        );
      }
    });

    test('a start finishes a wipe left part way before the welcome '
        'screen', () async {
      final device = FakeDevice(hasDatabase: true, wipePending: true);
      final app = start(device);

      expect(await app.settled(), isA<LaunchWelcome>());
      expect(device.hasDatabase || device.wipePending, isFalse);
      expect(device.keyWrites, 0, reason: 'no key before the welcome screen');
    });

    test('is refused before the launch is ready or failed', () async {
      final app = start(FakeDevice());
      expect(await app.settled(), isA<LaunchWelcome>());

      expect(app.controller.wipeAllData, throwsStateError);
    });

    test('an unexpected error before the marker is a cancellation, with the '
        'data intact', () async {
      final device = FakeDevice.onboarded();
      final app = start(device);
      expect(await app.settled(), isA<LaunchReady>());
      app.ports.crashAfter = PortOp.closeDatabase;

      final outcome = await app.controller.wipeAllData();

      expect(
        outcome,
        const WipeCancelled(WipeStep.closeDatabase, StorageFailed('x')),
      );
      expect(device.hasKey && device.hasDatabase, isTrue);
      expect(device.wipePending, isFalse);
    });

    test('an unexpected error whose result cannot be read, or that left no '
        'key, is never a cancellation', () async {
      final unreadable = start(FakeDevice.onboarded());
      expect(await unreadable.settled(), isA<LaunchReady>());
      unreadable.ports
        ..crashAfter = PortOp.closeDatabase
        ..failures[PortOp.storedKeyState] = const KeyStoreUnavailable('x');
      expect(
        await unreadable.controller.wipeAllData(),
        const WipeUnfinished(WipeStep.closeDatabase, StorageFailed('x')),
      );

      final keyless = start(FakeDevice(hasDatabase: true));
      expect(await keyless.settled(), isA<LaunchFailed>());
      keyless.ports.crashAfter = PortOp.closeDatabase;
      expect(
        await keyless.controller.wipeAllData(),
        const WipeUnfinished(WipeStep.closeDatabase, StorageFailed('x')),
      );
    });

    test('an error of the start that follows keeps the outcome of the '
        'wipe', () async {
      final app = start(FakeDevice.onboarded());
      expect(await app.settled(), isA<LaunchReady>());
      app.ports.crashAfter = PortOp.databaseExists;

      expect(await app.controller.wipeAllData(), const WipeCompleted());
      expect(app.state, isA<LaunchFailed>());
    });

    test('is refused while another action is running, and that action goes '
        'on', () async {
      final device = FakeDevice(hasDatabase: true, onboardingDone: true);
      final app = start(device);
      expect(await app.settled(), isA<LaunchFailed>());
      app.ports.failures[PortOp.databaseExists] = const StorageFailed('busy');
      await app.controller.wipeAllData();
      expect(app.state, isA<LaunchFailed>(), reason: 'it can be retried');
      app.ports.failures.clear();
      final gate = Completer<void>();
      app.ports.pauses[PortOp.isWipePending] = gate.future;

      // The retry is still at its first read, so the state is the old one.
      final retrying = app.controller.retry();
      await app.settled();
      expect(app.state, isA<LaunchFailed>());
      final calls = app.ports.calls.length;
      await expectLater(app.controller.wipeAllData(), throwsStateError);
      expect(app.ports.calls, hasLength(calls), reason: 'nothing was started');

      gate.complete();
      await retrying;
      expect(app.state, isA<LaunchWelcome>());
    });

    test('started twice, runs once', () async {
      final device = FakeDevice.onboarded();
      final app = start(device);
      expect(await app.settled(), isA<LaunchReady>());
      final gate = Completer<void>();
      app.ports.pauses[PortOp.closeDatabase] = gate.future;

      final first = app.controller.wipeAllData();
      await app.settled();
      await expectLater(app.controller.wipeAllData(), throwsStateError);
      gate.complete();

      expect(await first, const WipeCompleted());
      expect(device.keyDeletes, 1);
    });

    test('an unexpected error stops at the wipe step, and a retry runs the '
        'start', () async {
      final device = FakeDevice.onboarded();
      final app = start(device);
      expect(await app.settled(), isA<LaunchReady>());
      app.ports.crashAfter = PortOp.deletePrivateFiles;

      final outcome = await app.controller.wipeAllData();

      expect(outcome, isA<WipeUnfinished>());
      expect(
        app.state,
        isA<LaunchFailed>().having(
          (s) => s.step,
          'step',
          InitializationStep.wipe,
        ),
      );
      app.ports.crashAfter = null;
      await app.controller.retry();
      expect(app.state, isA<LaunchWelcome>());
      expect(device.wipePending, isFalse);
    });
  });
}
