// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/features/onboarding/data/data_wiper.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/onboarding/domain/initialization_failure.dart';

import '../../../core/security/fake_key_store.dart';

/// Root ignores file permissions, so the tests that rely on them say why
/// they are skipped.
final Object asRoot =
    (Process.runSync('id', ['-u']).stdout as String).trim() == '0'
    ? 'root ignores file permissions'
    : false;

void main() {
  late Directory temp;
  late AppDirectories dirs;
  late Directory cache;
  late Directory scratch;
  late FakeKeyStore store;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zadrya_wipe_');
    dirs = AppDirectories(
      database: Directory('${temp.path}/support/database'),
      dataset: Directory('${temp.path}/support/dataset'),
    );
    cache = Directory('${temp.path}/cache')..createSync();
    scratch = Directory('${temp.path}/tmp')..createSync();
    store = FakeKeyStore(key: DatabaseKey.generate());
  });

  tearDown(() => temp.deleteSync(recursive: true));

  DataWiper wiper({
    Future<List<Directory>> Function()? scratchDirectories,
    void Function(FileSystemEntity entity)? deleteEntity,
  }) => DataWiper(
    keys: DatabaseKeyManager(store),
    directories: () async => dirs,
    scratchDirectories: scratchDirectories ?? () async => [cache, scratch],
    deleteEntity: deleteEntity,
  );

  /// A device after a normal life: the database and its side files, the
  /// onboarding marker if [onboardingPending], a downloaded dataset, another
  /// file in Application Support, an export left in the cache and a picker
  /// copy in the temporary directory.
  void populate({bool onboardingPending = false}) {
    dirs.database.createSync(recursive: true);
    for (final file in [dirs.databaseFile, ...dirs.databaseSideFiles]) {
      file.writeAsStringSync('journal');
    }
    if (onboardingPending) dirs.onboardingMarker.writeAsBytesSync(const []);
    File('${dirs.dataset.path}/abc/substances.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');
    File('${dirs.support.path}/plugin.state').writeAsStringSync('x');
    File('${cache.path}/export/journal.zadrya')
      ..createSync(recursive: true)
      ..writeAsStringSync('export');
    File('${scratch.path}/file_picker/backup.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');
  }

  /// Every file left under the temporary root, relative to it.
  List<String> filesLeft() => [
    for (final entity in temp.listSync(recursive: true))
      if (entity is File) entity.path.substring(temp.path.length + 1),
  ]..sort();

  test('a full wipe leaves only the empty directories it keeps', () async {
    populate(onboardingPending: true);
    final wipe = wiper();

    expect(await wipe.isWipePending(), isFalse);
    await wipe.markWipePending();
    expect(await wipe.isWipePending(), isTrue);
    await wipe.deleteKey();
    expect(store.storedKey, isNull);
    await wipe.deletePrivateFiles();
    expect(filesLeft(), [
      'support/database/onboarding-pending',
      'support/database/wipe-pending',
    ]);
    await wipe.clearWipeMarkers();

    expect(filesLeft(), isEmpty);
    expect(dirs.database.existsSync(), isTrue);
    expect(cache.existsSync() && scratch.existsSync(), isTrue);
    expect(dirs.dataset.existsSync(), isFalse);
    expect(await wipe.isWipePending(), isFalse);
  });

  test('every operation can run again after it succeeded', () async {
    populate();
    final wipe = wiper();

    for (var i = 0; i < 2; i++) {
      await wipe.markWipePending();
      await wipe.deleteKey();
      await wipe.deletePrivateFiles();
    }
    await wipe.clearWipeMarkers();
    await wipe.clearWipeMarkers();
    await wipe.abandonWipe();

    expect(filesLeft(), isEmpty);
  });

  test('the marker is written even when the database directory is '
      'missing', () async {
    await wiper().markWipePending();

    expect(dirs.wipeMarker.existsSync(), isTrue);
    expect(dirs.wipeMarker.readAsStringSync(), pendingWipeMarker);
  });

  test('a link is deleted, never followed', () async {
    populate();
    final outside = Directory('${temp.path}/outside')..createSync();
    File('${outside.path}/kept').writeAsStringSync('x');
    Link('${dirs.support.path}/link').createSync(outside.path);
    Link('${cache.path}/link').createSync(outside.path);
    final wipe = wiper();

    await wipe.markWipePending();
    await wipe.deleteKey();
    await wipe.deletePrivateFiles();

    expect(File('${outside.path}/kept').existsSync(), isTrue);
    expect(Link('${dirs.support.path}/link').existsSync(), isFalse);
    expect(Link('${cache.path}/link').existsSync(), isFalse);
  });

  test('a scratch directory that holds Application Support keeps the '
      'markers', () async {
    populate(onboardingPending: true);
    final wipe = wiper(scratchDirectories: () async => [temp]);

    await wipe.markWipePending();
    await wipe.deleteKey();
    await wipe.deletePrivateFiles();

    expect(filesLeft(), [
      'support/database/onboarding-pending',
      'support/database/wipe-pending',
    ]);
  });

  test('a missing scratch directory is skipped', () async {
    populate();
    final wipe = wiper(
      scratchDirectories: () async => [Directory('${temp.path}/none')],
    );

    await wipe.markWipePending();
    await wipe.deleteKey();
    await wipe.deletePrivateFiles();

    expect(dirs.databaseFile.existsSync(), isFalse);
  });

  group('the wipe marker (ADR 0043)', () {
    setUp(() => dirs.database.createSync(recursive: true));

    test('that is not exactly pending authorizes nothing, and is only '
        'removed', () async {
      for (final content in ['', 'pend', retiredWipeMarker, 'retding']) {
        dirs.wipeMarker.writeAsStringSync(content);
        final wipe = wiper();

        expect(await wipe.isWipePending(), isFalse, reason: content);
        await expectLater(wipe.deleteKey(), throwsStateError);
        await wipe.discardRetiredMarker();
        expect(dirs.wipeMarker.existsSync(), isFalse, reason: content);
      }
      expect(store.storedKey, isNotNull);
    });

    test('is written over whatever an earlier one left', () async {
      for (final content in ['', retiredWipeMarker, 'something longer']) {
        dirs.wipeMarker.writeAsStringSync(content);

        await wiper().markWipePending();

        expect(dirs.wipeMarker.readAsStringSync(), pendingWipeMarker);
      }
    });

    test('is retired before it is removed, by both ends of a wipe, and a '
        'removal that fails then changes nothing', () async {
      final wipe = wiper(
        deleteEntity: (entity) =>
            throw FileSystemException('read-only', entity.path),
      );

      await wipe.markWipePending();
      await wipe.abandonWipe();
      expect(dirs.wipeMarker.readAsStringSync(), retiredWipeMarker);

      await store.delete();
      await wipe.markWipePending();
      await wipe.clearWipeMarkers();
      expect(dirs.wipeMarker.readAsStringSync(), retiredWipeMarker);
    });

    test(
      'that cannot be retired stays pending, and is not removed',
      skip: asRoot,
      () async {
        final wipe = wiper();
        await wipe.markWipePending();
        Process.runSync('chmod', ['444', dirs.wipeMarker.path]);

        await expectLater(wipe.abandonWipe(), throwsA(isA<StorageFailed>()));
        await store.delete();
        await expectLater(
          wipe.clearWipeMarkers(),
          throwsA(isA<StorageFailed>()),
        );
        expect(dirs.wipeMarker.readAsStringSync(), pendingWipeMarker);
      },
    );

    test('that was created but never written is abandoned without a '
        'write', () async {
      dirs.wipeMarker.writeAsBytesSync(const []);
      Process.runSync('chmod', ['444', dirs.wipeMarker.path]);

      await wiper().abandonWipe();

      expect(dirs.wipeMarker.existsSync(), isFalse);
    });

    test('that is pending is never discarded', () async {
      final wipe = wiper();
      await wipe.markWipePending();

      await expectLater(wipe.discardRetiredMarker(), throwsStateError);
      expect(dirs.wipeMarker.existsSync(), isTrue);
    });

    test(
      'that cannot be checked is a storage failure, never "no wipe '
      'pending"',
      skip: asRoot,
      () async {
        final wipe = wiper();
        await wipe.markWipePending();
        for (final locked in [dirs.wipeMarker.path, dirs.database.path]) {
          Process.runSync('chmod', ['000', locked]);
          await expectLater(
            wipe.isWipePending(),
            throwsA(isA<StorageFailed>()),
          );
          Process.runSync('chmod', ['755', locked]);
        }
        expect(await wipe.isWipePending(), isTrue);
      },
    );
  });

  group('the last guards', () {
    test('no key is deleted without the marker', () async {
      await expectLater(wiper().deleteKey(), throwsStateError);
      expect(store.storedKey, isNotNull);
    });

    test('no file is deleted without the marker', () async {
      populate();
      await store.delete();

      await expectLater(wiper().deletePrivateFiles(), throwsStateError);
      expect(dirs.databaseFile.existsSync(), isTrue);
    });

    test('no file is deleted while a key is stored', () async {
      populate();
      final wipe = wiper();
      await wipe.markWipePending();

      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      store.malformed = true;
      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      expect(dirs.databaseFile.existsSync(), isTrue);
    });

    test('no file is deleted when the key store cannot be read', () async {
      populate();
      final wipe = wiper();
      await wipe.markWipePending();
      store.fault = FakeKeyStoreFault.failRead;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<KeyStoreUnavailable>()),
      );
      expect(dirs.databaseFile.existsSync(), isTrue);
    });

    test('the markers stay while a key is stored or the database '
        'exists', () async {
      populate(onboardingPending: true);
      final wipe = wiper();
      await wipe.markWipePending();

      await expectLater(wipe.clearWipeMarkers(), throwsStateError);
      await store.delete();
      await expectLater(wipe.clearWipeMarkers(), throwsStateError);
      expect(dirs.wipeMarker.existsSync(), isTrue);
      expect(dirs.onboardingMarker.existsSync(), isTrue);
    });
  });

  group('failures are typed', () {
    test('a key store that cannot delete', () async {
      final wipe = wiper();
      await wipe.markWipePending();
      store.fault = FakeKeyStoreFault.failDelete;

      await expectLater(wipe.deleteKey(), throwsA(isA<KeyStoreUnavailable>()));
      expect(store.storedKey, isNotNull);
    });

    test('scratch directories that cannot be found', () async {
      populate();
      final wipe = wiper(
        scratchDirectories: () async =>
            throw const FileSystemException('no cache'),
      );
      await wipe.markWipePending();
      await wipe.deleteKey();

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<StorageFailed>()),
      );
      expect(dirs.wipeMarker.existsSync(), isTrue);
    });

    test('a marker that cannot be written', () async {
      // A file where the database directory should be.
      dirs.support.createSync(recursive: true);
      File(dirs.database.path).writeAsStringSync('x');

      await expectLater(
        wiper().markWipePending(),
        throwsA(isA<StorageFailed>()),
      );
    });

    test('files that cannot be deleted', skip: asRoot, () async {
      populate();
      final wipe = wiper();
      await wipe.markWipePending();
      await wipe.deleteKey();
      final locked = Directory('${cache.path}/locked')..createSync();
      File('${locked.path}/inside').writeAsStringSync('x');
      Process.runSync('chmod', ['555', locked.path]);
      addTearDown(() => Process.runSync('chmod', ['755', locked.path]));

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<StorageFailed>()),
      );
      expect(dirs.wipeMarker.existsSync(), isTrue);
    });

    test('an onboarding marker that cannot be removed, which keeps the wipe '
        'pending', () async {
      final wipe = wiper();
      await wipe.markWipePending();
      dirs.onboardingMarker.writeAsBytesSync(const []);
      await store.delete();
      Process.runSync('chmod', ['555', dirs.database.path]);
      addTearDown(() => Process.runSync('chmod', ['755', dirs.database.path]));

      await expectLater(wipe.clearWipeMarkers(), throwsA(isA<StorageFailed>()));
      expect(dirs.wipeMarker.readAsStringSync(), pendingWipeMarker);
    }, skip: asRoot);
  });

  test('abandoning removes the wipe marker alone', () async {
    populate(onboardingPending: true);
    final wipe = wiper();
    await wipe.markWipePending();

    await wipe.abandonWipe();

    expect(dirs.wipeMarker.existsSync(), isFalse);
    expect(dirs.onboardingMarker.existsSync(), isTrue);
    expect(dirs.databaseFile.existsSync(), isTrue);
  });
}
