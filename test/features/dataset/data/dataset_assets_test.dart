// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';

import '../domain/release_builder.dart';
import '../domain/signing_helpers.dart';

/// Serves the files of the working tree under their asset keys.
final class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Directory temp;

  setUp(() {
    db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    temp = Directory.systemTemp.createTempSync('dataset_assets');
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  test('every asset the code names is declared in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final asset in [
      bundledDatasetAsset,
      substancesSchemaAsset,
      manifestSchemaAsset,
    ]) {
      expect(pubspec, contains('    - $asset\n'));
    }
  });

  test('the bundled assets load through the asset bundle', () async {
    final bytes = await loadAssetBytes(_DiskBundle(), bundledDatasetAsset);
    expect(bytes, File(bundledDatasetAsset).readAsBytesSync());
  });

  test('the production repository starts on the bundled dataset', () async {
    final repo = await createDatasetRepository(
      db,
      bundle: _DiskBundle(),
      directory: () async => temp,
    );
    final active = await repo.loadActive();
    expect(active.source, DatasetSource.bundled);
    expect(
      (await repo.state())!.sha256,
      sha256Hex(File(bundledDatasetAsset).readAsBytesSync()),
    );
  });

  test(
    'the production repository refuses a download it cannot verify',
    () async {
      final repo = await createDatasetRepository(
        db,
        bundle: _DiskBundle(),
        directory: () async => temp,
      );
      final signer = await TestSigner.generate('unpinned');
      final files = await signedRelease(
        signer,
        encode(minimalDataset(datasetVersion: '1.0.1')),
      );
      await expectLater(
        repo.install(files, tag: 'dataset-v1.0.1'),
        throwsA(isA<SignatureMismatchException>()),
      );
      expect(temp.listSync(), isEmpty);
    },
  );

  test('the asset bundle serves bytes with an offset correctly', () async {
    final bundle = _OffsetBundle(Uint8List.fromList([9, 1, 2, 3]));
    expect(await loadAssetBytes(bundle, 'x'), [1, 2, 3]);
  });
}

final class _OffsetBundle extends CachingAssetBundle {
  new(this._bytes);

  final Uint8List _bytes;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(_bytes, 1);
}
