// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';

import '../fake_initialization_ports.dart';

InitializationFailure failureNamed(String kind) => switch (kind) {
  'keyStoreUnavailable' => const KeyStoreUnavailable('injected'),
  'keyMissingForExistingDatabase' => const KeyMissingForExistingDatabase(),
  'backupExclusionFailed' => const BackupExclusionFailed('injected'),
  'databaseUnreadable' => const DatabaseUnreadable('injected'),
  'databaseFromNewerApp' => const DatabaseFromNewerApp('injected'),
  'bundledDatasetInvalid' => const BundledDatasetInvalid('injected'),
  'storageFailed' => const StorageFailed('injected'),
  'storedKeyMalformed' => const StoredKeyMalformed(),
  _ => throw ArgumentError.value(kind, 'kind'),
};

/// One launch of the app on [device]: initialize, then complete the
/// onboarding as "Start fresh" does when it is not done yet, or with an import
/// when [importing] (ADR 0051).
Future<InitializationResult> launch(
  FakeDevice device, {
  PortOp? crashAfter,
  bool importing = false,
}) async {
  final ports = FakeInitializationPorts(device, crashAfter: crashAfter);
  final machine = FirstLaunchInitializer(ports);
  var result = await machine.initialize();
  if (result case InitializationReady(onboardingDone: false)) {
    result = importing
        ? (await machine.completeOnboardingWith(ports.importJournal))!
        : await machine.completeOnboarding();
  }
  if (result case InitializationReady(onboardingDone: true)) {
    // The tabs open: from now on the database may hold journal data, so it
    // must never be deleted, and the marker must already be gone.
    expect(device.onboardingPending, isFalse);
    device.tabsOpened = true;
  }
  return result;
}

/// Launches the app on [device] once per entry of [crashes], each launch
/// killed after that operation, then once more without a crash.
///
/// With [loseUnflushedKey], a key created by a launch that is killed is lost
/// with it, as an Android `apply()` that had not reached disk yet (ADR 0009);
/// [lostAfter] receives the operations after which that happened.
Future<InitializationResult> launchUntilDone(
  FakeDevice device,
  List<PortOp> crashes, {
  bool loseUnflushedKey = false,
  List<PortOp>? lostAfter,
  bool importing = false,
}) async {
  for (final crash in crashes) {
    final hadKey = device.hasKey && !device.keyMalformed;
    try {
      await launch(device, crashAfter: crash, importing: importing);
      // A crash after an operation the run does not call never fires.
    }
    // The simulated crash is an Error on purpose (the machine must not catch
    // it); only the test harness does.
    // ignore: avoid_catching_errors
    on SimulatedCrash catch (crashed) {
      expect(crashed.op, crash);
      final wroteKey = !hadKey && device.hasKey && !device.keyMalformed;
      if (loseUnflushedKey && wroteKey) {
        device.hasKey = false;
        lostAfter?.add(crash);
      }
    }
    if (importing) {
      // All of it or nothing, whatever the crash (ADR 0051).
      expect(device.imported, device.onboardingDone, reason: '$crash');
    }
  }
  return await launch(device, importing: importing);
}

