// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';

import '../../journal/data/journal_test_support.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../data/controlled_store.dart';
import '../data/fake_github.dart';
import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';

void main() {
  final schemas = vendoredSchemas();
  final bundledBytes = File('assets/dataset/substances.json').readAsBytesSync();
  late TestSigner signer;
  late AppDatabase db;
  late Directory temp;
  late ControlledStore store;
  late DatasetRepository repository;
  late FakeGitHub github;
  late FixedClock clock;
  late int clientsBuilt;

  setUpAll(() async => signer = await TestSigner.generate('current'));

  setUp(() async {
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('dataset_update_controller');
    clock = FixedClock(DateTime.utc(2026, 12, 12, 9));
    store = ControlledStore(Directory('${temp.path}/dataset'));
    repository = DatasetRepository(
      database: db,
      store: store,
      bundledBytes: () async => bundledBytes,
      schemas: schemas,
      pinnedKeys: [signer.pinned],
      appVersion: const SemanticVersion(0, 1, 0),
      clock: clock.now,
    );
    await repository.loadActive();
    github = FakeGitHub();
    clientsBuilt = 0;
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  ProviderContainer container({Stream<SettingRead<bool>>? switchReads}) {
    final c = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(
          FakeInitializationPorts(FakeDevice.onboarded()),
        ),
        datasetRepositoryProvider.overrideWithValue(repository),
        settingsRepositoryProvider.overrideWithValue(SettingsRepository(db)),
        clockProvider.overrideWithValue(clock),
        datasetDownloadClientFactoryProvider.overrideWithValue(() {
          clientsBuilt++;
          return DatasetDownloadClient(github.client);
        }),
        if (switchReads != null)
          datasetUpdatesEnabledSettingProvider.overrideWith((_) => switchReads),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> storeSwitch(String json) => db
      .into(db.settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(key: 'dataset.updates.enabled', value: json),
      );

  Future<void> lastCheckAt(DateTime at) =>
      (db.update(db.datasetStates)..where((s) => s.id.equals(1))).write(
        DatasetStatesCompanion(lastCheckAt: Value(at.millisecondsSinceEpoch)),
      );

  Future<void> serveNewer([String version = '1.0.1']) async => serveLatest(
    github,
    'dataset-v$version',
    await signedRelease(
      signer,
      encode(minimalDataset(datasetVersion: version)),
    ),
  );

  /// Lets real I/O go on until [done] holds.
  Future<void> until(bool Function() done) async {
    for (var tries = 0; tries < 2000; tries++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('the expected step never came');
  }

  /// A container whose launch is ready and whose details are watched, as
  /// Settings does, so that they rebuild while an operation runs.
  Future<ProviderContainer> openSettings() async {
    final c = container()
      ..listen(chosenDatasetProvider, (_, _) {})
      ..listen(datasetSettingsProvider, (_, _) {}, onError: (_, _) {});
    await until(() => c.read(launchControllerProvider) is LaunchReady);
    c.read(chosenDatasetProvider.notifier).inUse = await repository
        .loadActive();
    return c;
  }

  /// What is in memory, in the row, on disk and in the details agree.
  Future<void> expectInUse(
    ProviderContainer c,
    String version,
    DatasetSource source, {
    String? ready,
  }) async {
    final chosen = c.read(chosenDatasetProvider)!;
    expect('${chosen.loaded.dataset.datasetVersion}', version);
    expect(chosen.source, source);
    final row = (await repository.state())!;
    expect(row.activeVersion, ready ?? version);
    expect(row.source, ready == null ? source.name : 'downloaded');
    expect(
      store.root.existsSync()
          ? store.root.listSync().map((e) => e.path.split('/').last)
          : isEmpty,
      row.source == 'downloaded' ? [row.sha256] : isEmpty,
    );
    final details = await c.read(datasetSettingsProvider.future);
    expect(details.version, version);
    expect(details.origin.name, source.name);
    expect(details.waiting, ready != null);
    expect(details.fallback, isNull);
    expect(c.read(datasetUpdateProvider).ready?.toString(), ready);
  }

  group('the start-up check never runs', () {
    for (final (name, json) in [
      ('with the switch absent', null),
      ('with the switch off', 'false'),
      ('with an invalid value', '"yes"'),
      ('with the text "true"', '"true"'),
      ('with the number 1', '1'),
    ]) {
      test(name, () async {
        if (json != null) await storeSwitch(json);
        await serveNewer();
        final c = container();
        expect(
          await c.read(datasetUpdateProvider.notifier).startupCheck(),
          isNull,
        );
        expect(clientsBuilt, 0);
        expect(github.requests, isEmpty);
        expect((await repository.state())!.lastCheckAt, isNull);
      });
    }

    test('with the switch on and a check not due', () async {
      await storeSwitch('true');
      await lastCheckAt(clock.now().subtract(const Duration(days: 6)));
      await serveNewer();
      final c = container();
      expect(
        await c.read(datasetUpdateProvider.notifier).startupCheck(),
        isNull,
      );
      expect(clientsBuilt, 0);
      expect(github.requests, isEmpty);
    });

    test('without a dataset_state row', () async {
      await storeSwitch('true');
      await db.delete(db.datasetStates).go();
      final c = container();
      expect(
        await c.read(datasetUpdateProvider.notifier).startupCheck(),
        isNull,
      );
      expect(clientsBuilt, 0);
    });
  });

  test('the start-up check runs once when on and due, quietly', () async {
    await storeSwitch('true');
    await lastCheckAt(clock.now().subtract(const Duration(days: 7)));
    await serveNewer();
    final c = container();
    final notifier = c.read(datasetUpdateProvider.notifier);

    final result = await notifier.startupCheck();
    expect(result!.outcome, UpdateCheckOutcome.installed);
    expect(clientsBuilt, 1);
    final state = c.read(datasetUpdateProvider);
    expect(state.quiet, isTrue);
    expect(state.isRunning, isFalse);
    expect(state.ready, const SemanticVersion(1, 0, 1));

    // At most once per run of the app, even when it would be due again.
    await lastCheckAt(DateTime.utc(2020));
    expect(await notifier.startupCheck(), isNull);
    expect(clientsBuilt, 1);
  });

  test('"Check now" runs whatever the switch says', () async {
    await storeSwitch('false');
    final c = container();
    final result = await c.read(datasetUpdateProvider.notifier).checkNow();
    // Nothing is served: the latest release page answers 404.
    expect(result!.outcome, UpdateCheckOutcome.offline);
    expect(clientsBuilt, 1);
    expect(c.read(datasetUpdateProvider).quiet, isFalse);
    expect(
      (await repository.state())!.lastCheckAt,
      clock.now().millisecondsSinceEpoch,
    );
  });

  test('one check at a time, with its phases and a cancel', () async {
    final answer = Completer<http.StreamedResponse>();
    github.routes['https://github.com/Zadrya/Data/releases/latest'] = () =>
        answer.future;
    final c = container();
    final notifier = c.read(datasetUpdateProvider.notifier);
    final phases = <UpdatePhase?>[];
    c.listen(datasetUpdateProvider, (_, next) => phases.add(next.phase));

    final first = notifier.checkNow();
    await pumpEventQueue();
    expect(c.read(datasetUpdateProvider).phase, UpdatePhase.checking);
    expect(await notifier.checkNow(), isNull, reason: 'already running');
    notifier.cancel();
    expect((await first)!.outcome, UpdateCheckOutcome.cancelled);
    expect(c.read(datasetUpdateProvider).isRunning, isFalse);
    expect(phases.last, isNull);

    notifier.dismissResult();
    expect(c.read(datasetUpdateProvider).result, isNull);
  });

  test('"Use now" puts the installed dataset in use', () async {
    await serveNewer();
    final c = container()
      ..listen(activeDatasetProvider, (_, _) {}, onError: (_, _) {});
    final result = await c.read(datasetUpdateProvider.notifier).checkNow();
    expect(result!.version, const SemanticVersion(1, 0, 1));
    expect(c.read(datasetUpdateProvider).ready, isNotNull);

    final inUse = await c.read(datasetSettingsProvider.notifier).useInstalled();

    expect(inUse, isTrue);
    expect(c.read(datasetUpdateProvider).ready, isNull);
    expect(c.read(chosenDatasetProvider)!.source, DatasetSource.downloaded);
    final dataset = await c.read(activeDatasetProvider.future);
    expect(dataset.datasetVersion, const SemanticVersion(1, 0, 1));
    final details = await c.read(datasetSettingsProvider.future);
    expect(details.origin, DatasetOrigin.downloaded);
    expect(details.fallback, isNull);
  });

  test('"Use now" on files that changed keeps the bundled dataset and says '
      'why', () async {
    await serveNewer();
    final c = container();
    await c.read(datasetUpdateProvider.notifier).checkNow();
    for (final file in Directory(
      '${temp.path}/dataset',
    ).listSync(recursive: true)) {
      if (file is File && file.path.endsWith('substances.json')) {
        file.writeAsStringSync('{}');
      }
    }

    final inUse = await c.read(datasetSettingsProvider.notifier).useInstalled();

    expect(inUse, isFalse);
    expect(c.read(chosenDatasetProvider)!.source, DatasetSource.bundled);
    final details = await c.read(datasetSettingsProvider.future);
    expect(details.fallback, FallbackNotice.notVerified);
  });

  test(
    'until it is used, the details are those of the dataset in use',
    () async {
      await serveNewer();
      final bundled = await repository.loadActive();
      // The launch sets the dataset in use once it is ready.
      final c = container()..listen(chosenDatasetProvider, (_, _) {});
      await pumpEventQueue();
      expect(c.read(launchControllerProvider), isA<LaunchReady>());
      c.read(chosenDatasetProvider.notifier).inUse = bundled;
      final before = await c.read(datasetSettingsProvider.future);
      expect(before.waiting, isFalse);
      expect(before.installedAt, isNotNull);

      await c.read(datasetUpdateProvider.notifier).checkNow();

      // The row already names the download, which no screen shows yet.
      expect((await repository.state())!.activeVersion, '1.0.1');
      final waiting = await c.read(datasetSettingsProvider.future);
      expect(waiting.waiting, isTrue);
      expect(waiting.version, '1.0.0');
      expect(waiting.origin, DatasetOrigin.bundled);
      expect(waiting.installedAt, isNull);
      expect(waiting.lastCheckAt, clock.now());

      await c.read(datasetSettingsProvider.notifier).useInstalled();
      final used = await c.read(datasetSettingsProvider.future);
      expect(used.waiting, isFalse);
      expect(used.version, '1.0.1');
      expect(used.installedAt, isNotNull);
    },
  );

  test(
    '"Use now" after a restore says the bundled dataset is in use',
    () async {
      await serveNewer();
      final c = container();
      await c.read(datasetUpdateProvider.notifier).checkNow();
      await c.read(datasetSettingsProvider.notifier).restoreBundled();
      expect(
        await c.read(datasetSettingsProvider.notifier).useInstalled(),
        isFalse,
      );
    },
  );

  test('a restore stops a running check', () async {
    final answer = Completer<http.StreamedResponse>();
    github.routes['https://github.com/Zadrya/Data/releases/latest'] = () =>
        answer.future;
    final c = container();
    final notifier = c.read(datasetUpdateProvider.notifier);
    final check = notifier.checkNow();
    await pumpEventQueue();
    expect(c.read(datasetUpdateProvider).isRunning, isTrue);

    await c.read(datasetSettingsProvider.notifier).restoreBundled();

    expect(await check, isNull);
    expect(c.read(datasetUpdateProvider), const DatasetUpdateState());
    expect((await repository.state())!.source, 'bundled');
    // A later check is not affected.
    await serveNewer();
    expect((await notifier.checkNow())!.outcome, UpdateCheckOutcome.installed);
  });

  test('a restore during the verification wins over the download', () async {
    await serveNewer();
    final c = container();
    final notifier = c.read(datasetUpdateProvider.notifier);
    Future<void>? restored;
    c.listen(datasetUpdateProvider, (_, next) {
      if (next.phase == UpdatePhase.verifying) {
        restored ??= c.read(datasetSettingsProvider.notifier).restoreBundled();
      }
    });

    expect(await notifier.checkNow(), isNull, reason: 'nothing to offer');
    await restored;

    expect(c.read(datasetUpdateProvider).ready, isNull);
    expect((await repository.state())!.source, 'bundled');
    expect((await repository.loadActive()).fallbackReason, isNull);
  });

  group('turning the switch off', () {
    const latest = 'https://github.com/Zadrya/Data/releases/latest';

    /// Serves 1.0.1, with the answer to the first request held.
    Future<Completer<void>> holdFirstAnswer() async {
      await serveNewer();
      final answer = github.routes[latest]!;
      final hold = Completer<void>();
      github.routes[latest] = () async {
        await hold.future;
        return await answer();
      };
      return hold;
    }

    test('stops a running start-up check: no request follows', () async {
      await storeSwitch('true');
      final hold = await holdFirstAnswer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.startupCheck();
      await until(() => github.requests.isNotEmpty);

      notifier.automaticChecksOff();
      await storeSwitch('false');
      hold.complete();

      expect((await check)!.outcome, UpdateCheckOutcome.cancelled);
      await pumpEventQueue();
      expect(github.requests, hasLength(1));
      expect((await repository.state())!.source, 'bundled');
    });

    for (final json in ['false', '"no"']) {
      test('in another way than Settings ($json) stops it too', () async {
        await storeSwitch('true');
        final hold = await holdFirstAnswer();
        final c = container();
        final check = c.read(datasetUpdateProvider.notifier).startupCheck();
        await until(() => github.requests.isNotEmpty);

        await storeSwitch(json);

        expect((await check)!.outcome, UpdateCheckOutcome.cancelled);
        hold.complete();
        await pumpEventQueue();
        expect(github.requests, hasLength(1));
      });
    }

    test('stops it when the switch can no longer be read', () async {
      await storeSwitch('true');
      final hold = await holdFirstAnswer();
      final reads = StreamController<SettingRead<bool>>();
      addTearDown(reads.close);
      final c = container(switchReads: reads.stream);
      final check = c.read(datasetUpdateProvider.notifier).startupCheck();
      await until(() => github.requests.isNotEmpty);

      reads.addError(StateError('cannot be read'));

      expect((await check)!.outcome, UpdateCheckOutcome.cancelled);
      hold.complete();
      await pumpEventQueue();
      expect(github.requests, hasLength(1));
    });

    test('while the start-up check reads its settings prevents it', () async {
      await storeSwitch('true');
      await serveNewer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.startupCheck();
      notifier.automaticChecksOff();

      expect(await check, isNull);
      expect(clientsBuilt, 0);
      expect(github.requests, isEmpty);
      expect((await repository.state())!.lastCheckAt, isNull);
    });

    test('leaves a "Check now" alone', () async {
      await storeSwitch('true');
      final hold = await holdFirstAnswer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.checkNow();
      await until(() => github.requests.isNotEmpty);
      notifier.automaticChecksOff();
      await storeSwitch('false');
      hold.complete();
      expect((await check)!.outcome, UpdateCheckOutcome.installed);
    });
  });

  group('stop, for a restore and the wipe', () {
    test('waits for the installation, and reports nothing', () async {
      await serveNewer();
      store.holdWrite = Completer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.checkNow();
      await until(() => store.writes == 1);

      var stopped = false;
      final stop = notifier.stop().then((_) => stopped = true);
      await pumpEventQueue();
      expect(stopped, isFalse, reason: 'the installation still writes');
      expect(await notifier.checkNow(), isNull, reason: 'none may start');
      store.holdWrite!.complete();
      await stop;

      expect(await check, isNull);
      expect(c.read(datasetUpdateProvider), const DatasetUpdateState());
      // Nothing writes any more: the files can be deleted.
      final requests = github.requests.length;
      store.root.deleteSync(recursive: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(store.root.existsSync(), isFalse);
      expect(github.requests, hasLength(requests));
    });

    test('waits for a "Use now"', () async {
      await serveNewer();
      final c = container();
      await c.read(datasetUpdateProvider.notifier).checkNow();
      store.holdRead = Completer();
      final use = c.read(datasetSettingsProvider.notifier).useInstalled();
      await until(() => store.reads > 0);
      var stopped = false;
      final stop = c
          .read(datasetUpdateProvider.notifier)
          .stop()
          .then((_) => stopped = true);
      await pumpEventQueue();
      expect(stopped, isFalse);
      // No check runs, and still none may start.
      final requests = github.requests.length;
      expect(await c.read(datasetUpdateProvider.notifier).checkNow(), isNull);
      expect(github.requests, hasLength(requests));
      store.holdRead!.complete();
      await stop;
      expect(await use, isTrue);
    });

    test('waits for a check that only records its time', () async {
      await serveNewer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.checkNow();
      await notifier.stop();

      // It writes the row on its own, not as an operation of the repository.
      expect(c.read(datasetUpdateProvider).isRunning, isFalse);
      expect(await check, isNull);
      expect(github.requests, isEmpty);
    });

    test('waits for a restore that itself waits for a check', () async {
      await serveNewer();
      store.holdWrite = Completer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.checkNow();
      await until(() => store.writes == 1);
      // In this order the stop goes on first once the check has ended, when
      // the restore has not reached the repository yet.
      final stop = notifier.stop();
      final restore = c.read(datasetSettingsProvider.notifier).restoreBundled();
      await pumpEventQueue();
      store.holdWrite!.complete();
      await stop;

      // Set as the last step of the restore.
      expect(c.read(chosenDatasetProvider)?.source, DatasetSource.bundled);
      expect(await check, isNull);
      await restore;
    });

    test('waits for what is asked for while it waits', () async {
      await serveNewer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      await notifier.checkNow();
      store.holdRead = Completer();
      final use = c.read(datasetSettingsProvider.notifier).useInstalled();
      await until(() => store.reads > 0);
      final stop = notifier.stop();
      await pumpEventQueue();
      final restore = c.read(datasetSettingsProvider.notifier).restoreBundled();
      await pumpEventQueue();
      store.holdRead!.complete();
      await stop;

      expect(c.read(chosenDatasetProvider)?.source, DatasetSource.bundled);
      expect(await use, isTrue);
      await restore;
    });

    test('prevents a start-up check that still reads its settings', () async {
      await storeSwitch('true');
      await serveNewer();
      final c = container();
      final notifier = c.read(datasetUpdateProvider.notifier);
      final check = notifier.startupCheck();
      await notifier.stop();
      expect(await check, isNull);
      expect(github.requests, isEmpty);
    });

    test('nothing starts while a wipe holds the work back', () async {
      await serveNewer();
      // The launch is over: its start is what ends a hold.
      final c = await openSettings();
      final work = c.read(workInFlightProvider);
      final reads = store.reads;
      final notifier = c.read(datasetUpdateProvider.notifier);
      final settings = c.read(datasetSettingsProvider.notifier);
      expect(await work.stopAll(), isTrue);

      expect(await notifier.checkNow(), isNull);
      await expectLater(settings.useInstalled(), throwsStateError);
      await expectLater(settings.restoreBundled(), throwsStateError);
      expect(clientsBuilt, 0);
      expect(store.reads, reads);
      expect(store.writesAsked, 0);

      work.release();
      expect(
        (await notifier.checkNow())!.outcome,
        UpdateCheckOutcome.installed,
      );
    });

    test('does nothing when nothing runs, or before the launch', () async {
      await container().read(datasetUpdateProvider.notifier).stop();
      final early = ProviderContainer();
      addTearDown(early.dispose);
      TestWidgetsFlutterBinding.ensureInitialized();
      await early.read(datasetUpdateProvider.notifier).stop();
    });
  });

  group('one operation at a time, and the last request wins', () {
    test('a restore asked for while "Use now" loads', () async {
      await serveNewer();
      final c = await openSettings();
      await c.read(datasetUpdateProvider.notifier).checkNow();
      store.holdRead = Completer();
      final before = store.reads;

      final use = c.read(datasetSettingsProvider.notifier).useInstalled();
      await until(() => store.reads > before);
      final restore = c.read(datasetSettingsProvider.notifier).restoreBundled();
      await pumpEventQueue();
      // The restore waits: nothing it would change has changed.
      expect((await repository.state())!.source, 'downloaded');
      store.holdRead!.complete();

      expect(await use, isTrue);
      await restore;
      await expectInUse(c, '1.0.0', DatasetSource.bundled);
    });

    test('"Use now" asked for while a newer dataset is installed', () async {
      await serveNewer();
      final c = await openSettings();
      final notifier = c.read(datasetUpdateProvider.notifier);
      await notifier.checkNow();
      await serveNewer('1.0.2');
      store.holdWrite = Completer();
      final before = store.writes;

      final check = notifier.checkNow();
      await until(() => store.writes > before);
      final use = c.read(datasetSettingsProvider.notifier).useInstalled();
      await pumpEventQueue();
      expect(c.read(chosenDatasetProvider)!.source, DatasetSource.bundled);
      store.holdWrite!.complete();

      expect(await use, isTrue);
      expect((await check)!.version, const SemanticVersion(1, 0, 2));
      // The newer one is in use, and is no longer offered.
      await expectInUse(c, '1.0.2', DatasetSource.downloaded);
    });

    test('a newer dataset installed while "Use now" loads', () async {
      await serveNewer();
      final c = await openSettings();
      final notifier = c.read(datasetUpdateProvider.notifier);
      await notifier.checkNow();
      await serveNewer('1.0.2');
      final answer = Completer<void>();
      github.routes.updateAll(
        (_, route) => () async {
          await answer.future;
          return await route();
        },
      );
      final sent = github.requests.length;
      store.holdRead = Completer();
      final before = store.reads;

      // The check has recorded its time before "Use now" is asked for.
      final check = notifier.checkNow();
      await until(() => github.requests.length > sent);
      final use = c.read(datasetSettingsProvider.notifier).useInstalled();
      await until(() => store.reads > before);
      answer.complete();
      await until(
        () => c.read(datasetUpdateProvider).phase == UpdatePhase.verifying,
      );
      await pumpEventQueue();
      // The installation waits, so the files "Use now" reads are still there.
      expect((await repository.state())!.activeVersion, '1.0.1');
      store.holdRead!.complete();

      expect(await use, isTrue);
      expect((await check)!.version, const SemanticVersion(1, 0, 2));
      await expectInUse(c, '1.0.1', DatasetSource.downloaded, ready: '1.0.2');
    });

    test('a check asked for while "Use now" loads sends nothing until it has '
        'loaded, and keeps its time', () async {
      await serveNewer();
      final c = await openSettings();
      final notifier = c.read(datasetUpdateProvider.notifier);
      await notifier.checkNow();
      await serveNewer('1.0.2');
      final sent = github.requests.length;
      store.holdRead = Completer();
      final before = store.reads;

      final use = c.read(datasetSettingsProvider.notifier).useInstalled();
      await until(() => store.reads > before);
      final check = notifier.checkNow();
      await pumpEventQueue();
      expect(c.read(datasetUpdateProvider).phase, UpdatePhase.checking);
      expect(github.requests, hasLength(sent));
      store.holdRead!.complete();

      expect(await use, isTrue);
      expect((await check)!.version, const SemanticVersion(1, 0, 2));
      expect(
        (await repository.state())!.lastCheckAt,
        clock.now().millisecondsSinceEpoch,
      );
      await expectInUse(c, '1.0.1', DatasetSource.downloaded, ready: '1.0.2');
    });

    test('an operation that fails does not block the next one', () async {
      await serveNewer();
      final files = await signedRelease(
        signer,
        encode(minimalDataset(datasetVersion: '1.0.1')),
      );
      final refused = repository.install(files, tag: 'dataset-v9.9.9');
      final restored = repository.restoreBundled();
      await expectLater(refused, throwsA(isA<DatasetRejectedException>()));
      expect((await restored).source, DatasetSource.bundled);
      await repository.whenIdle();
    });
  });

  test('a restore clears the last outcome', () async {
    final c = container();
    await c.read(datasetUpdateProvider.notifier).checkNow();
    expect(c.read(datasetUpdateProvider).result, isNotNull);
    await c.read(datasetSettingsProvider.notifier).restoreBundled();
    expect(c.read(datasetUpdateProvider).result, isNull);
  });

  test('a restore clears a ready dataset', () async {
    await serveNewer();
    final c = container();
    await c.read(datasetUpdateProvider.notifier).checkNow();
    await c.read(datasetSettingsProvider.notifier).restoreBundled();
    expect(c.read(datasetUpdateProvider).ready, isNull);
    expect(c.read(chosenDatasetProvider)!.source, DatasetSource.bundled);
  });

  test(
    'a failing client factory is a storage outcome, never a crash',
    () async {
      final c = ProviderContainer(
        overrides: [
          initializationPortsProvider.overrideWithValue(
            FakeInitializationPorts(FakeDevice.onboarded()),
          ),
          datasetRepositoryProvider.overrideWithValue(repository),
          datasetDownloadClientFactoryProvider.overrideWithValue(
            () => throw StateError('no client'),
          ),
        ],
      );
      addTearDown(c.dispose);
      final result = await c.read(datasetUpdateProvider.notifier).checkNow();
      expect(result!.outcome, UpdateCheckOutcome.storageFailed);
    },
  );

  test('the default factory builds a client without sending anything', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(datasetDownloadClientFactoryProvider)().close();
  });

  test('outcomeOfDownloadFailure maps every failure', () {
    expect(
      {
        for (final error in <DatasetDownloadException>[
          const DownloadCancelledException('m'),
          const DownloadNetworkException('m'),
          const DownloadTimeoutException('m'),
          const DownloadStatusException('m'),
          const DownloadTooLargeException('m'),
          const DisallowedHostException('m'),
          const DisallowedRedirectException('m'),
          const ReleaseTagException('m'),
        ])
          error.runtimeType.toString(): outcomeOfDownloadFailure(error),
      },
      {
        'DownloadCancelledException': UpdateCheckOutcome.cancelled,
        'DownloadNetworkException': UpdateCheckOutcome.offline,
        'DownloadTimeoutException': UpdateCheckOutcome.offline,
        'DownloadStatusException': UpdateCheckOutcome.offline,
        'DownloadTooLargeException': UpdateCheckOutcome.tooLarge,
        'DisallowedHostException': UpdateCheckOutcome.unexpectedResponse,
        'DisallowedRedirectException': UpdateCheckOutcome.unexpectedResponse,
        'ReleaseTagException': UpdateCheckOutcome.unexpectedResponse,
      },
    );
  });
}
