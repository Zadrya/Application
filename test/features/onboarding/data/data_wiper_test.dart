// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/scratch_files.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/features/onboarding/data/data_wiper.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/onboarding/domain/initialization_failure.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../../core/security/fake_key_store.dart';
import '../../surfaces/data/fake_live_display.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../fake_initialization_ports.dart';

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
  late FakeLostPickData lostPick;
  late FakeLocalNotifications notifications;
  late FakeSurfaceStore surfaces;
  late FakeAppIconSwitcher appIcon;
  late FakeLiveDisplay liveDisplay;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zadrya_wipe_');
    dirs = AppDirectories(
      database: Directory('${temp.path}/support/database'),
      dataset: Directory('${temp.path}/support/dataset'),
    );
    cache = Directory('${temp.path}/cache')..createSync();
    scratch = Directory('${temp.path}/tmp')..createSync();
    store = FakeKeyStore(key: DatabaseKey.generate());
    lostPick = FakeLostPickData();
    notifications = FakeLocalNotifications();
    surfaces = FakeSurfaceStore();
    appIcon = FakeAppIconSwitcher();
    liveDisplay = FakeLiveDisplay();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  DataWiper wiper({
    Future<List<Directory>> Function()? scratchDirectories,
    void Function(FileSystemEntity entity)? deleteEntity,
  }) => DataWiper(
    keys: DatabaseKeyManager(store),
    directories: () async => dirs,
    lostPick: lostPick,
    notifications: notifications,
    surfaces: surfaces,
    appIcon: appIcon,
    liveDisplay: liveDisplay,
    lostPickTimeout: const Duration(milliseconds: 20),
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
    lostPick.stored = true;
    final wipe = wiper();

    expect(await wipe.isWipePending(), isFalse);
    await wipe.markWipePending();
    expect(await wipe.isWipePending(), isTrue);
    await wipe.deleteKey();
    expect(store.storedKey, isNull);
    await wipe.deletePrivateFiles();
    expect(lostPick.stored, isFalse);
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

  group('the icon', () {
    test('goes back to the main one', () async {
      appIcon.icon = AppIcon.gold;
      expect(await wiper().resetAppIcon(), isTrue);
      expect(appIcon.icon, AppIcon.main);
      expect(appIcon.chosen, [AppIcon.main]);
    });

    test('is not changed when it is the main one or has no other', () async {
      for (final icon in [AppIcon.main, null]) {
        appIcon.icon = icon;
        expect(await wiper().resetAppIcon(), isTrue);
      }
      expect(appIcon.chosen, isEmpty);
    });

    test('that the system does not change back is told', () async {
      appIcon
        ..icon = AppIcon.gold
        ..refuses = true;
      expect(await wiper().resetAppIcon(), isFalse);
      appIcon
        ..refuses = false
        ..ignores = true;
      expect(await wiper().resetAppIcon(), isFalse);
    });

    test('that the system does not name is changed, and told', () async {
      appIcon
        ..icon = AppIcon.gold
        ..readFails = true;
      expect(await wiper().resetAppIcon(), isFalse);
      expect(appIcon.icon, AppIcon.main);
    });

    test('is judged by what the system reports when it never answers the '
        'change', () async {
      appIcon
        ..icon = AppIcon.gold
        ..neverAnswers = true;
      expect(await wiper().resetAppIcon(), isTrue);

      appIcon
        ..icon = AppIcon.gold
        ..choosing = Completer();
      expect(await wiper().resetAppIcon(), isFalse);
    });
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

    test('that was never written in full is removed without a '
        'write', () async {
      for (final content in ['', 'pend']) {
        for (final end in <Future<void> Function(DataWiper)>[
          (wipe) => wipe.abandonWipe(),
          (wipe) => wipe.discardRetiredMarker(),
        ]) {
          dirs.wipeMarker.writeAsStringSync(content);
          Process.runSync('chmod', ['444', dirs.wipeMarker.path]);

          await end(wiper());

          expect(dirs.wipeMarker.existsSync(), isFalse, reason: content);
        }
      }
    });

    test('that may once have been pending is retired again, durably, before '
        'it is removed', () async {
      // The retirement may be only in memory: a kill before its sync, then a
      // power loss, would bring the pending content back.
      for (final content in [retiredWipeMarker, 'retding', 'something else']) {
        for (final end in <Future<void> Function(DataWiper)>[
          (wipe) => wipe.discardRetiredMarker(),
          (wipe) => wipe.abandonWipe(),
        ]) {
          dirs.wipeMarker.writeAsStringSync(content);
          String? removed;
          final wipe = wiper(
            deleteEntity: (entity) {
              removed = (entity as File).readAsStringSync();
              entity.deleteSync();
            },
          );

          await end(wipe);

          expect(removed, retiredWipeMarker, reason: content);
          expect(dirs.wipeMarker.existsSync(), isFalse, reason: content);
        }
      }
    });

    test('that cannot be retired again is not removed', skip: asRoot, () async {
      dirs.wipeMarker.writeAsStringSync(retiredWipeMarker);
      Process.runSync('chmod', ['444', dirs.wipeMarker.path]);
      final wipe = wiper();

      for (final end in [wipe.discardRetiredMarker, wipe.abandonWipe]) {
        await expectLater(end(), throwsA(isA<StorageFailed>()));
        expect(dirs.wipeMarker.readAsStringSync(), retiredWipeMarker);
      }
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

  group('a file that cannot be deleted (ADR 0043)', () {
    /// Makes everything in [directory] undeletable until the test ends.
    void lock(Directory directory) {
      Process.runSync('chmod', ['555', directory.path]);
      addTearDown(() => Process.runSync('chmod', ['755', directory.path]));
    }

    /// Populates the device and runs the wipe up to its files.
    Future<DataWiper> ready({
      void Function(FileSystemEntity entity)? deleteEntity,
    }) async {
      populate();
      final wipe = wiper(deleteEntity: deleteEntity);
      await wipe.markWipePending();
      await wipe.deleteKey();
      return wipe;
    }

    test('in Application Support protects nothing else, not even inside its '
        'own directory, and leaves the wipe unfinished', () async {
      final wipe = await ready();
      final locked = Directory('${dirs.support.path}/plugin/locked');
      File('${locked.path}/stuck')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      for (final name in ['a', 'z']) {
        File('${locked.parent.path}/$name').writeAsStringSync('x');
      }
      lock(locked);

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<StorageFailed>()),
      );
      expect(filesLeft(), [
        'support/database/wipe-pending',
        'support/plugin/locked/stuck',
      ]);
    }, skip: asRoot);

    test('in database/ does not keep the database', () async {
      final side = dirs.databaseSideFiles.first;
      final wipe = await ready(
        deleteEntity: (entity) => entity.path == side.path
            ? throw FileSystemException('busy', entity.path)
            : entity.deleteSync(recursive: true),
      );

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(
          isA<StorageFailed>().having((f) => '$f', 'text', contains('busy')),
        ),
      );
      expect(
        filesLeft(),
        [
          side.path.substring(temp.path.length + 1),
          'support/database/wipe-pending',
        ]..sort(),
      );
    });

    for (final name in journalCopyNames) {
      test('in $name, which can hold a copy of the journal, leaves the wipe '
          'unfinished', () async {
        final wipe = await ready();
        for (final parent in [cache, scratch]) {
          final copy = Directory('${parent.path}/$name')
            ..createSync(recursive: true);
          File('${copy.path}/stuck').writeAsStringSync('x');
          Process.runSync('chmod', ['555', copy.path]);

          await expectLater(
            wipe.deletePrivateFiles(),
            throwsA(isA<StorageFailed>()),
            reason: copy.path,
          );
          Process.runSync('chmod', ['755', copy.path]);
          await wipe.deletePrivateFiles();
          expect(copy.existsSync(), isFalse);
        }
      }, skip: asRoot);
    }

    test('and is unknown, in a scratch directory, is tried and does not '
        'block the wipe', () async {
      final wipe = await ready();
      final unknown = Directory('${cache.path}/unknown')..createSync();
      File('${unknown.path}/stuck').writeAsStringSync('x');
      lock(unknown);

      await wipe.deletePrivateFiles();
      await wipe.clearWipeMarkers();

      expect(filesLeft(), ['cache/unknown/stuck']);
    }, skip: asRoot);

    test('because another process deleted it first is gone, not a '
        'failure', () async {
      final wipe = await ready(
        deleteEntity: (entity) => entity
          ..deleteSync(recursive: true)
          ..deleteSync(recursive: true),
      );

      await wipe.deletePrivateFiles();

      expect(filesLeft(), ['support/database/wipe-pending']);
    });
  });

  group('what the picker keeps about a lost pick (ADR 0043)', () {
    /// Populates the device and runs the wipe up to its files.
    Future<DataWiper> ready() async {
      populate();
      lostPick.stored = true;
      final wipe = wiper();
      await wipe.markWipePending();
      await wipe.deleteKey();
      return wipe;
    }

    test('that cannot be deleted protects no file, and leaves the wipe '
        'unfinished until it can', () async {
      final wipe = await ready();
      lostPick.fails = true;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<StorageFailed>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);

      lostPick.fails = false;
      await wipe.deletePrivateFiles();
      expect(lostPick.stored, isFalse);
    });

    test('while its file is still copied is work still running: the files go, '
        'and the copy is deleted once it has ended', () async {
      final wipe = await ready();
      lostPick.copying = Completer<void>();

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<WorkStillRunning>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);

      File('${cache.path}/file_picker/late.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');
      lostPick.copying!.complete();
      await wipe.deletePrivateFiles();
      expect(filesLeft(), ['support/database/wipe-pending']);
      expect(lostPick.stored, isFalse);
    });

    test('goes before the files, so a copy that ended meanwhile is deleted '
        'too', () async {
      final wipe = await ready();
      lostPick.onClear = () => File('${cache.path}/file_picker/late.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');

      await wipe.deletePrivateFiles();

      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('is not touched while a key is stored or without the '
        'marker', () async {
      lostPick.stored = true;
      final wipe = wiper();

      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      await wipe.markWipePending();
      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      expect(lostPick.stored, isTrue);
    });
  });

  group('the notifications (ADR 0055)', () {
    const notification = LocalNotification(
      id: 1,
      title: 'Reminder',
      body: 'Caffeine',
      channelName: 'Reminders',
    );

    /// Populates the device, with one notification pending and one shown, and
    /// runs the wipe up to its files.
    Future<DataWiper> ready() async {
      populate();
      notifications.pending[1] = (notification, DateTime.utc(2027));
      notifications.shown[2] = notification;
      final wipe = wiper();
      await wipe.markWipePending();
      await wipe.deleteKey();
      return wipe;
    }

    test('are cancelled, pending and shown', () async {
      await (await ready()).deletePrivateFiles();

      expect(notifications.texts, isEmpty);
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('that cannot be cancelled protect no file, and leave the wipe '
        'unfinished until they can', () async {
      final wipe = await ready();
      notifications.failing.add('cancelAll');
      lostPick.stored = true;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<StorageFailed>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);
      expect(lostPick.stored, isFalse);

      notifications.failing.clear();
      await wipe.deletePrivateFiles();
      expect(notifications.texts, isEmpty);
    });

    test('that never answer do not hold the wipe for ever', () async {
      final wipe = await ready();
      notifications.onCall = (_) => Completer<void>().future;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<WorkStillRunning>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('whose cancelling was given up may still be cancelled', () async {
      final wipe = await ready();
      notifications.onCall = (_) =>
          throw LocalNotificationsUnanswered(Completer<bool>().future);

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<WorkStillRunning>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('are not touched while a key is stored', () async {
      final wipe = wiper();
      await wipe.markWipePending();
      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      expect(notifications.calls, isEmpty);
    });
  });

  group('the file of the widgets (ADR 0057)', () {
    /// Populates the device, with that file too, and runs the wipe up to its
    /// files.
    Future<DataWiper> ready() async {
      populate();
      surfaces.stored = const NothingActive();
      final wipe = wiper();
      await wipe.markWipePending();
      await wipe.deleteKey();
      return wipe;
    }

    test('is deleted', () async {
      expect(await (await ready()).deletePrivateFiles(), WidgetRemains.none);

      expect(surfaces.stored, isNull);
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('that cannot be deleted protects nothing else, and leaves the wipe '
        'unfinished until it can', () async {
      final wipe = await ready();
      surfaces.failing['delete'] = SurfaceStoreFailure.deleteFailed;
      lostPick.stored = true;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<StorageFailed>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);
      expect(lostPick.stored, isFalse);
      expect(notifications.calls, ['cancelAll']);
      expect(notifications.wiped, isTrue);

      surfaces.failing.clear();
      await wipe.deletePrivateFiles();
      expect(surfaces.stored, isNull);
    });

    test('whose deletion never ends does not hold the wipe for ever', () async {
      final wipe = await ready();
      surfaces.onCall = (_) => Completer<void>().future;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<WorkStillRunning>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('without a container asks for a new process, and its record is '
        'kept', () async {
      final wipe = await ready();
      dirs.surfaceRecord.writeAsStringSync('may exist');
      surfaces.failing['delete'] = SurfaceStoreFailure.noContainer;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<WidgetFileOutOfReach>()),
      );
      expect(filesLeft(), [
        'support/database/widget-file',
        'support/database/wipe-pending',
      ]);
    });

    test('that is out of reach for good does not hold the wipe, which says '
        'so', () async {
      final wipe = await ready();
      dirs.surfaceRecord.writeAsStringSync('out of reach');
      surfaces.outOfReach = true;

      expect(await wipe.deletePrivateFiles(), WidgetRemains.file);
      await wipe.clearWipeMarkers();
      expect(filesLeft(), ['support/database/widget-file']);
    });

    test('that is gone, but still drawn, does not hold the wipe, which says '
        'so', () async {
      final wipe = await ready();
      surfaces.notDrawn = true;

      expect(await wipe.deletePrivateFiles(), WidgetRemains.drawing);
      await wipe.clearWipeMarkers();
      expect(filesLeft(), isEmpty);
    });

    test('is not touched while a key is stored', () async {
      final wipe = wiper();
      await wipe.markWipePending();
      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      expect(surfaces.calls, isEmpty);
    });
  });

  group('the live display (ADR 0062)', () {
    /// Populates the device, with one on show, and runs the wipe up to its
    /// files.
    Future<DataWiper> ready() async {
      populate();
      liveDisplay.shown = ActiveWithNames(
        lastTakenAt: DateTime.utc(2026, 12, 5, 20),
        showUntil: DateTime.utc(2026, 12, 6, 1),
        substance: 'MDMA',
        isEndKnown: true,
      );
      final wipe = wiper();
      await wipe.markWipePending();
      await wipe.deleteKey();
      return wipe;
    }

    test('is ended, before anything else', () async {
      final order = <String>[];
      liveDisplay.onCall = (call) {
        order.add(call);
        return null;
      };
      surfaces.onCall = (call) {
        order.add(call);
        return null;
      };
      expect(await (await ready()).deletePrivateFiles(), WidgetRemains.none);

      expect(order, ['end', 'delete']);
      expect(liveDisplay.shown, isNull);
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('that cannot be ended protects nothing else, and leaves the wipe '
        'unfinished until it can', () async {
      for (final result in [
        LiveDisplayResult.failed,
        LiveDisplayResult.refused,
        LiveDisplayResult.notAllowed,
        null,
      ]) {
        final wipe = await ready();
        surfaces.stored = const NothingActive();
        lostPick.stored = true;
        if (result == null) {
          liveDisplay.onCall = (_) => throw const FormatException('MDMA');
        } else {
          liveDisplay.results['end'] = result;
        }

        await expectLater(
          wipe.deletePrivateFiles(),
          throwsA(
            isA<StorageFailed>().having(
              (e) => '$e',
              'text',
              isNot(contains('MDMA')),
            ),
          ),
          reason: '$result',
        );
        expect(filesLeft(), ['support/database/wipe-pending']);
        expect(lostPick.stored, isFalse);
        expect(surfaces.stored, isNull);
        expect(notifications.calls, contains('cancelAll'));

        liveDisplay
          ..results.clear()
          ..onCall = null;
        await wipe.deletePrivateFiles();
        expect(liveDisplay.shown, isNull);
        await wipe.clearWipeMarkers();
        store = FakeKeyStore(key: DatabaseKey.generate());
      }
    });

    test('that ended meanwhile is gone', () async {
      final wipe = await ready();
      liveDisplay.results['end'] = LiveDisplayResult.gone;
      expect(await wipe.deletePrivateFiles(), WidgetRemains.none);
    });

    test('whose end never comes does not hold the wipe for ever', () async {
      final wipe = await ready();
      liveDisplay.onCall = (_) => Completer<void>().future;

      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<WorkStillRunning>()),
      );
      expect(filesLeft(), ['support/database/wipe-pending']);
    });

    test('is ended by the next process when this one is killed before '
        'it', () async {
      final wipe = await ready();
      liveDisplay.onCall = (_) =>
          throw SimulatedCrash(PortOp.deletePrivateFiles);
      await expectLater(
        wipe.deletePrivateFiles(),
        throwsA(isA<SimulatedCrash>()),
      );
      expect(liveDisplay.shown, isNotNull);

      liveDisplay.onCall = null;
      final next = wiper();
      expect(await next.isWipePending(), isTrue);
      await next.deleteKey();
      await next.deletePrivateFiles();
      await next.clearWipeMarkers();
      expect(liveDisplay.shown, isNull);
      expect(filesLeft(), isEmpty);
    });

    test('is not touched while a key is stored', () async {
      final wipe = wiper();
      await wipe.markWipePending();
      await expectLater(wipe.deletePrivateFiles(), throwsStateError);
      expect(liveDisplay.calls, isEmpty);
    });
  });

  group('a directory that cannot be read is a failure, never an empty '
      'one', () {
    for (final name in ['support', 'support/database', 'cache']) {
      test(name, () async {
        populate();
        final wipe = wiper();
        await wipe.markWipePending();
        await wipe.deleteKey();
        final directory = Directory('${temp.path}/$name');
        // Its entries can be reached by name, but not listed.
        Process.runSync('chmod', ['311', directory.path]);
        addTearDown(() => Process.runSync('chmod', ['755', directory.path]));

        await expectLater(
          wipe.deletePrivateFiles(),
          throwsA(isA<StorageFailed>()),
        );
        if (name == 'support/database') {
          await expectLater(
            wipe.clearWipeMarkers(),
            throwsA(isA<StorageFailed>()),
          );
        }
        Process.runSync('chmod', ['755', directory.path]);
        expect(dirs.wipeMarker.readAsStringSync(), pendingWipeMarker);
      }, skip: asRoot);
    }
  });

  test('killed after any single deletion, is finished by the next '
      'run', () async {
    var killed = true;
    var deletions = 0;
    while (killed) {
      deletions += 1;
      killed = false;
      store = FakeKeyStore(key: DatabaseKey.generate());
      populate(onboardingPending: true);
      var left = deletions;
      final wipe = wiper(
        deleteEntity: (entity) {
          entity.deleteSync(recursive: true);
          left -= 1;
          if (left == 0) throw SimulatedCrash(PortOp.deletePrivateFiles);
        },
      );
      await wipe.markWipePending();
      await wipe.deleteKey();
      try {
        await wipe.deletePrivateFiles();
        await wipe.clearWipeMarkers();
      }
      // The simulated crash is an Error on purpose; only the test catches
      // it, as the process death it stands for.
      // ignore: avoid_catching_errors
      on SimulatedCrash {
        killed = true;
      }

      final reason = 'killed after deletion $deletions';
      if (!dirs.databaseFile.existsSync()) {
        expect(
          dirs.databaseSideFiles.where((file) => file.existsSync()),
          isEmpty,
          reason: reason,
        );
      }
      final next = wiper();
      if (dirs.wipeMarker.existsSync()) {
        expect(await next.isWipePending(), isTrue, reason: reason);
        await next.deleteKey();
        await next.deletePrivateFiles();
        await next.clearWipeMarkers();
      }
      expect(filesLeft(), isEmpty, reason: reason);
    }
    // Four database files, the dataset, the plugin file, the two scratch
    // entries and the two markers at least, each one a kill.
    expect(deletions, greaterThan(10));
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