void main() {
  group('reference cases (test/fixtures/onboarding)', () {
    final fixture = jsonDecode(
      File('test/fixtures/onboarding/initialization_cases.json')
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final cases = (fixture['cases']! as List<Object?>)
        .cast<Map<String, Object?>>();

    test('cover every step and every failure kind', () {
      final expects = cases.map((c) => c['expect']! as Map<String, Object?>);
      expect({for (final e in expects) e['failure']}..remove(null), {
        'keyStoreUnavailable',
        'keyMissingForExistingDatabase',
        'storedKeyMalformed',
        'backupExclusionFailed',
        'databaseUnreadable',
        'databaseFromNewerApp',
        'bundledDatasetInvalid',
        'storageFailed',
      });
      expect(
        {for (final e in expects) e['step']}..remove(null),
        InitializationStep.values.map((s) => s.name).toSet(),
      );
    });

    for (final c in cases) {
      test(c['name']! as String, () async {
        final given = c['given']! as Map<String, Object?>;
        final want = c['expect']! as Map<String, Object?>;
        final malformed = given['keyMalformed'] as bool? ?? false;
        final device = FakeDevice(
          hasKey: given['key']! as bool || malformed,
          keyMalformed: malformed,
          hasDatabase: given['database']! as bool,
          onboardingDone: given['onboardingDone']! as bool,
          onboardingPending: given['onboardingPending'] as bool? ?? false,
          wipePending: given['wipePending'] as bool? ?? false,
          wipeRetired: given['wipeRetired'] as bool? ?? false,
        );
        final fail = (given['fail'] as Map<String, Object?>?) ?? {};
        final ports = FakeInitializationPorts(
          device,
          failures: {
            for (final MapEntry(:key, :value) in fail.entries)
              PortOp.values.byName(key): failureNamed(value! as String),
          },
        );
        final steps = <String>[];

        final result = await FirstLaunchInitializer(ports)
            .initialize(onStep: (s) => steps.add(s.name));

        expect(steps, want['steps']);
        expect(device.keyWrites, want['keyWritten']! as bool ? 1 : 0);
        expect(device.databaseOpens, want['databaseOpened']! as bool ? 1 : 0);
        expect(
          device.keyDiscards,
          want['keyDiscarded'] as bool? ?? false ? 1 : 0,
        );
        expect(
          device.databaseDiscards,
          want['databaseDiscarded'] as bool? ?? false ? 1 : 0,
        );
        if (want['onboardingPending'] case final bool pending) {
          expect(device.onboardingPending, pending);
        }
        if (want['wipePending'] case final bool pending) {
          expect(device.wipePending, pending);
        }
        if (want['wipeRetired'] case final bool retired) {
          expect(device.wipeRetired, retired);
        }
        if (want['oldWidgetFileSought'] case final bool sought) {
          expect(ports.calls.last == PortOp.mayWidgetFileBeLeft, sought);
        }
        if (want['result'] == 'ready') {
          expect(
            result,
            InitializationReady(
              keyOrigin: KeyOrigin.values.byName(want['keyOrigin']! as String),
              onboardingDone: want['onboardingDone']! as bool,
            ),
          );
        } else {
          expect(
            result,
            InitializationFailed(
              InitializationStep.values.byName(want['step']! as String),
              failureNamed(want['failure']! as String),
            ),
          );
        }
      });
    }
  });

  test('the file of the widgets of an earlier journal is looked for once the '
      'database is written, and only while the onboarding is not '
      'done', () async {
    for (final left in [false, true]) {
      final device = FakeDevice()..widgetFileOutOfReach = left;
      final ports = FakeInitializationPorts(device);
      final machine = FirstLaunchInitializer(ports);
      expect(await machine.initialize(), isA<InitializationReady>());
      expect(ports.calls.last, PortOp.mayWidgetFileBeLeft);
      expect(
        await machine.completeOnboarding(),
        isA<InitializationReady>(),
        reason: 'a file out of reach locks nobody out',
      );

      final later = FakeInitializationPorts(device);
      await FirstLaunchInitializer(later).initialize();
      expect(later.calls, isNot(contains(PortOp.mayWidgetFileBeLeft)));
    }
  });

  group('an import that ends the onboarding (ADR 0051)', () {
    final fixture = jsonDecode(
      File('test/fixtures/onboarding/initialization_cases.json')
          .readAsStringSync(),
    ) as Map<String, Object?>;

    for (final c
        in (fixture['imports']! as List<Object?>)
            .cast<Map<String, Object?>>()) {
      test(c['name']! as String, () async {
        final given = c['given']! as Map<String, Object?>;
        final want = c['expect']! as Map<String, Object?>;
        final device = FakeDevice();
        final ports = FakeInitializationPorts(device);
        final machine = FirstLaunchInitializer(ports);
        await machine.initialize();
        final fail = (given['fail'] as Map<String, Object?>?) ?? {};
        ports.failures.addAll({
          for (final MapEntry(:key, :value) in fail.entries)
            PortOp.values.byName(key): failureNamed(value! as String),
        });
        Future<InitializationResult?> complete() =>
            machine.completeOnboardingWith(
              (markDone) => ports.importJournal(
                markDone,
                journalChanged: given['journalChanged'] as bool? ?? false,
              ),
            );

        switch (want['result']) {
          case 'thrown':
            await expectLater(complete, throwsA(isA<StorageFailed>()));
          case 'notDone':
            expect(await complete(), isNull);
          case 'failed':
            expect(
              await complete(),
              InitializationFailed(
                InitializationStep.values.byName(want['step']! as String),
                failureNamed(want['failure']! as String),
              ),
            );
          case 'ready':
            expect(
              await complete(),
              const InitializationReady(
                keyOrigin: KeyOrigin.created,
                onboardingDone: true,
              ),
            );
          case final other:
            throw ArgumentError.value(other, 'result');
        }

        expect(device.imported, want['imported']);
        expect(device.onboardingDone, want['onboardingDone']);
        expect(device.onboardingPending, want['onboardingPending']);
        final next = await FirstLaunchInitializer(
          FakeInitializationPorts(device),
        ).initialize();
        expect(
          next,
          InitializationReady(
            keyOrigin: KeyOrigin.existing,
            onboardingDone: want['nextStart'] == 'tabs',
          ),
        );
        expect(device.onboardingPending, want['nextStart'] != 'tabs');
        expect(device.imported, want['imported']);
      });
    }

    test('needs a successful initialize first', () {
      final ports = FakeInitializationPorts(FakeDevice());
      expect(
        () =>
            FirstLaunchInitializer(ports)
                .completeOnboardingWith(ports.importJournal),
        throwsStateError,
      );
    });

    for (final loseKey in [false, true]) {
      for (final first in PortOp.values) {
        test('killed after ${first.name}${loseKey ? ', losing its key' : ''}, '
            'then after each operation of the next launch', () async {
          for (final second in [null, ...PortOp.values]) {
            final device = FakeDevice();
            final lost = <PortOp>[];

            final result = await launchUntilDone(
              device,
              [first, ?second],
              loseUnflushedKey: loseKey,
              lostAfter: lost,
              importing: true,
            );

            final reason = 'second crash: $second, keys lost after $lost';
            expect(
              device.imported && device.onboardingDone,
              isTrue,
              reason: reason,
            );
            expect(device.onboardingPending, isFalse, reason: reason);
            if (lost.contains(PortOp.clearOnboardingPending)) {
              // The one window left (ADR 0015): the database is kept.
              expect(result, isA<InitializationFailed>(), reason: reason);
              continue;
            }
            expect(result, isA<InitializationReady>(), reason: reason);
            expect(device.tabsOpened, isTrue, reason: reason);
          }
        });
      }
    }
  });

  group('a launch killed after any operation resumes correctly', () {
    final starts = {
      'a fresh install': FakeDevice.new,
      'an iOS reinstall': () => FakeDevice(hasKey: true),
      'an onboarding left halfway': () =>
          FakeDevice(hasKey: true, hasDatabase: true, onboardingPending: true),
      'an onboarding left halfway before the marker existed': () =>
          FakeDevice(hasKey: true, hasDatabase: true),
      'a malformed key and no database': () =>
          FakeDevice(hasKey: true, keyMalformed: true),
      'an unfinished database whose key was lost': () =>
          FakeDevice(hasDatabase: true, onboardingPending: true),
      'a wipe left before its key was deleted': () => FakeDevice.onboarded()
        ..wipePending = true
        ..privateFiles = true,
      'a wipe left after its key was deleted': () => FakeDevice(
        hasDatabase: true,
        onboardingDone: true,
        wipePending: true,
        privateFiles: true,
      ),
    };

    for (final MapEntry(key: name, value: start) in starts.entries) {
      for (final first in PortOp.values) {
        test('$name, killed after ${first.name}, then after each '
            'operation of the next launch', () async {
          for (final second in [null, ...PortOp.values]) {
            final device = start();
            // A pending wipe deletes the key it finds.
            final keyed =
                device.hasKey && !device.keyMalformed && !device.wipePending;

            final result = await launchUntilDone(device, [first, ?second]);

            // The key is created by whichever launch first gets that far.
            expect(
              result,
              isA<InitializationReady>().having(
                (r) => r.onboardingDone,
                'onboardingDone',
                isTrue,
              ),
              reason: 'second crash: $second',
            );
            expect(device.hasKey && device.hasDatabase, isTrue);
            expect(device.keyMalformed || device.onboardingPending, isFalse);
            expect(device.wipePending || device.privateFiles, isFalse);
            expect(device.excluded && device.datasetRecorded, isTrue);
            // One key for the whole life of the database, never a second.
            expect(device.keyWrites, keyed ? 0 : 1);
          }
        });
      }
    }

    for (final MapEntry(key: name, value: start) in {
      'a fresh install': FakeDevice.new,
      'a malformed key and no database': () =>
          FakeDevice(hasKey: true, keyMalformed: true),
    }.entries) {
      for (final first in PortOp.values) {
        test('$name, killed after ${first.name} losing the key it wrote, '
            'then after each operation of the next launch', () async {
          for (final second in [null, ...PortOp.values]) {
            final device = start();
            final lost = <PortOp>[];

            final result = await launchUntilDone(
              device,
              [first, ?second],
              loseUnflushedKey: true,
              lostAfter: lost,
            );

            final reason = 'second crash: $second, keys lost after $lost';
            if (lost.contains(PortOp.clearOnboardingPending)) {
              // The one window left (ADR 0015): the marker is gone, so the
              // database is kept, and the key is missing.
              expect(
                result,
                const InitializationFailed(
                  InitializationStep.key,
                  KeyMissingForExistingDatabase(),
                ),
                reason: reason,
              );
              // Kept: the fake fails the test if it was deleted after the
              // tabs opened.
              expect(
                device.hasDatabase && device.onboardingDone,
                isTrue,
                reason: reason,
              );
            } else {
              expect(
                result,
                isA<InitializationReady>().having(
                  (r) => r.onboardingDone,
                  'onboardingDone',
                  isTrue,
                ),
                reason: reason,
              );
              expect(device.hasKey && device.hasDatabase, isTrue);
              expect(device.onboardingPending, isFalse);
            }
          }
        });
      }
    }

    test('without a crash, a fresh install creates the key once', () async {
      final device = FakeDevice();

      expect(
        await launch(device),
        const InitializationReady(
          keyOrigin: KeyOrigin.created,
          onboardingDone: true,
        ),
      );
      expect(device.keyWrites, 1);
      expect(await launch(device), isA<InitializationReady>());
      expect(device.keyWrites, 1);
    });
  });

  group('a wipe whose key delete was lost with the process (ADR 0043)', () {
    for (final crash in PortOp.values) {
      for (final second in [null, ...PortOp.values]) {
        test(
          'killed after ${crash.name}, then after ${second?.name}',
          () async {
            final device = FakeDevice.onboarded()..privateFiles = true;
            try {
              await DataWipe(FakeInitializationPorts(device, crashAfter: crash))
                  .wipe();
            }
            // The simulated crash is an Error on purpose; only the test
            // catches it, as the process death it stands for.
            // ignore: avoid_catching_errors
            on SimulatedCrash catch (crashed) {
              expect(crashed.op, crash);
            }
            final lost = device.loseKeyDelete();
            final pending = device.wipePending;

            final result = await launchUntilDone(device, [?second]);

            expect(result, isA<InitializationReady>());
            expect(device.wipePending, isFalse);
            if (!lost) return;
            expect(device.privateFiles, isFalse);
            if (pending) {
              // The marker outlives the lost delete: the key is deleted again
              // and a new one is created.
              expect(device.keyDeletes, greaterThanOrEqualTo(2));
              expect(device.keyWrites, 1);
            } else {
              // The window left: everything else is gone, so the old key is
              // reused for the new database.
              expect(device.keyDeletes, 1);
              expect(device.keyWrites, 0);
            }
          },
        );
      }
    }
  });

  group('a wipe killed after any operation, then a start killed after any '
      'operation, ends in a clean first launch (ADR 0043)', () {
    for (final first in PortOp.values) {
      test('wipe killed after ${first.name}', () async {
        for (final second in [null, ...PortOp.values]) {
          final device = FakeDevice.onboarded()
            ..privateFiles = true
            ..tabsOpened = true;
          try {
            await DataWipe(FakeInitializationPorts(device, crashAfter: first))
                .wipe();
          }
          // The simulated crash is an Error on purpose; only the test
          // catches it, as the process death it stands for.
          // ignore: avoid_catching_errors
          on SimulatedCrash catch (crashed) {
            expect(crashed.op, first);
          }
          final started = device.wipePending || !device.hasKey;

          final result = await launchUntilDone(device, [?second]);

          final reason = 'second crash: $second';
          expect(
            result,
            isA<InitializationReady>().having(
              (r) => r.onboardingDone,
              'onboardingDone',
              isTrue,
            ),
            reason: reason,
          );
          expect(device.hasKey && device.hasDatabase, isTrue, reason: reason);
          expect(
            device.wipePending || device.onboardingPending,
            isFalse,
            reason: reason,
          );
          if (started) {
            // The old key was deleted before any file, and the one new key
            // was created only once the old database was gone (the fake
            // refuses a key over a database or while the marker exists).
            expect(device.keyDeletes, greaterThanOrEqualTo(1), reason: reason);
            expect(device.keyWrites, 1, reason: reason);
            expect(device.privateFiles, isFalse, reason: reason);
          } else {
            expect(device.keyWrites, 0, reason: reason);
            expect(device.privateFiles, isTrue, reason: reason);
          }
        }
      });
    }
  });

  group('a wipe marker whose removal a power loss undid (ADR 0043)', () {
    test('after a completed wipe and a new onboarding, deletes nothing of '
        'the new journal', () async {
      final device = FakeDevice.onboarded();
      expect(
        await DataWipe(FakeInitializationPorts(device)).wipe(),
        const WipeCompleted(),
      );
      await launch(device);
      device.losePower();
      expect(device.wipeRetired, isTrue, reason: 'the marker is back');

      expect(
        await launch(device),
        const InitializationReady(
          keyOrigin: KeyOrigin.existing,
          onboardingDone: true,
        ),
      );
      expect(device.keyWrites, 1, reason: 'the new key, kept');
      expect(device.wipeMarker, FakeWipeMarker.absent);
    });

    test('after a cancelled wipe, deletes nothing of the journal', () async {
      final device = FakeDevice.onboarded();
      final ports = FakeInitializationPorts(
        device,
        failures: {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
      );
      expect(await DataWipe(ports).wipe(), isA<WipeCancelled>());
      device.losePower();
      expect(device.wipeRetired, isTrue, reason: 'the marker is back');

      expect(
        await launch(device),
        const InitializationReady(
          keyOrigin: KeyOrigin.existing,
          onboardingDone: true,
        ),
      );
      expect(device.keyWrites, 0);
      expect(device.wipeMarker, FakeWipeMarker.absent);
    });
  });

  group('initialize', () {
    test('a failed step can be retried on the same machine', () async {
      final device = FakeDevice();
      final ports = FakeInitializationPorts(
        device,
        failures: {PortOp.createKey: const KeyStoreUnavailable('locked')},
      );
      final machine = FirstLaunchInitializer(ports);

      final failed = await machine.initialize();
      expect(failed, isA<InitializationFailed>());
      expect(
        machine.completeOnboarding,
        throwsStateError,
        reason: 'a failed initialize does not allow completing',
      );

      ports.failures.clear();
      expect(
        await machine.initialize(),
        const InitializationReady(
          keyOrigin: KeyOrigin.created,
          onboardingDone: false,
        ),
      );
      expect(device.keyWrites, 1);
    });

    test('a missing key with a database and no marker is reported at every '
        'retry, and never creates a key or deletes anything', () async {
      final device = FakeDevice(hasDatabase: true);
      final machine = FirstLaunchInitializer(FakeInitializationPorts(device));

      for (var i = 0; i < 3; i++) {
        final result = await machine.initialize();
        expect(
          result,
          const InitializationFailed(
            InitializationStep.key,
            KeyMissingForExistingDatabase(),
          ),
        );
      }
      expect(device.keyWrites, 0);
      expect(device.databaseDiscards, 0);
      expect(device.hasDatabase, isTrue);
    });

    test('a malformed key with a database is reported at every retry, and '
        'is never deleted or replaced', () async {
      final device = FakeDevice(
        hasKey: true,
        keyMalformed: true,
        hasDatabase: true,
        onboardingDone: true,
      );
      final machine = FirstLaunchInitializer(FakeInitializationPorts(device));

      for (var i = 0; i < 3; i++) {
        expect(
          await machine.initialize(),
          const InitializationFailed(
            InitializationStep.key,
            StoredKeyMalformed(),
          ),
        );
      }
      expect(device.keyDiscards, 0);
      expect(device.keyWrites, 0);
      expect(device.keyMalformed && device.hasDatabase, isTrue);
    });

    test('a failure after the key keeps it for the retry', () async {
      final device = FakeDevice();
      final ports = FakeInitializationPorts(
        device,
        failures: {
          PortOp.excludeFromBackup: const BackupExclusionFailed('no space'),
        },
      );
      final machine = FirstLaunchInitializer(ports);

      expect(
        await machine.initialize(),
        const InitializationFailed(
          InitializationStep.backupExclusion,
          BackupExclusionFailed('no space'),
        ),
      );
      expect(device.hasDatabase, isFalse);

      ports.failures.clear();
      expect(
        await machine.initialize(),
        const InitializationReady(
          keyOrigin: KeyOrigin.existing,
          onboardingDone: false,
        ),
      );
      expect(device.keyWrites, 1);
    });
  });

  group('completeOnboarding', () {
    test('needs a successful initialize first', () {
      final machine = FirstLaunchInitializer(
        FakeInitializationPorts(FakeDevice()),
      );

      expect(machine.completeOnboarding, throwsStateError);
    });

    test('records the onboarding and is idempotent', () async {
      final device = FakeDevice();
      final machine = FirstLaunchInitializer(FakeInitializationPorts(device));
      await machine.initialize();

      const done = InitializationReady(
        keyOrigin: KeyOrigin.created,
        onboardingDone: true,
      );
      expect(await machine.completeOnboarding(), done);
      expect(await machine.completeOnboarding(), done);
      expect(device.onboardingDone, isTrue);
    });

    test('removes the marker only after recording the onboarding, and a '
        'failed removal is reported and retried', () async {
      final device = FakeDevice();
      final ports = FakeInitializationPorts(
        device,
        failures: {
          PortOp.clearOnboardingPending: const StorageFailed('read-only'),
        },
      );
      final machine = FirstLaunchInitializer(ports);
      await machine.initialize();
      expect(device.onboardingPending, isTrue);

      expect(
        await machine.completeOnboarding(),
        const InitializationFailed(
          InitializationStep.onboarding,
          StorageFailed('read-only'),
        ),
      );
      expect(device.onboardingDone && device.onboardingPending, isTrue);

      ports.failures.clear();
      expect(await machine.completeOnboarding(), isA<InitializationReady>());
      expect(device.onboardingPending, isFalse);
      expect(ports.calls.skipWhile((op) => op != PortOp.markOnboardingDone), [
        PortOp.markOnboardingDone,
        PortOp.clearOnboardingPending,
        PortOp.markOnboardingDone,
        PortOp.clearOnboardingPending,
      ]);
    });

    test('reports a failed write at the onboarding step', () async {
      final ports = FakeInitializationPorts(
        FakeDevice(),
        failures: {PortOp.markOnboardingDone: const StorageFailed('disk full')},
      );
      final machine = FirstLaunchInitializer(ports);
      await machine.initialize();

      expect(
        await machine.completeOnboarding(),
        const InitializationFailed(
          InitializationStep.onboarding,
          StorageFailed('disk full'),
        ),
      );
      expect(ports.device.onboardingDone, isFalse);
    });
  });

  group('failures', () {
    test('say whether a retry can help, and name their kind', () {
      final retryable = {
        const KeyStoreUnavailable('x'): true,
        const KeyMissingForExistingDatabase(): true,
        const StoredKeyMalformed(): true,
        const BackupExclusionFailed('x'): true,
        const StorageFailed('x'): true,
        const WorkStillRunning(): true,
        const DatabaseUnreadable('x'): true,
        const DatabaseFromNewerApp('x'): false,
        const BundledDatasetInvalid('x'): false,
      };
      for (final MapEntry(key: failure, value: canRetry) in retryable.entries) {
        expect(failure.canRetry, canRetry, reason: failure.kind);
        // Only what is certain (ADR 0061): every other failure is null.
        final loss = switch (failure) {
          KeyMissingForExistingDatabase() ||
          StoredKeyMalformed() => JournalLoss.key,
          DatabaseUnreadable() => JournalLoss.database,
          _ => null,
        };
        expect(failure.journalLoss, loss, reason: failure.kind);
        expect(failure.offersWipe, loss != null, reason: failure.kind);
        expect('$failure', startsWith('InitializationFailure.${failure.kind}'));
      }
    });

    test('results compare by value and print their state', () {
      const ready = InitializationReady(
        keyOrigin: KeyOrigin.created,
        onboardingDone: false,
      );
      const failed = InitializationFailed(
        InitializationStep.database,
        DatabaseUnreadable('a'),
      );

      expect(
        ready.hashCode,
        const InitializationReady(
          keyOrigin: KeyOrigin.created,
          onboardingDone: false,
        ).hashCode,
      );
      expect(
        failed.hashCode,
        const InitializationFailed(
          InitializationStep.database,
          DatabaseUnreadable('b'),
        ).hashCode,
      );
      expect('$ready', 'InitializationReady(created, onboardingDone: false)');
      expect('$failed', contains('database'));
      expect(ready == failed, isFalse);
    });
  });
}
