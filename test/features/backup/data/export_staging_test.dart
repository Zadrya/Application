// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';

/// The export's temporary files (ADR 0044) on a real directory.
void main() {
  late Directory root;
  late ExportStaging staging;
  final bytes = Uint8List.fromList([1, 2, 3]);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('export_staging_test');
    staging = ExportStaging(roots: () async => [root]);
  });
  tearDown(() => root.delete(recursive: true));

  List<String> left() => [
    for (final e in root.listSync(recursive: true))
      if (e is File) e.path.substring(root.path.length + 1),
  ];

  test('stages the bytes under the staging directory, and deletes', () async {
    final staged = await staging.stage('zadrya.zadrya', bytes);

    expect(staged.file.readAsBytesSync(), bytes);
    expect(staged.file.path, startsWith('${root.path}/export-staging/'));
    expect(staged.file.uri.pathSegments.last, 'zadrya.zadrya');

    await staged.delete();
    expect(left(), isEmpty);
    await staged.delete(); // Absent: not an error.
  });

  test('one export never deletes the file of another', () async {
    final first = await staging.stage('same.zadrya', bytes);
    final second = await staging.stage('same.zadrya', bytes);

    await first.delete();
    expect(second.file.existsSync(), isTrue);
  });

  test('the sweep deletes staging files and plugin copies only', () async {
    await staging.stage('left.json', bytes);
    for (final name in [
      'share_plus/a',
      'file_picker/uuid/b',
      'flutter_file_picker/c',
      'other/d',
    ]) {
      File('${root.path}/$name')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }

    await staging.sweep();
    expect(left(), ['other/d']);
    await staging.sweep(); // Nothing left: not an error.
  });

  test('every temporary directory is swept', () async {
    final second = Directory('${root.path}/second')..createSync();
    File('${second.path}/flutter_file_picker/c').createSync(recursive: true);
    await ExportStaging(roots: () async => [root, second]).sweep();
    expect(left(), isEmpty);
  });

  test('only the share copy goes after a failed share', () async {
    final staged = await staging.stage('kept.zadrya', bytes);
    File('${root.path}/share_plus/a').createSync(recursive: true);

    await staging.deleteShareCopies();
    expect(Directory('${root.path}/share_plus').existsSync(), isFalse);
    expect(staged.file.existsSync(), isTrue);
  });

  test('an export waits for a sweep under way', () async {
    final gate = Completer<void>();
    var calls = 0;
    final slow = ExportStaging(
      roots: () async {
        if (calls++ == 0) await gate.future;
        return [root];
      },
    );
    final sweeping = slow.sweep();
    final staging = slow.stage('new.zadrya', bytes);
    await pumpEventQueue();
    expect(left(), isEmpty);

    gate.complete();
    await sweeping;
    expect((await staging).file.existsSync(), isTrue);
  });

  test('a sweep without a temporary directory is silent', () async {
    await ExportStaging(
      roots: () async => throw const FileSystemException('none'),
    ).sweep();
  });

  group('a failed write', () {
    Future<void> expectFailure(int? code, {required bool diskFull}) async {
      final failing = ExportStaging(
        roots: () async => throw FileSystemException(
          'secret',
          '/secret',
          code == null ? null : OSError('secret', code),
        ),
      );
      await expectLater(
        failing.stage('a.zadrya', bytes),
        throwsA(
          isA<ExportStagingException>()
              .having((e) => e.diskFull, 'diskFull', diskFull)
              .having((e) => '$e', 'text', isNot(contains('secret'))),
        ),
      );
    }

    test('a full disk', () => expectFailure(28, diskFull: true));
    test('a full quota', () => expectFailure(69, diskFull: true));
    test('no permission', () => expectFailure(13, diskFull: false));
    test('no system error', () => expectFailure(null, diskFull: false));

    test('leaves nothing behind', () async {
      // A name with a missing directory fails after the directory is made.
      await expectLater(
        staging.stage('missing/a.zadrya', bytes),
        throwsA(isA<ExportStagingException>()),
      );
      expect(Directory('${root.path}/export-staging').listSync(), isEmpty);
    });
  });
}
