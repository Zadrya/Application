// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

import '../../journal/data/journal_test_support.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';

void main() {
  final schemas = vendoredSchemas();
  final bundled = File('assets/dataset/substances.json').readAsBytesSync();
  late AppDatabase db;
  late Directory temp;
  late DatasetFileStore store;
  late TestSigner signer;
  final now = DateTime.utc(2026, 12, 1, 10);

  setUpAll(() async => signer = await TestSigner.generate('current'));

  setUp(() {
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('dataset_settings');
    store = DatasetFileStore(Directory('${temp.path}/dataset'));
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  DatasetRepository repository({Future<Uint8List> Function()? bytes}) =>
      DatasetRepository(
        database: db,
        store: store,
        bundledBytes: bytes ?? () async => bundled,
        schemas: schemas,
        pinnedKeys: [signer.pinned],
        appVersion: SemanticVersion.parse('0.1.0'),
        clock: () => now,
      );

  ProviderContainer container({
    DatasetRepository? repo,
    DatasetRejectedException? reason,
    List<String>? catalogReads,
  }) {
    final container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(
          FakeInitializationPorts(FakeDevice.onboarded()),
        ),
        datasetRepositoryProvider.overrideWithValue(repo ?? repository()),
        startFallbackReasonProvider.overrideWithValue(reason),
        activeDatasetProvider.overrideWith((ref) {
          catalogReads?.add('read');
          return Future<SubstanceDataset>.error(StateError('not used'));
        }),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> setRow({String source = 'bundled', int? lastCheckAt}) => db
      .into(db.datasetStates)
      .insertOnConflictUpdate(
        DatasetStatesCompanion.insert(
          id: const Value(1),
          activeVersion: '1.2.3',
          schemaVersion: '1.0.0',
          source: source,
          sha256: 'a' * 64,
          installedAt: DateTime.utc(2026, 11, 2, 8).millisecondsSinceEpoch,
          lastCheckAt: Value(lastCheckAt),
        ),
      );

  group('details', () {
    test('of the recorded bundled dataset, never checked', () async {
      await setRow();
      final details = await container().read(datasetSettingsProvider.future);
      expect(details.version, '1.2.3');
      expect(details.origin, DatasetOrigin.bundled);
      expect(details.installedAt, DateTime.utc(2026, 11, 2, 8));
      expect(details.installedAt!.isUtc, isTrue);
      expect(details.lastCheckAt, isNull);
      expect(details.recorded, isTrue);
      expect(details.fallback, isNull);
    });

    test('of a downloaded dataset checked before', () async {
      final checked = DateTime.utc(2026, 11, 30, 21, 5);
      await setRow(
        source: 'downloaded',
        lastCheckAt: checked.millisecondsSinceEpoch,
      );
      final details = await container().read(datasetSettingsProvider.future);
      expect(details.origin, DatasetOrigin.downloaded);
      expect(details.lastCheckAt, checked);
    });

    test('an unknown source is unknown, never one of the two', () {
      // The table's CHECK refuses other sources; the details still do not
      // trust it.
      final details = DatasetDetails.of(
        DatasetStateRow(
          id: 1,
          activeVersion: '1.2.3',
          schemaVersion: '1.0.0',
          source: 'mirror',
          sha256: 'a' * 64,
          installedAt: 0,
        ),
        null,
      );
      expect(details.origin, DatasetOrigin.unknown);
      expect(details.recorded, isTrue);
    });

    test('without a row, everything is unknown', () async {
      final details = await container().read(datasetSettingsProvider.future);
      expect(details.recorded, isFalse);
      expect(details.version, isNull);
      expect(details.origin, DatasetOrigin.unknown);
      expect(details.installedAt, isNull);
    });

    test('carry the notice of the start-up fallback', () async {
      await setRow();
      final details = await container(
        reason: const DatasetDowngradeException('older'),
      ).read(datasetSettingsProvider.future);
      expect(details.fallback, FallbackNotice.newerBundled);
    });

    test('a database failure is an error', () async {
      await setRow();
      final c = container();
      await db.close();
      await expectLater(
        c.read(datasetSettingsProvider.future),
        throwsA(anything),
      );
    });
  });

  group('restore', () {
    test('records the bundled dataset, deletes downloads and clears the '
        'notice', () async {
      final repo = repository();
      await repo.loadActive();
      await repo.install(
        await signedRelease(
          signer,
          encode(minimalDataset(datasetVersion: '1.0.1')),
        ),
        tag: 'dataset-v1.0.1',
      );
      expect(store.root.listSync(), hasLength(1));
      final reads = <String>[];
      final c =
          container(
              repo: repo,
              reason: const HashMismatchException('changed'),
              catalogReads: reads,
            )
            // Keep the catalog watched, so its refresh can be seen.
            ..listen(activeDatasetProvider, (_, _) {}, onError: (_, _) {});
      final before = await c.read(datasetSettingsProvider.future);
      expect(before.origin, DatasetOrigin.downloaded);
      expect(before.fallback, FallbackNotice.notVerified);

      await c.read(datasetSettingsProvider.notifier).restoreBundled();
      final after = await c.read(datasetSettingsProvider.future);

      expect(after.origin, DatasetOrigin.bundled);
      expect(after.version, '1.0.0');
      expect(after.fallback, isNull);
      expect(store.root.listSync(), isEmpty);
      await pumpEventQueue();
      expect(reads, hasLength(2), reason: 'the catalog is read again');
    });

    test(
      'a failure propagates, keeps the notice and still refreshes',
      () async {
        // The bundled dataset cannot be read: the restore fails before it
        // changes anything, whoever runs the test.
        await setRow(source: 'downloaded');
        final repo = repository(
          bytes: () => Future.error(const FileSystemException('unreadable')),
        );
        final reads = <String>[];
        final c = container(
          repo: repo,
          reason: const HashMismatchException('changed'),
          catalogReads: reads,
        )..listen(activeDatasetProvider, (_, _) {}, onError: (_, _) {});
        await c.read(datasetSettingsProvider.future);

        await expectLater(
          c.read(datasetSettingsProvider.notifier).restoreBundled(),
          throwsA(isA<FileSystemException>()),
        );
        final after = await c.read(datasetSettingsProvider.future);
        expect(after.fallback, FallbackNotice.notVerified);
        expect(after.origin, DatasetOrigin.downloaded);
        await pumpEventQueue();
        expect(reads, hasLength(2));
      },
    );
  });

  group('on the app ports', () {
    test('the repository and the reason need a ready launch on the '
        'platform ports', () async {
      final c = ProviderContainer(
        overrides: [
          initializationPortsProvider.overrideWithValue(
            FakeInitializationPorts(FakeDevice.onboarded()),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(() => c.read(datasetRepositoryProvider), throwsA(anything));
      expect(c.read(startFallbackReasonProvider), isNull);
    });
  });
}
