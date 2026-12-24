// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/onboarding/domain/first_launch_initializer.dart';

import '../fake_initialization_ports.dart';

InitializationFailure failureNamed(String kind) => switch (kind) {
  'keyStoreUnavailable' => const KeyStoreUnavailable('injected'),
  'storageFailed' => const StorageFailed('injected'),
  'workStillRunning' => const WorkStillRunning(),
  'widgetFileOutOfReach' => const WidgetFileOutOfReach(),
  _ => throw ArgumentError.value(kind, 'kind'),
};

Map<PortOp, InitializationFailure> failuresOf(Object? json) => {
  for (final MapEntry(:key, :value)
      in ((json as Map<String, Object?>?) ?? {}).entries)
    PortOp.values.byName(key): failureNamed(value! as String),
};

void main() {
  final fixture = jsonDecode(
    File('test/fixtures/onboarding/wipe_cases.json').readAsStringSync(),
  ) as Map<String, Object?>;

  group('reference cases (test/fixtures/onboarding/wipe_cases.json)', () {
    final cases = (fixture['cases']! as List<Object?>)
        .cast<Map<String, Object?>>();

    test('cover every step and every outcome', () {
      final expects = cases.map((c) => c['expect']! as Map<String, Object?>);
      expect(
        {for (final e in expects) e['outcome']},
        {'completed', 'cancelled', 'unfinished', 'notStarted'},
      );
      expect(
        {for (final e in expects) e['step']}..remove(null),
        // The icon never fails a wipe (ADR 0059).
        WipeStep.values.map((s) => s.name).toSet()..remove('icon'),
      );
    });

    for (final c in cases) {
      test(c['name']! as String, () async {
        final given = c['given']! as Map<String, Object?>;
        final want = c['expect']! as Map<String, Object?>;
        final key = given['key']! as String;
        final device =
            FakeDevice(
                hasKey: key != 'absent',
                keyMalformed: key == 'malformed',
                hasDatabase: given['database']! as bool,
                onboardingDone: given['onboardingDone']! as bool,
                onboardingPending: given['onboardingPending'] as bool? ?? false,
                privateFiles: given['privateFiles'] as bool? ?? false,
                databaseUnreadable:
                    given['databaseUnreadable'] as bool? ?? false,
                keyKeptOnDelete: given['keyKeptOnDelete'] as bool? ?? false,
                wipePending: given['wipePending'] as bool? ?? false,
              )
              ..widgetRemains = WidgetRemains.values.byName(
                given['widgetRemains'] as String? ?? 'none',
              )
              ..alternateIcon = given['alternateIcon'] as bool? ?? false;
        final ports = FakeInitializationPorts(
          device,
          failures: failuresOf(c['fail']),
          failuresAfter: failuresOf(c['failAfter']),
        );
        final steps = <String>[];
        final loss = switch (given['loss']) {
          final String name => JournalLoss.values.byName(name),
          _ => null,
        };

        final outcome = await DataWipe(
          ports,
          endWork: () async => given['workEnded'] as bool? ?? true,
        ).wipe(loss: loss, onStep: (s) => steps.add(s.name));

        expect(steps, want['steps']);
        switch (want['outcome']) {
          case 'completed':
            expect(
              outcome,
              WipeCompleted(
                left: WidgetRemains.values.byName(
                  want['left'] as String? ?? 'none',
                ),
                iconNotReset: want['iconNotReset'] as bool? ?? false,
              ),
            );
          case 'notStarted':
            final failure = want['failure'] as String?;
            expect(
              outcome,
              WipeNotStarted(
                loss!,
                failure == null ? null : failureNamed(failure),
              ),
            );
          case 'cancelled':
            expect(
              outcome,
              WipeCancelled(
                WipeStep.values.byName(want['step']! as String),
                failureNamed(want['failure']! as String),
              ),
            );
          case _:
            expect(
              outcome,
              WipeUnfinished(
                WipeStep.values.byName(want['step']! as String),
                failureNamed(want['failure']! as String),
              ),
            );
        }
        expect(device.hasKey, want['key']);
        expect(device.hasDatabase, want['database']);
        expect(device.privateFiles, want['privateFiles']);
        expect(device.alternateIcon, want['alternateIcon'] ?? false);
        expect(device.wipePending, want['wipePending']);
        expect(device.onboardingPending, want['onboardingPending']);
      });
    }
  });

  group('isPendingWipeMarker '
      '(test/fixtures/onboarding/wipe_cases.json, marker)', () {
    final cases = (fixture['marker']! as List<Object?>)
        .cast<Map<String, Object?>>();
    for (final c in cases) {
      test(c['name']! as String, () {
        expect(
          isPendingWipeMarker((c['content']! as String).codeUnits),
          c['pending'],
        );
      });
    }

    test('both contents have one length, so one overwrites the other in '
        'place', () {
      expect(retiredWipeMarker, hasLength(pendingWipeMarker.length));
    });
  });

  group('wipeConfirmationMatches '
      '(test/fixtures/onboarding/wipe_cases.json, confirmation)', () {
    final cases = (fixture['confirmation']! as List<Object?>)
        .cast<Map<String, Object?>>();
    for (final c in cases) {
      test(c['name']! as String, () {
        expect(
          wipeConfirmationMatches(
            c['input']! as String,
            c['expected']! as String,
          ),
          c['matches'],
        );
      });
    }
  });

  group('wipe', () {
    test('deletes the key before any file and removes the markers last, in '
        'one call each', () async {
      final ports = FakeInitializationPorts(
        FakeDevice.onboarded()..privateFiles = true,
      );

      await DataWipe(ports).wipe();

      expect(ports.calls, [
        PortOp.isWipePending,
        PortOp.closeDatabase,
        PortOp.markWipePending,
        PortOp.deleteKey,
        PortOp.storedKeyState,
        PortOp.deletePrivateFiles,
        PortOp.resetAppIcon,
        PortOp.clearWipeMarkers,
      ]);
    });

    test('waits for the work in flight before it closes the '
        'database', () async {
      final ports = FakeInitializationPorts(FakeDevice.onboarded());
      final ended = Completer<bool>();
      final wipe = DataWipe(ports, endWork: () => ended.future).wipe();
      await pumpEventQueue();
      expect(ports.calls, [PortOp.isWipePending]);

      ended.complete(true);
      expect(await wipe, const WipeCompleted());
    });

    test('a lost key that comes back while the database closes is seen, and '
        'the journal is kept', () async {
      final device = FakeDevice.onboarded()..hasKey = false;
      final closed = Completer<void>();
      final ports = FakeInitializationPorts(
        device,
        pauses: {PortOp.closeDatabase: closed.future},
      );

      final wipe = DataWipe(ports).wipe(loss: JournalLoss.key);
      await pumpEventQueue();
      expect(ports.calls.last, PortOp.closeDatabase);
      device.hasKey = true;
      closed.complete();

      expect(await wipe, const WipeNotStarted(JournalLoss.key));
      expect(device.hasKey && device.hasDatabase, isTrue);
      expect(device.wipePending, isFalse);
      expect(ports.calls.last, PortOp.storedKeyState);
    });

    test('an unreadable database is checked once, after it closed and right '
        'before the marker', () async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final ports = FakeInitializationPorts(device);

      expect(
        await DataWipe(ports).wipe(loss: JournalLoss.database),
        const WipeCompleted(),
      );
      expect(ports.calls.take(5), [
        PortOp.isWipePending,
        PortOp.closeDatabase,
        PortOp.storedKeyState,
        PortOp.isDatabaseUnreadable,
        PortOp.markWipePending,
      ]);
    });

    test('a cancelled wipe can be run again, and then completes', () async {
      final device = FakeDevice.onboarded();
      final ports = FakeInitializationPorts(
        device,
        failures: {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
      );
      final wipe = DataWipe(ports);

      expect(await wipe.wipe(), isA<WipeCancelled>());
      ports.failures.clear();
      expect(await wipe.wipe(), const WipeCompleted());
      expect(device.hasKey || device.hasDatabase || device.wipePending, false);
    });
  });

  group('finishPending', () {
    test('does nothing without the marker', () async {
      final device = FakeDevice.onboarded();
      final ports = FakeInitializationPorts(device);
      var started = false;

      expect(
        await DataWipe(ports).finishPending(onStart: () => started = true),
        isNull,
      );

      expect(started, isFalse);
      expect(ports.calls, [PortOp.isWipePending, PortOp.discardRetiredMarker]);
      expect(device.hasKey && device.hasDatabase, isTrue);
    });

    test('finishes a wipe left part way, the key first', () async {
      final device = FakeDevice.onboarded()
        ..wipePending = true
        ..privateFiles = true;
      final ports = FakeInitializationPorts(device);
      var started = false;

      expect(
        await DataWipe(ports).finishPending(onStart: () => started = true),
        const WipeCompleted(),
      );

      expect(started, isTrue);
      expect(ports.calls, [
        PortOp.isWipePending,
        PortOp.closeDatabase,
        PortOp.deleteKey,
        PortOp.storedKeyState,
        PortOp.deletePrivateFiles,
        PortOp.resetAppIcon,
        PortOp.clearWipeMarkers,
      ]);
      expect(device.hasKey || device.hasDatabase, isFalse);
      expect(device.privateFiles || device.wipePending, isFalse);
    });

    test('says when the file of the widgets may be left', () async {
      final device = FakeDevice.onboarded()
        ..wipePending = true
        ..widgetRemains = WidgetRemains.file;

      expect(
        await DataWipe(FakeInitializationPorts(device)).finishPending(),
        const WipeCompleted(left: WidgetRemains.file),
      );
      expect(device.wipePending, isFalse);
    });

    test('changes the icon back, and says when it could not', () async {
      final device = FakeDevice.onboarded()
        ..wipePending = true
        ..alternateIcon = true;

      expect(
        await DataWipe(
          FakeInitializationPorts(
            device,
            failures: {PortOp.resetAppIcon: const StorageFailed('refused')},
          ),
        ).finishPending(),
        const WipeCompleted(iconNotReset: true),
      );
      expect(device.wipePending, isFalse);

      device.wipePending = true;
      expect(
        await DataWipe(FakeInitializationPorts(device)).finishPending(),
        const WipeCompleted(),
      );
      expect(device.alternateIcon, isFalse);
    });

    test('work that may go on keeps the marker, after the key and the files '
        'are deleted; once it has ended the wipe finishes', () async {
      final device = FakeDevice.onboarded()
        ..wipePending = true
        ..privateFiles = true;
      final ports = FakeInitializationPorts(device);
      var ended = false;
      final wipe = DataWipe(
        ports,
        endWork: () async {
          expect(ports.calls.last, PortOp.isWipePending);
          return ended;
        },
      );

      await expectLater(wipe.finishPending(), throwsA(isA<WorkStillRunning>()));
      expect(device.hasKey || device.hasDatabase, isFalse);
      expect(device.privateFiles, isFalse);
      expect(device.wipePending, isTrue);

      ended = true;
      await wipe.finishPending();
      expect(device.wipePending, isFalse);
    });

    test('throws when the key is still stored, and keeps the marker and '
        'every file', () async {
      final device = FakeDevice.onboarded()
        ..wipePending = true
        ..keyKeptOnDelete = true;

      await expectLater(
        DataWipe(FakeInitializationPorts(device)).finishPending(),
        throwsA(isA<KeyStoreUnavailable>()),
      );
      expect(device.hasKey && device.hasDatabase && device.wipePending, isTrue);
    });

    test(
      'throws the failure of a file deletion, and keeps the marker',
      () async {
        final device = FakeDevice.onboarded()..wipePending = true;
        final ports = FakeInitializationPorts(
          device,
          failures: {PortOp.deletePrivateFiles: const StorageFailed('busy')},
        );

        await expectLater(
          DataWipe(ports).finishPending(),
          throwsA(isA<StorageFailed>()),
        );
        expect(device.hasKey, isFalse);
        expect(device.hasDatabase && device.wipePending, isTrue);
      },
    );
  });

  for (final (why, loss) in [
    ('', null),
    (' of an unreadable database', JournalLoss.database),
  ]) {
    group('a wipe$why killed after any operation is finished by the next '
        'start', () {
      for (final crash in PortOp.values) {
        test('killed after ${crash.name}', () async {
          final device = FakeDevice.onboarded()
            ..privateFiles = true
            ..alternateIcon = true
            ..databaseUnreadable = loss == JournalLoss.database;
          final killed = FakeInitializationPorts(device, crashAfter: crash);
          try {
            await DataWipe(killed).wipe(loss: loss);
          }
          // The simulated crash is an Error on purpose; only the test catches
          // it, as the process death it stands for.
          // ignore: avoid_catching_errors
          on SimulatedCrash catch (crashed) {
            expect(crashed.op, crash);
          }

          // The key goes first: once a file is gone, so is the key.
          if (!device.hasDatabase || !device.privateFiles) {
            expect(device.hasKey, isFalse);
          }
          await DataWipe(FakeInitializationPorts(device)).finishPending();

          final wiped = !device.hasKey && !device.hasDatabase;
          // From the marker on, the wipe is never forgotten.
          expect(wiped, killed.calls.contains(PortOp.markWipePending));
          if (wiped) {
            expect(device.privateFiles || device.onboardingPending, isFalse);
          } else {
            // Killed before the marker: nothing happened.
            expect(device.hasKey && device.hasDatabase, isTrue);
            expect(device.privateFiles, isTrue);
          }
          expect(device.wipePending, isFalse);
          // The next start changes the icon back too, never without a wipe.
          expect(device.alternateIcon, !wiped);
        });
      }
    });
  }

  group('outcomes', () {
    test('compare by step and failure kind, and print them', () {
      const cancelled = WipeCancelled(WipeStep.key, StorageFailed('a'));
      const unfinished = WipeUnfinished(WipeStep.files, StorageFailed('a'));

      expect(cancelled, const WipeCancelled(WipeStep.key, StorageFailed('b')));
      expect(
        cancelled.hashCode,
        const WipeCancelled(WipeStep.key, StorageFailed('b')).hashCode,
      );
      expect(
        unfinished.hashCode,
        const WipeUnfinished(WipeStep.files, StorageFailed('b')).hashCode,
      );
      expect(const WipeCompleted().hashCode, const WipeCompleted().hashCode);
      expect(cancelled == unfinished, isFalse);
      const notStarted = WipeNotStarted(
        JournalLoss.key,
        KeyStoreUnavailable('a'),
      );
      expect(
        notStarted.hashCode,
        const WipeNotStarted(
          JournalLoss.key,
          KeyStoreUnavailable('b'),
        ).hashCode,
      );
      expect(notStarted == const WipeNotStarted(JournalLoss.key), isFalse);
      expect(
        const WipeNotStarted(JournalLoss.key) ==
            const WipeNotStarted(JournalLoss.database),
        isFalse,
      );
      expect('$notStarted', startsWith('WipeNotStarted('));
      expect('$cancelled', startsWith('WipeCancelled(key, '));
      expect('$unfinished', startsWith('WipeUnfinished(files, '));
      const left = WipeCompleted(left: WidgetRemains.file);
      expect(left, isNot(const WipeCompleted()));
      expect(left, isNot(const WipeCompleted(left: WidgetRemains.drawing)));
      expect(
        const WipeCompleted(iconNotReset: true),
        isNot(const WipeCompleted()),
      );
      expect('$left', 'WipeCompleted(left: file, iconNotReset: false)');
    });
  });
}
