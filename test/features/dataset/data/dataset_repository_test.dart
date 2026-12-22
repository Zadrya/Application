// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/pinned_keys.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';

import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';
import 'controlled_store.dart';

void main() {
  final schemas = vendoredSchemas();
  final realBundled = File('assets/dataset/substances.json').readAsBytesSync();
  late AppDatabase db;
  late Directory temp;
  late ControlledStore store;
  late TestSigner signer;
  var now = DateTime.utc(2026, 11, 28, 12);

  setUpAll(() async => signer = await TestSigner.generate('current'));

  setUp(() {
    db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    temp = Directory.systemTemp.createTempSync('dataset_repository');
    store = ControlledStore(Directory('${temp.path}/dataset'));
    now = DateTime.utc(2026, 11, 28, 12);
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  DatasetRepository repository({
    Uint8List? bundled,
    List<PinnedKey>? keys,
    String appVersion = '0.1.0',
  }) => DatasetRepository(
    database: db,
    store: store,
    bundledBytes: () async => bundled ?? realBundled,
    schemas: schemas,
    pinnedKeys: keys ?? [signer.pinned],
    appVersion: SemanticVersion.parse(appVersion),
    clock: () => now,
  );

  Uint8List dataset(String version) =>
      encode(minimalDataset(datasetVersion: version));

  Future<ReleaseFiles> release(String version) =>
      signedRelease(signer, dataset(version));

  List<String> stored() => store.root.existsSync()
      ? store.root.listSync().map((e) => e.path.split('/').last).toList()
      : <String>[];

  group('a cleanup that fails never fails the operation: the row decides', () {
    test('install', () async {
      final repo = repository();
      await repo.loadActive();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      store.failCleanup = true;

      await repo.install(await release('1.0.2'), tag: 'dataset-v1.0.2');

      expect((await repo.state())!.activeVersion, '1.0.2');
      expect(stored(), hasLength(2), reason: '1.0.1 could not be deleted');

      // The next start uses the new dataset and deletes the leftover.
      store.failCleanup = false;
      final active = await repository().loadActive();
      expect('${active.loaded.dataset.datasetVersion}', '1.0.2');
      expect(stored(), [(await repo.state())!.sha256]);
    });

    test('a restore', () async {
      final repo = repository();
      await repo.loadActive();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      store.failCleanup = true;

      final restored = await repo.restoreBundled();

      expect(restored.source, DatasetSource.bundled);
      expect((await repo.state())!.source, 'bundled');
      expect(stored(), hasLength(1));

      store.failCleanup = false;
      final active = await repository().loadActive();
      expect(active.source, DatasetSource.bundled);
      expect(active.fallbackReason, isNull);
      expect(stored(), isEmpty);
    });

    test('a download set aside at start', () async {
      final repo = repository();
      await repo.loadActive();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      final other = await TestSigner.generate('other');
      store.failCleanup = true;

      final active = await repository(keys: [other.pinned]).loadActive();

      expect(active.source, DatasetSource.bundled);
      expect(active.fallbackReason, isA<SignatureMismatchException>());
      expect((await repo.state())!.source, 'bundled');

      store.failCleanup = false;
      await repository().loadActive();
      expect(stored(), isEmpty);
    });
  });

  test('whenIdle also waits for an operation queued after it', () async {
    final repo = repository();
    await repo.loadActive();
    store.holdWrite = Completer();
    final install = repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
    final idle = repo.whenIdle();
    var restored = false;
    final restore = repo.restoreBundled(whenChosen: (_) => restored = true);
    store.holdWrite!.complete();

    await idle;

    expect(restored, isTrue);
    await install;
    await restore;
  });

  group('at start', () {
    test('records the bundled dataset on the first start', () async {
      final active = await repository().loadActive();
      expect(active.source, DatasetSource.bundled);
      expect(active.fallbackReason, isNull);
      expect(active.loaded.dataset.datasetVersion.toString(), '1.0.0');
      final row = (await repository().state())!;
      expect(row.source, 'bundled');
      expect(row.activeVersion, '1.0.0');
      expect(row.schemaVersion, '1.0.0');
      expect(row.sha256, sha256Hex(realBundled));
      expect(row.installedAt, now.millisecondsSinceEpoch);
      expect(row.lastCheckAt, isNull);
    });

    test('is idempotent', () async {
      await repository().loadActive();
      final first = await repository().state();
      now = now.add(const Duration(days: 1));
      await repository().loadActive();
      expect(await repository().state(), first);
    });

    test('records a new bundled dataset after an app update', () async {
      await repository().loadActive();
      now = now.add(const Duration(days: 1));
      await repository(bundled: dataset('1.1.0')).loadActive();
      final row = (await repository().state())!;
      expect(row.activeVersion, '1.1.0');
      expect(row.installedAt, now.millisecondsSinceEpoch);
    });

    test('a valid download wins', () async {
      final repo = repository();
      await repo.loadActive();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      final active = await repository().loadActive();
      expect(active.source, DatasetSource.downloaded);
      expect(active.fallbackReason, isNull);
      expect(active.loaded.dataset.datasetVersion.toString(), '1.0.1');
      expect(active.loaded.verifiedBy, signer.pinned);
    });

    Future<void> installThen(void Function(String sha) damage) async {
      final repo = repository();
      await repo.loadActive();
      final installed = await repo.install(
        await release('1.0.1'),
        tag: 'dataset-v1.0.1',
      );
      damage(installed.loaded.sha256);
    }

    Future<void> expectFallback<T extends DatasetRejectedException>({
      DatasetRepository? repo,
    }) async {
      final active = await (repo ?? repository()).loadActive();
      expect(active.source, DatasetSource.bundled);
      expect(active.fallbackReason, isA<T>());
      expect(active.loaded.dataset.datasetVersion.toString(), '1.0.0');
      final row = (await repository().state())!;
      expect(row.source, 'bundled');
      expect(row.sha256, sha256Hex(realBundled));
      expect(stored(), isEmpty);
    }

    test('a corrupt download falls back to the bundled dataset', () async {
      await installThen((sha) {
        final file = File('${store.root.path}/$sha/substances.json');
        final bytes = file.readAsBytesSync()..[5] ^= 0x01;
        file.writeAsBytesSync(bytes);
      });
      await expectFallback<HashMismatchException>();
    });

    test('a download whose signature changed falls back', () async {
      await installThen((sha) {
        File('${store.root.path}/$sha/substances.json.sig')
            .writeAsStringSync('${'A' * 86}==\n');
      });
      await expectFallback<SignatureMismatchException>();
    });

    test('a download whose manifest changed falls back', () async {
      await installThen((sha) {
        File('${store.root.path}/$sha/manifest.json').writeAsStringSync('{');
      });
      await expectFallback<ManifestFormatException>();
    });

    test('a missing download falls back', () async {
      await installThen((sha) {
        Directory('${store.root.path}/$sha').deleteSync(recursive: true);
      });
      await expectFallback<StoredDatasetMissingException>();
    });

    for (final field in ['minAppVersion', 'datasetVersion']) {
      test('a stored manifest with an oversized $field falls back', () async {
        await installThen((sha) {
          final file = File('${store.root.path}/$sha/manifest.json');
          final manifest = jsonDecode(file.readAsStringSync()) as Map;
          manifest[field] = '0.1.99999999999999999';
          file.writeAsStringSync(jsonEncode(manifest));
        });
        await expectFallback<ManifestFormatException>();
      });
    }

    test(
      'a row that names no valid hash falls back, untyped failures too',
      () async {
        await installThen((_) {});
        await db.customStatement('PRAGMA ignore_check_constraints = ON');
        await db.customStatement(
          "UPDATE dataset_state SET sha256 = '../outside'",
        );
        await db.customStatement('PRAGMA ignore_check_constraints = OFF');
        await expectFallback<StoredDatasetUnreadableException>();
      },
    );

    test('a download signed by a key no longer pinned falls back', () async {
      await installThen((_) {});
      final next = await TestSigner.generate('next');
      await expectFallback<SignatureMismatchException>(
        repo: repository(keys: [next.pinned]),
      );
    });

    test('a download older than a newer bundled dataset falls back', () async {
      await installThen((_) {});
      final active = await repository(bundled: dataset('2.0.0')).loadActive();
      expect(active.source, DatasetSource.bundled);
      expect(active.fallbackReason, isA<DatasetDowngradeException>());
      expect((await repository().state())!.activeVersion, '2.0.0');
    });

    test('a bundled dataset that fails is an error, not a fallback', () async {
      await expectLater(
        repository(bundled: encode({'schemaVersion': '1.0.0'})).loadActive(),
        throwsA(isA<SchemaViolationException>()),
      );
      expect(await repository().state(), isNull);
    });
  });

  group('install', () {
    test('writes the release, then records it', () async {
      final repo = repository();
      await repo.loadActive();
      now = now.add(const Duration(hours: 1));
      final installed = await repo.install(
        await release('1.0.1'),
        tag: 'dataset-v1.0.1',
      );
      final row = (await repo.state())!;
      expect(row.source, 'downloaded');
      expect(row.activeVersion, '1.0.1');
      expect(row.sha256, installed.loaded.sha256);
      expect(row.installedAt, now.millisecondsSinceEpoch);
      expect(stored(), [installed.loaded.sha256]);
    });

    test('a second release replaces the first on disk', () async {
      final repo = repository();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      final second = await repo.install(
        await release('1.0.2'),
        tag: 'dataset-v1.0.2',
      );
      expect(stored(), [second.loaded.sha256]);
    });

    Future<void> expectRefused<T extends Exception>(
      Future<Object?> Function(DatasetRepository repo) action, {
      DatasetRepository? repo,
    }) async {
      final r = repo ?? repository();
      await r.loadActive();
      final before = await r.state();
      await expectLater(action(r), throwsA(isA<T>()));
      expect(await r.state(), before);
      expect(stored(), isEmpty);
    }

    test('refuses a release not signed by a production key', () async {
      await expectRefused<SignatureMismatchException>(
        repo: repository(keys: productionPinnedKeys),
        (repo) async =>
            await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1'),
      );
    });

    test('refuses an invalid signature and leaves everything', () async {
      final other = await TestSigner.generate('other');
      await expectRefused<SignatureMismatchException>(
        (repo) async => await repo.install(
          await signedRelease(other, dataset('1.0.1')),
          tag: 'dataset-v1.0.1',
        ),
      );
    });

    test('refuses a release older than the active one', () async {
      final repo = repository();
      await repo.install(await release('1.0.2'), tag: 'dataset-v1.0.2');
      final before = await repo.state();
      await expectLater(
        repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1'),
        throwsA(isA<DatasetDowngradeException>()),
      );
      expect(await repo.state(), before);
      expect(stored(), [before!.sha256]);
    });

    test('refuses a release older than the bundled one', () async {
      await expectRefused<DatasetDowngradeException>(
        (repo) async =>
            await repo.install(await release('0.9.0'), tag: 'dataset-v0.9.0'),
      );
    });

    test('refuses a too-new minimum app version', () async {
      await expectRefused<AppTooOldException>(
        (repo) async => await repo.install(
          await signedRelease(signer, dataset('1.0.1'), minAppVersion: '9.0.0'),
          tag: 'dataset-v1.0.1',
        ),
      );
    });

    test('refuses a tag that names another version', () async {
      await expectRefused<ReleaseTagMismatchException>(
        (repo) async =>
            await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.2'),
      );
    });

    test('keeps the last check time', () async {
      final repo = repository();
      await repo.loadActive();
      await db
          .update(db.datasetStates)
          .write(const DatasetStatesCompanion(lastCheckAt: Value(42)));
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      expect((await repo.state())!.lastCheckAt, 42);
      await repo.restoreBundled();
      expect((await repo.state())!.lastCheckAt, 42);
    });
  });

  group('restoreBundled', () {
    test('makes the bundled dataset active and deletes downloads', () async {
      final repo = repository();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      final active = await repo.restoreBundled();
      expect(active.source, DatasetSource.bundled);
      final row = (await repo.state())!;
      expect(row.source, 'bundled');
      expect(row.activeVersion, '1.0.0');
      expect(stored(), isEmpty);
      expect((await repository().loadActive()).source, DatasetSource.bundled);
    });

    test('allows an older release to be installed afterwards', () async {
      final repo = repository();
      await repo.install(await release('1.0.2'), tag: 'dataset-v1.0.2');
      await repo.restoreBundled();
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      expect((await repo.state())!.activeVersion, '1.0.1');
    });
  });

  group('update checks', () {
    test('recordCheck writes only the time of the check', () async {
      final repo = repository();
      await repo.loadActive();
      final before = (await repo.state())!;
      final at = DateTime.utc(2026, 12, 12, 9, 30);
      await repo.recordCheck(at.toLocal());
      final after = (await repo.state())!;
      expect(after.lastCheckAt, at.millisecondsSinceEpoch);
      expect(after.copyWith(lastCheckAt: Value(before.lastCheckAt)), before);
    });

    test('recordCheck waits for a running operation, which would write the '
        'earlier time back', () async {
      final repo = repository();
      await repo.loadActive();
      final files = await release('1.0.1');
      store.holdWrite = Completer();
      final install = repo.install(files, tag: 'dataset-v1.0.1');
      // The install has read the row, with no check in it.
      while (store.writesAsked == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final recorded = repo.recordCheck(now);
      // Time enough for a check that did not wait to write its time.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      store.holdWrite!.complete();
      await install;
      await recorded;

      final row = (await repo.state())!;
      expect(row.activeVersion, '1.0.1');
      expect(row.lastCheckAt, now.millisecondsSinceEpoch);
    });

    test('recordCheck refuses when no row exists', () async {
      await expectLater(
        repository().recordCheck(now),
        throwsA(isA<StateError>()),
      );
      expect(await repository().state(), isNull);
    });

    test('the time of the check survives an install and a restore', () async {
      final repo = repository();
      await repo.loadActive();
      await repo.recordCheck(now);
      await repo.install(await release('1.0.1'), tag: 'dataset-v1.0.1');
      expect((await repo.state())!.lastCheckAt, now.millisecondsSinceEpoch);
      await repo.restoreBundled();
      expect((await repo.state())!.lastCheckAt, now.millisecondsSinceEpoch);
    });

    test('precheck reads a manifest with the version of this app', () async {
      final files = await signedRelease(
        signer,
        dataset('1.0.1'),
        minAppVersion: '0.2.0',
      );
      expect(
        () => repository().precheck(
          files.manifest,
          release: const SemanticVersion(1, 0, 1),
        ),
        throwsA(isA<AppTooOldException>()),
      );
      final manifest = repository(appVersion: '0.2.0')
          .precheck(files.manifest, release: const SemanticVersion(1, 0, 1));
      expect(manifest.datasetVersion, const SemanticVersion(1, 0, 1));
    });
  });
}
