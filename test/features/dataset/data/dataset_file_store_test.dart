// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';

void main() {
  late Directory temp;
  late DatasetFileStore store;
  final a = 'a' * 64;
  final b = 'b' * 64;

  ReleaseFiles files(String tag) => ReleaseFiles(
    substances: utf8.encode('substances $tag'),
    signature: utf8.encode('signature $tag'),
    manifest: utf8.encode('manifest $tag'),
  );

  void expectFiles(ReleaseFiles? actual, String tag) {
    expect(actual, isNotNull);
    expect(utf8.decode(actual!.substances), 'substances $tag');
    expect(utf8.decode(actual.signature), 'signature $tag');
    expect(utf8.decode(actual.manifest), 'manifest $tag');
  }

  List<String> entries() =>
      store.root
          .listSync()
          .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
          .toList()
        ..sort();

  setUp(() {
    temp = Directory.systemTemp.createTempSync('dataset_store');
    store = DatasetFileStore(Directory('${temp.path}/dataset'));
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test('writes the three files under the hash and reads them back', () async {
    await store.write(a, files('1'));
    expectFiles(await store.read(a), '1');
    expect(entries(), [a]);
    expect(
      Directory('${store.root.path}/$a')
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toSet(),
      {'substances.json', 'substances.json.sig', 'manifest.json'},
    );
  });

  test('replaces a release with the same hash, leaving nothing else', () async {
    await store.write(a, files('1'));
    await store.write(a, files('2'));
    expectFiles(await store.read(a), '2');
    expect(entries(), [a]);
  });

  test('a missing or incomplete release reads as null', () async {
    expect(await store.read(a), isNull);
    await store.write(a, files('1'));
    File('${store.root.path}/$a/manifest.json').deleteSync();
    expect(await store.read(a), isNull);
  });

  test('a failed write leaves no temporary directory and no release', () async {
    final failing = ReleaseFiles(
      substances: utf8.encode('x'),
      signature: utf8.encode('y'),
      manifest: Uint8List(0),
    );
    // A file where the release directory must go makes the rename fail.
    await store.root.create(recursive: true);
    File('${store.root.path}/$b').writeAsStringSync('in the way');
    await expectLater(
      store.write(b, failing),
      throwsA(isA<FileSystemException>()),
    );
    expect(entries(), [b]);
    expect(File('${store.root.path}/$b').readAsStringSync(), 'in the way');
  });

  test('deletes every other release and leftover', () async {
    await store.write(a, files('1'));
    await store.write(b, files('2'));
    Directory('${store.root.path}/$a.tmp-12345678').createSync();
    await store.deleteAllExcept(b);
    expect(entries(), [b]);
    await store.deleteAllExcept(null);
    expect(entries(), isEmpty);
  });

  test('deleting from a store never written does nothing', () async {
    await store.deleteAllExcept(null);
    expect(store.root.existsSync(), isFalse);
  });

  test('refuses a name that is not a SHA-256', () async {
    for (final name in ['../x', 'A' * 64, 'a' * 63, '']) {
      await expectLater(store.read(name), throwsArgumentError);
      await expectLater(store.write(name, files('1')), throwsArgumentError);
    }
  });
}
