// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/name_visibility_provider.dart';
import 'package:zadrya/features/surfaces/application/surface_content_provider.dart';
import 'package:zadrya/features/surfaces/application/surface_writer.dart';
import 'package:zadrya/features/surfaces/data/surface_record.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

import '../../journal/data/journal_test_support.dart';
import '../../journal/domain/fixture_ingestions.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../data/fake_surface_store.dart';
import 'provider_updates.dart';

/// When the shared file is written and deleted, and what a failure leaves
/// (docs/adr/0053-content-of-surfaces-outside-the-app.md, "Keeping the file up
/// to date").
void main() {
  final start = DateTime.utc(2026, 12, 5, 21);
  final taken = DateTime.utc(2026, 12, 5, 20);
  late FakeSurfaceStore store;
  late FakeInitializationPorts ports;
  late FixedClock clock;
  late AppDatabase db;
  late SurfaceRunner runner;
  late ProviderContainer container;

  /// A process of the app over the same journal and file.
  ProviderContainer newProcess({
    SurfaceStore? over,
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
      surfaceStoreProvider.overrideWithValue(over ?? store),
      clockProvider.overrideWithValue(clock),
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
      surfaceRunnerProvider.overrideWithValue((i, now) => runner(i, now)),
    ],
  );

  /// Not in `setUp`, whose zone has another clock than the tests.
  void create() {
    store = FakeSurfaceStore();
    ports = FakeInitializationPorts(FakeDevice.onboarded());
    clock = FixedClock(start);
    db = openTestDatabase();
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
    await tester.pump(SurfaceWriter.burst);
    await spin(tester);
  }

  void testWriter(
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
    container.read(surfaceWriterProvider);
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

  int count(String call) => store.calls.where((c) => c == call).length;
  int writes() => count('write');
  String? shownName() => switch (store.stored) {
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

  group('before the launch is ready', () {
    testWriter('nothing asks for a widget, writes or deletes, until the '
        'onboarding is done', (tester) async {
      container.dispose();
      ports = FakeInitializationPorts(FakeDevice());
      container = newProcess();
      await dose('i1');
      await startApp(tester);
      final launch = container.read(launchControllerProvider.notifier);
      expect(container.read(launchControllerProvider), isA<LaunchWelcome>());
      await comeBack(tester);
      expect(store.calls, isEmpty);

      unawaited(launch.confirmWelcome());
      await settle(tester);
      expect(container.read(launchControllerProvider), isA<LaunchChoice>());
      await comeBack(tester);
      expect(store.calls, isEmpty);

      unawaited(launch.startFresh());
      await settle(tester);
      expect(container.read(launchControllerProvider), isA<LaunchReady>());
      expect(shownName(), 'MDMA');
    });

    testWriter('nor after a start that failed', (tester) async {
      container.dispose();
      ports = FakeInitializationPorts(
        FakeDevice.onboarded(),
        failures: {PortOp.openDatabase: const StorageFailed('x')},
      );
      container = newProcess();
      await startApp(tester);
      expect(container.read(launchControllerProvider), isA<LaunchFailed>());
      await comeBack(tester);
      expect(store.calls, isEmpty);
    });
  });

  group('without a widget that shows it', () {
    testWriter('a file is deleted once, nothing is written, and the journal '
        'is not read', (tester) async {
      store
        ..presence = WidgetPresence.none
        ..stored = const NothingActive();
      await dose('i1');
      await startApp(tester);
      expect(store.stored, isNull);
      await dose('i2', at: start);
      await hideNames();
      await settle(tester);
      await comeBack(tester);
      expect(count('delete'), 1);
      expect(writes(), 0);
      expect(container.read(surfaceContentProvider.exists), isFalse);
    });

    testWriter('it is written once one is there, when the app comes back, and '
        'deleted when the last one goes', (tester) async {
      store.presence = WidgetPresence.none;
      await dose('i1');
      await startApp(tester);
      store.presence = WidgetPresence.installed;
      await comeBack(tester);
      expect(shownName(), 'MDMA');
      store.presence = WidgetPresence.none;
      await comeBack(tester);
      expect(store.stored, isNull);
      expect(container.read(surfaceContentProvider.exists), isFalse);
    });

    testWriter('it is asked before every write', (tester) async {
      await dose('i1');
      await startApp(tester);
      final before = writes();
      store.presence = WidgetPresence.none;
      await dose('i2', at: start);
      await settle(tester);
      expect(writes(), before);
      expect(store.stored, isNull);
    });

    testWriter('a delete that failed is tried again', (tester) async {
      store
        ..presence = WidgetPresence.none
        ..stored = const NothingActive()
        ..failing['delete'] = SurfaceStoreFailure.deleteFailed;
      await startApp(tester);
      expect(store.stored, isNotNull);
      final before = count('delete');
      store.failing.clear();
      await tester.pump(SurfaceWriter.retries.first);
      await settle(tester);
      expect(store.stored, isNull);
      expect(count('delete'), before + 1);
    });
  });

  group('while no installed widget shows the content', () {
    testWriter('the store of the app is asked to write nothing', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel(MethodChannelSurfaceStore.channelName);
      final asked = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked.add(call.method);
        // What the handler answers when only other widgets are on a screen:
        // SurfaceStoreTests.swift.
        return call.method == 'widgets' ? 'none' : true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final temp = Directory.systemTemp.createTempSync('zadrya_writer_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final record = File('${temp.path}/${SurfaceRecord.fileName}');
      for (final over in [
        MethodChannelSurfaceStore(record: SurfaceRecord(() async => record)),
        const NoSurfaceStore(),
      ]) {
        container.dispose();
        container = newProcess(over: over);
        await startApp(tester);
        await dose(over is NoSurfaceStore ? 'i2' : 'i1');
        await hideNames(hide: over is NoSurfaceStore);
        await settle(tester);
        await comeBack(tester);
        expect(container.read(surfaceContentProvider.exists), isFalse);
      }
      expect(asked.toSet(), {'widgets', 'delete'});
      expect(record.existsSync(), isFalse);
    });
  });

  group('the content', () {
    testWriter('follows the journal, one write for a burst, and none when it '
        'says the same', (tester) async {
      await startApp(tester);
      expect(store.stored, const NothingActive());
      expect(writes(), 1);
      await dose('i1');
      await spin(tester);
      await dose('i2', at: taken.add(const Duration(minutes: 10)));
      await spin(tester);
      await dose('i3', at: start, substance: 'Caffeine');
      await settle(tester);
      expect(shownName(), 'Caffeine');
      expect(writes(), 2);

      // Another experience, long over.
      await insertRawExperience(db, uuid('e2'));
      await dose('i4', experience: 'e2', at: DateTime.utc(2026));
      await container
          .read(settingsRepositoryProvider)
          .write(SettingKey.languagePreference, LanguagePreference.es);
      await settle(tester);
      await comeBack(tester);
      expect(writes(), 2);
    });

    testWriter('that is not read yet writes nothing, least of all that '
        'nothing is active', (tester) async {
      final gate = Completer<void>();
      runner = (input, now) async {
        await gate.future;
        return surfaceContentOf(input, now);
      };
      await dose('i1');
      await startApp(tester);
      expect(count('widgets'), isNot(0));
      expect(writes(), 0);
      expect(count('delete'), 0);
      gate.complete();
      await settle(tester);
      expect(shownName(), 'MDMA');
      expect(writes(), 1);
    });

    testWriter('that cannot be computed shows nothing, and says so to '
        'nobody', (tester) async {
      await dose('i1');
      await startApp(tester);
      runner = (input, now) async => throw StateError('MDMA');
      await dose('i2', at: start);
      await settle(tester);
      expect(store.stored, const NothingActive());
    });

    testWriter('that ends makes room for another experience', (tester) async {
      // MDMA until 02:00, and an older Caffeine dose for the window of 12 h.
      await insertRawExperience(db, uuid('e2'));
      await dose('i1');
      await dose(
        'i2',
        experience: 'e2',
        substance: 'Caffeine',
        at: DateTime.utc(2026, 12, 5, 19),
      );
      await startApp(tester);
      expect(shownName(), 'MDMA');
      final before = writes();
      clock.set(DateTime.utc(2026, 12, 6, 2));
      await tester.pump(const Duration(hours: 5));
      await settle(tester);
      expect(shownName(), 'Caffeine');
      expect(writes(), before + 1);
    });

    testWriter('is computed again when the app comes back, after its end '
        'passed meanwhile', (tester) async {
      await dose('i1');
      await startApp(tester);
      await comeBack(tester, const Duration(hours: 12));
      expect(store.stored, const NothingActive());
    });

    testWriter('comes back with the app after every retry of a read '
        'failed', (tester) async {
      await dose('i1');
      await startApp(tester);
      await hideTable(db, 'ingestion');
      db.notifyUpdates({const TableUpdate('ingestion')});
      await settle(tester);
      expect(store.stored, const NothingActive());
      for (var n = 0; n < 12; n++) {
        await tester.pump(const Duration(seconds: 10));
        await spin(tester);
      }
      await showTable(db, 'ingestion');
      await tester.pump(const Duration(minutes: 5));
      await settle(tester);
      expect(store.stored, const NothingActive(), reason: 'no retry is left');
      await comeBack(tester);
      expect(shownName(), 'MDMA');
    });
  });

  group('names that become hidden', () {
    testWriter('go at once, before the content is computed again', (
      tester,
    ) async {
      await dose('i1');
      await startApp(tester);
      expect(shownName(), 'MDMA');
      runner = (input, now) => Completer<Never>().future;
      await hideNames();
      // Without the time of a burst.
      await spin(tester);
      expect(
        store.stored,
        ActiveWithoutNames(
          lastTakenAt: taken,
          showUntil: DateTime.utc(2026, 12, 6, 2),
        ),
      );
    });

    testWriter('are written once, and come back when shown again', (
      tester,
    ) async {
      await dose('i1');
      await startApp(tester);
      final before = writes();
      await hideNames();
      await settle(tester);
      expect(writes(), before + 1);
      await hideNames(hide: false);
      await settle(tester);
      expect(shownName(), 'MDMA');
    });

    testWriter('during a write go right after it', (tester) async {
      await startApp(tester);
      final gate = Completer<void>();
      store.onCall = (call) => call == 'write' ? gate.future : null;
      await dose('i1');
      await settle(tester);
      await hideNames();
      await settle(tester);
      store.onCall = null;
      gate.complete();
      await spin(tester);
      expect(store.stored, isA<ActiveWithoutNames>());
    });

    testWriter('go when the system does not say whether a widget is '
        'installed', (tester) async {
      await dose('i1');
      await startApp(tester);
      store.onCall = (call) =>
          call == 'widgets' ? Completer<void>().future : null;
      await hideNames();
      await spin(tester);
      expect(shownName(), 'MDMA');
      await tester.pump(SurfaceWriter.presenceLimit);
      await spin(tester);
      expect(store.stored, isNull);
      // The pass that waits for its own answer by now.
      await tester.pump(SurfaceWriter.presenceLimit);
    });

    testWriter('go with the file when it cannot be replaced', (tester) async {
      await dose('i1');
      await startApp(tester);
      // The write did not start: what was there stays.
      store
        ..failing['write'] = SurfaceStoreFailure.notRecorded
        ..keepsFileOnFailedWrite = true;
      await hideNames();
      await spin(tester);
      expect(store.stored, isNull);
    });
  });

  group('one write at a time', () {
    testWriter('and the latest content wins', (tester) async {
      await startApp(tester);
      final before = writes();
      final gate = Completer<void>();
      var running = 0;
      var most = 0;
      store.onCall = (call) async {
        if (call != 'write') return;
        most = ++running > most ? running : most;
        await gate.future;
        running--;
      };
      for (final (n, substance) in ['MDMA', 'Caffeine', 'MDMA'].indexed) {
        await dose(
          'i$n',
          substance: substance,
          at: taken.add(Duration(minutes: n)),
        );
        await settle(tester);
      }
      expect(writes(), before + 1);
      gate.complete();
      await settle(tester);
      expect(writes(), before + 2);
      expect(most, 1);
      expect(
        (store.stored! as ActiveContent).lastTakenAt,
        taken.add(const Duration(minutes: 2)),
      );
    });
  });

  group('a write that fails', () {
    testWriter('leaves no file and is tried again, waiting longer, until it '
        'works', (tester) async {
      await startApp(tester);
      store.failing['write'] = SurfaceStoreFailure.writeFailed;
      await dose('i1');
      await settle(tester);
      expect(store.stored, isNull);
      var tries = writes();
      for (final wait in [
        ...SurfaceWriter.retries,
        SurfaceWriter.retries.last,
      ]) {
        await tester.pump(wait - const Duration(seconds: 1));
        await spin(tester);
        expect(writes(), tries, reason: 'not before $wait');
        await tester.pump(const Duration(seconds: 1));
        await spin(tester);
        expect(writes(), ++tries, reason: 'after $wait');
      }
      store.failing.clear();
      await comeBack(tester);
      expect(shownName(), 'MDMA');
      final done = writes();
      await tester.pump(const Duration(minutes: 10));
      await spin(tester);
      expect(writes(), done);
    });
  });

  group('on Android', () {
    testWriter('a widget placed again after the last one was removed gets its '
        'content', (tester) async {
      store.tellsFile = true;
      await dose('i1');
      await startApp(tester);
      expect(shownName(), 'MDMA');
      await comeBack(tester);
      final before = writes();
      await comeBack(tester);
      expect(writes(), before, reason: 'the file is still there');

      // Removed and placed again meanwhile, without a look in between.
      store.stored = null;
      await comeBack(tester);
      expect(writes(), before + 1);
      expect(shownName(), 'MDMA');
    });

    testWriter('a widget that keeps its last drawing after a write is drawn '
        'again, and the file stays for the others', (tester) async {
      store.notDrawn = true;
      await dose('i1');
      await startApp(tester);
      expect(shownName(), 'MDMA');
      expect(count('delete'), 0);
      final before = writes();
      await tester.pump(SurfaceWriter.retries.first);
      await spin(tester);
      expect(writes(), before + 1);
      expect(count('delete'), 0);

      store.notDrawn = false;
      await tester.pump(SurfaceWriter.retries[1]);
      await spin(tester);
      expect(writes(), before + 2);
      await tester.pump(const Duration(minutes: 10));
      await spin(tester);
      expect(writes(), before + 2);
    });

    testWriter('a widget that keeps its last drawing after a delete is '
        'cleared again', (tester) async {
      store
        ..presence = WidgetPresence.none
        ..notDrawn = true;
      await startApp(tester);
      final before = count('delete');
      store.notDrawn = false;
      await tester.pump(SurfaceWriter.retries.first);
      await spin(tester);
      expect(count('delete'), before + 1);
      await tester.pump(const Duration(minutes: 10));
      await spin(tester);
      expect(count('delete'), before + 1);
    });
  });

  testWriter('a new reason to write begins the waits again', (tester) async {
    await startApp(tester);
    store.failing['write'] = SurfaceStoreFailure.writeFailed;
    await dose('i1');
    await settle(tester);
    for (final wait in SurfaceWriter.retries) {
      await tester.pump(wait);
      await spin(tester);
    }
    await dose('i2', at: start);
    await settle(tester);
    store.failing.clear();
    await tester.pump(SurfaceWriter.retries.first);
    await spin(tester);
    expect(shownName(), 'MDMA');
  });

  testWriter('no answer about widgets writes nothing, and is asked for '
      'again', (tester) async {
    store.presence = WidgetPresence.unknown;
    await dose('i1');
    await startApp(tester);
    expect(store.calls.toSet(), {'widgets'});
    store.presence = WidgetPresence.installed;
    await tester.pump(SurfaceWriter.retries.first);
    await settle(tester);
    expect(shownName(), 'MDMA');
  });

  testWriter('a process killed after a write and before the widgets were '
      'drawn again: the next start writes the same content once more', (
    tester,
  ) async {
    await dose('i1');
    await startApp(tester);
    final stored = store.stored;
    final before = writes();
    container.dispose();
    container = newProcess();
    await startApp(tester);
    expect(writes(), before + 1);
    expect(store.stored, stored);
  });

  for (final presence in WidgetPresence.values) {
    testWriter('a process killed after the names were hidden and before the '
        'write: the next start takes them off (${presence.name})', (
      tester,
    ) async {
      await dose('i1');
      await startApp(tester);
      store.onCall = (call) =>
          call == 'write' ? Completer<void>().future : null;
      await hideNames();
      await settle(tester);
      expect(store.calls.last, 'write');
      container.dispose();
      expect(shownName(), 'MDMA', reason: 'the old file is still there');

      store
        ..onCall = null
        ..presence = presence;
      container = newProcess();
      await startApp(tester);
      expect(
        store.stored,
        presence == WidgetPresence.installed
            ? isA<ActiveWithoutNames>()
            : isNull,
      );
    });
  }

  group('a provider that throws', () {
    testWriter('for the content does not end the writer: a name that is '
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
      await startApp(tester);
      expect(shownName(), 'MDMA');

      var asked = count('widgets');
      isBroken = true;
      container.invalidate(surfaceReadingProvider);
      await spin(tester);
      expect(count('widgets'), greaterThan(asked));
      expect(shownName(), 'MDMA');
      // Riverpod has given up by then, and the writer has not.
      for (var n = 0; n < 40; n++) {
        await tester.pump(const Duration(seconds: 5));
        await spin(tester);
      }
      asked = count('widgets');
      await tester.pump(SurfaceWriter.retries.last);
      await spin(tester);
      expect(count('widgets'), greaterThan(asked));
      expect(shownName(), 'MDMA');
      await hideNames();
      await spin(tester);
      expect(store.stored, isA<ActiveWithoutNames>());

      isBroken = false;
      await hideNames(hide: false);
      await comeBack(tester);
      expect(shownName(), 'MDMA');
      expect(
        await tester.runAsync(container.read(workInFlightProvider).stopAll),
        isTrue,
      );
    });

    testWriter('for the names hides them, and does not end the writer', (
      tester,
    ) async {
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
      await startApp(tester);
      expect(shownName(), 'MDMA');

      isBroken = true;
      container.invalidate(substanceNamesVisibleProvider);
      await spin(tester);
      expect(store.stored, isA<ActiveWithoutNames>());

      isBroken = false;
      container.invalidate(substanceNamesVisibleProvider);
      await settle(tester);
      await comeBack(tester);
      expect(shownName(), 'MDMA');
    });
  });

  group('the stop', () {
    testWriter('waits for the write under way, and nothing begins after '
        'it', (tester) async {
      await startApp(tester);
      final gate = Completer<void>();
      store.onCall = (call) => call == 'write' ? gate.future : null;
      await dose('i1');
      await settle(tester);
      final before = store.calls.length;
      await dose('i2', at: start);
      await settle(tester);

      final work = container.read(workInFlightProvider);
      bool? ended;
      unawaited(work.stopAll().then((all) => ended = all));
      await spin(tester);
      expect(ended, isNull);
      gate.complete();
      await spin(tester);
      expect(ended, isTrue);
      await hideNames();
      await dose('i3', at: start);
      await settle(tester);
      await comeBack(tester);
      await tester.pump(const Duration(hours: 13));
      await settle(tester);
      expect(store.calls, hasLength(before));
    });

    testWriter('does not say that it ended while the store has not answered '
        'a write', (tester) async {
      await startApp(tester);
      store.onCall = (call) =>
          call == 'write' ? Completer<void>().future : null;
      await dose('i1');
      await settle(tester);
      final work = container.read(workInFlightProvider);
      bool? ended;
      unawaited(work.stopAll().then((all) => ended = all));
      await tester.pump(work.timeout - const Duration(seconds: 1));
      await spin(tester);
      expect(ended, isNull);
      await tester.pump(const Duration(seconds: 1));
      await spin(tester);
      expect(ended, isFalse);
    });

    testWriter('begins nothing after an answer about widgets that was under '
        'way, and nothing later on', (tester) async {
      await dose('i1');
      await startApp(tester);
      final gate = Completer<void>();
      store.onCall = (call) => call == 'widgets' ? gate.future : null;
      await hideNames();
      await spin(tester);
      final before = store.calls.length;
      final stopped = container.read(surfaceWriterProvider.notifier).stop();
      gate.complete();
      await spin(tester);
      await stopped;
      await dose('i2', at: start);
      await settle(tester);
      await comeBack(tester);
      expect(store.calls, hasLength(before));
      expect(shownName(), 'MDMA');
    });

    testWriter('comes with a launch that is not ready any more', (
      tester,
    ) async {
      await startApp(tester);
      final before = store.calls.length;
      ports.pauses[PortOp.databaseExists] = Completer<void>().future;
      container.invalidate(launchControllerProvider);
      await settle(tester);
      expect(container.read(launchControllerProvider), isA<LaunchChecking>());
      await dose('i1');
      await settle(tester);
      await comeBack(tester);
      expect(store.calls, hasLength(before));
    });

    testWriter('during a computation or before a burst ends leaves the file '
        'as it is', (tester) async {
      await startApp(tester);
      final before = store.calls.length;
      final gate = Completer<void>();
      runner = (input, now) async {
        await gate.future;
        return surfaceContentOf(input, now);
      };
      await dose('i1');
      await spin(tester);
      await container.read(workInFlightProvider).stopAll();
      gate.complete();
      await settle(tester);
      expect(store.calls, hasLength(before));
    });

    testWriter('with a pass that waits for its turn: after a wipe that was '
        'cancelled the writer works again', (tester) async {
      await startApp(tester);
      final gate = Completer<void>();
      store.onCall = (call) => call == 'write' ? gate.future : null;
      await dose('i1');
      await settle(tester);
      expect(store.calls.last, 'write');
      // Waits for the write.
      await hideNames();
      await spin(tester);
      ports.failures[PortOp.closeDatabase] = const StorageFailed('x');
      final outcome = container
          .read(launchControllerProvider.notifier)
          .wipeAllData();
      await spin(tester);
      store.onCall = null;
      gate.complete();
      await settle(tester);
      expect(await outcome, isA<WipeCancelled>());
      await settle(tester);
      expect(store.stored, isA<ActiveWithoutNames>());
    });

    testWriter('ends with a wipe that was cancelled: the file is written '
        'again', (tester) async {
      await dose('i1');
      await startApp(tester);
      final before = writes();
      ports.failures[PortOp.closeDatabase] = const StorageFailed('x');
      final outcome = container
          .read(launchControllerProvider.notifier)
          .wipeAllData();
      await settle(tester);
      expect(await outcome, isA<WipeCancelled>());
      expect(container.read(launchControllerProvider), isA<LaunchReady>());
      await settle(tester);
      expect(writes(), before + 1);
      expect(shownName(), 'MDMA');
    });
  });
}
