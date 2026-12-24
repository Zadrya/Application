// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/surfaces/data/surface_record.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelSurfaceStore.channelName);
  final content = ActiveWithNames(
    lastTakenAt: DateTime.utc(2026, 12, 5, 20),
    showUntil: DateTime.utc(2026, 12, 6, 2),
    substance: 'Caffeine',
    isEndKnown: true,
  );
  late Directory temp;
  late File record;
  late MethodChannelSurfaceStore store;

  /// The store of a new process.
  MethodChannelSurfaceStore newProcess() => MethodChannelSurfaceStore(
    record: SurfaceRecord(() async => record),
    timeout: const Duration(milliseconds: 20),
  );

  setUp(() {
    temp = Directory.systemTemp.createTempSync('zadrya_surfaces_');
    record = File('${temp.path}/${SurfaceRecord.fileName}');
    store = newProcess();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    temp.deleteSync(recursive: true);
  });

  /// Answers every call with [answer] and records the calls.
  List<MethodCall> mock(FutureOr<Object?> Function() answer) {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return await answer();
    });
    return calls;
  }

  final operations = <String, Future<void> Function()>{
    'write': () => store.write(content),
    'protect': () => store.protect(),
    'delete': () => store.delete(),
  };

  Matcher failsWith(SurfaceStoreFailure failure) => throwsA(
    isA<SurfaceStoreException>()
        .having((e) => e.failure, 'failure', failure)
        .having((e) => '$e', 'text', 'SurfaceStoreException(${failure.name})'),
  );

  test('sends the bytes of the file', () async {
    final calls = mock(() => true);
    await store.write(content);
    expect(calls.single.method, 'write');
    expect(calls.single.arguments, encodeSurfaceContent(content));
  });

  for (final MapEntry(key: name, value: run) in operations.entries) {
    test('$name accepts only true', () async {
      final calls = mock(() => true);
      await run();
      expect(calls.single.method, name);
      for (final answer in [false, null, 'true']) {
        mock(() => answer);
        await expectLater(run(), failsWith(SurfaceStoreFailure.unavailable));
      }
    });

    test('$name keeps only the code of an error, never its text', () async {
      for (final failure in SurfaceStoreFailure.values) {
        // An answer of its own: see the group below.
        if (failure == SurfaceStoreFailure.noContainer) continue;
        mock(
          () => throw PlatformException(
            code: failure.name,
            message: 'Caffeine',
            details: 'Caffeine',
          ),
        );
        await expectLater(run(), failsWith(failure));
      }
      mock(() => throw PlatformException(code: 'Caffeine'));
      await expectLater(run(), failsWith(SurfaceStoreFailure.unavailable));
    });

    test('$name without a handler has failed', () {
      expect(run(), failsWith(SurfaceStoreFailure.unavailable));
    });
  }

  group('the record that a file may exist', () {
    List<MethodCall> withoutContainer() =>
        mock(() => throw PlatformException(code: 'noContainer'));

    test('is on the disk before the file is written, and holds nothing of '
        'it', () async {
      String? atWrite;
      mock(() {
        atWrite = record.readAsStringSync();
        return true;
      });
      await store.write(content);
      expect(atWrite, 'may exist');
      expect(record.readAsStringSync(), 'may exist');
    });

    test('that cannot be written stops the write', () async {
      final calls = mock(() => true);
      record = File('${temp.path}/missing/${SurfaceRecord.fileName}');
      await expectLater(
        store.write(content),
        failsWith(SurfaceStoreFailure.notRecorded),
      );
      expect(calls, isEmpty);
      expect(record.parent.existsSync(), isFalse);
    });

    test('stays after a write that failed', () async {
      mock(() => throw PlatformException(code: 'writeFailed'));
      await expectLater(
        store.write(content),
        failsWith(SurfaceStoreFailure.writeFailed),
      );
      expect(record.existsSync(), isTrue);
    });

    test('goes again after a write that found no container, when there was '
        'none before: a wipe has nothing to warn about', () async {
      withoutContainer();
      await expectLater(
        store.write(content),
        failsWith(SurfaceStoreFailure.noContainer),
      );
      expect(record.existsSync(), isFalse);
      expect(await store.delete(), SurfaceDeletion.done);
      expect(record.existsSync(), isFalse);
    });

    test('stays after a write that found no container, when there was one '
        'before', () async {
      for (final said in ['may exist', 'out of reach', '']) {
        record.writeAsStringSync(said);
        withoutContainer();
        await expectLater(
          store.write(content),
          failsWith(SurfaceStoreFailure.noContainer),
        );
        expect(record.readAsStringSync(), 'may exist', reason: said);
      }
    });

    test('goes only after a confirmed delete', () async {
      mock(() => true);
      await store.write(content);
      for (final answer in <FutureOr<Object?> Function()>[
        () => false,
        () => throw PlatformException(code: 'deleteFailed'),
        () => throw PlatformException(code: 'noContainer'),
      ]) {
        mock(answer);
        await expectLater(
          store.delete(),
          throwsA(isA<SurfaceStoreException>()),
        );
        expect(record.existsSync(), isTrue);
      }
      mock(() {
        expect(record.existsSync(), isTrue);
        return true;
      });
      expect(await store.delete(), SurfaceDeletion.done);
      expect(record.existsSync(), isFalse);
    });

    group('that cannot be read, written or removed', () {
      // A directory in its place.
      setUp(() => Directory('${record.path}/a').createSync(recursive: true));

      test('stops the write', () async {
        final calls = mock(() => true);
        await expectLater(
          store.write(content),
          failsWith(SurfaceStoreFailure.notRecorded),
        );
        expect(calls, isEmpty);
      });

      test('does not undo a confirmed delete', () async {
        mock(() => true);
        expect(await store.delete(), SurfaceDeletion.done);
      });

      test('says that a file may exist: the start protects it, and only that '
          'can fail', () async {
        final calls = mock(() => true);
        await store.protect();
        expect(calls.single.method, 'protect');
        withoutContainer();
        await store.protect();
        mock(() => throw PlatformException(code: 'deleteFailed'));
        await expectLater(
          store.protect(),
          failsWith(SurfaceStoreFailure.deleteFailed),
        );
      });

      test('ends a wipe without a container at once: no later process could '
          'know of this one', () async {
        withoutContainer();
        expect(await store.delete(), SurfaceDeletion.outOfReach);
        expect(await newProcess().delete(), SurfaceDeletion.outOfReach);
      });
    });

    test('that can be written but not read ends the wipe at once '
        'too', () async {
      withoutContainer();
      var asked = 0;
      final writeOnly = MethodChannelSurfaceStore(
        // Read, written, read back.
        record: SurfaceRecord(
          () async => ++asked == 2 ? record : throw const FileSystemException(),
        ),
      );
      expect(await writeOnly.delete(), SurfaceDeletion.outOfReach);
      expect(asked, 3);
      expect(record.existsSync(), isTrue);
    });

    test('that cannot be removed does not stop the start that deleted a file '
        'out of reach', () async {
      record.writeAsStringSync('out of reach');
      mock(() {
        if (record.existsSync()) record.deleteSync();
        Directory('${record.path}/a').createSync(recursive: true);
        return true;
      });
      await store.protect();
      expect(await store.delete(), SurfaceDeletion.done);
    });

    test('is not there: no container means no file', () async {
      withoutContainer();
      expect(await store.delete(), SurfaceDeletion.done);
      await store.protect();
      expect(record.existsSync(), isFalse);
      await expectLater(
        store.write(content),
        failsWith(SurfaceStoreFailure.noContainer),
      );
    });

    test('is there: no container is no delete in this process, and out of '
        'reach in the next', () async {
      mock(() => true);
      await store.write(content);
      withoutContainer();
      for (var i = 0; i < 3; i++) {
        await expectLater(
          store.delete(),
          failsWith(SurfaceStoreFailure.noContainer),
        );
      }
      store = newProcess();
      for (var i = 0; i < 2; i++) {
        expect(await store.delete(), SurfaceDeletion.outOfReach);
      }
      expect(record.existsSync(), isTrue, reason: 'nothing was deleted');
    });

    test('cut short by a power loss still says that a file may '
        'exist', () async {
      withoutContainer();
      for (final cut in ['', 'out of', 'out of reach.', 'xxx']) {
        record.writeAsStringSync(cut);
        await expectLater(
          newProcess().delete(),
          failsWith(SurfaceStoreFailure.noContainer),
          reason: '"$cut"',
        );
      }
    });

    test('of a file out of reach has the next start delete it, once there is '
        'a container', () async {
      record.writeAsStringSync('out of reach');
      withoutContainer();
      await store.protect();
      expect(record.existsSync(), isTrue);

      mock(() => throw PlatformException(code: 'deleteFailed'));
      await expectLater(
        store.protect(),
        failsWith(SurfaceStoreFailure.deleteFailed),
      );

      final calls = mock(() => true);
      await store.protect();
      await store.protect();
      expect([for (final call in calls) call.method], ['delete', 'protect']);
      expect(record.existsSync(), isFalse);
    });

    test('is all there is to say whether a file may be left', () async {
      var calls = mock(() => true);
      expect(await store.deleteOld(), SurfaceDeletion.done);
      expect(calls, isEmpty, reason: 'no record, no question');

      for (final said in ['may exist', 'out of reach', '']) {
        for (final code in ['noContainer', 'deleteFailed', 'unavailable']) {
          record.writeAsStringSync(said);
          mock(() => throw PlatformException(code: code));
          expect(await store.deleteOld(), SurfaceDeletion.outOfReach);
          // So that no later start protects it as the file of a new journal.
          expect(record.readAsStringSync(), 'out of reach');
        }

        calls = mock(() => true);
        expect(await store.deleteOld(), SurfaceDeletion.done);
        expect(calls.single.method, 'delete');
        expect(record.existsSync(), isFalse);
      }

      Directory('${record.path}/a').createSync(recursive: true);
      expect(await store.deleteOld(), SurfaceDeletion.done);
      withoutContainer();
      expect(await store.deleteOld(), SurfaceDeletion.outOfReach);
    });

    for (final said in ['may exist', '']) {
      test(
        '"$said" is noted before the question deletes: the next start '
        'deletes the file when nobody answered, or the app was '
        'killed',
        timeout: const Timeout(Duration(seconds: 30)),
        () async {
          record.writeAsStringSync(said);
          String? atDelete;
          mock(() {
            atDelete = record.readAsStringSync();
            return Completer<Object?>().future;
          });
          final question = store.deleteOld();
          await pumpEventQueue();
          expect(atDelete, 'out of reach');
          // The start stops waiting; nothing else gets its turn.
          expect(await question, SurfaceDeletion.outOfReach);
          await expectLater(
            store.protect().timeout(const Duration(milliseconds: 20)),
            throwsA(isA<TimeoutException>()),
          );

          store = newProcess();
          final calls = mock(() => true);
          await store.protect();
          expect(calls.single.method, 'delete');
          expect(record.existsSync(), isFalse);
        },
      );
    }

    test('is noted after a delete that failed when it could not be '
        'before', () async {
      final file = record..writeAsStringSync('may exist');
      final missing = File('${temp.path}/missing/a');
      var isFull = false;
      store = MethodChannelSurfaceStore(
        // Read first, then written while there is no room.
        record: SurfaceRecord(() async {
          if (!isFull) {
            isFull = true;
            return file;
          }
          return missing;
        }),
      );
      mock(() {
        missing.parent.createSync();
        throw PlatformException(code: 'deleteFailed');
      });
      expect(await store.deleteOld(), SurfaceDeletion.outOfReach);
      expect(missing.readAsStringSync(), 'out of reach');
    });

    test('noted by the question is no second process for a wipe in this '
        'one', () async {
      record.writeAsStringSync('may exist');
      withoutContainer();
      expect(await store.deleteOld(), SurfaceDeletion.outOfReach);
      await expectLater(
        store.delete(),
        failsWith(SurfaceStoreFailure.noContainer),
      );
      expect(await newProcess().delete(), SurfaceDeletion.outOfReach);

      // Nor does it take the answer of an earlier process back.
      store = newProcess();
      expect(await store.deleteOld(), SurfaceDeletion.outOfReach);
      expect(await store.delete(), SurfaceDeletion.outOfReach);
    });

    test('is new again after a write', () async {
      record.writeAsStringSync('out of reach');
      mock(() => true);
      await store.write(content);
      withoutContainer();
      await expectLater(
        store.delete(),
        failsWith(SurfaceStoreFailure.noContainer),
      );
    });

    test('of a write that follows a delete is not removed by it', () async {
      final answers = [Completer<Object?>(), Completer<Object?>()];
      var next = 0;
      final calls = mock(() => answers[next++].future);
      record.writeAsStringSync('may exist');
      final deleted = store.delete();
      final written = store.write(content);
      await pumpEventQueue();
      expect(calls.single.method, 'delete');
      answers[0].complete(true);
      await deleted;
      answers[1].complete(true);
      await written;
      expect(calls.last.method, 'write');
      expect(record.existsSync(), isTrue);
    });
  });

  test(
    'whether a widget is installed is unknown unless the system says',
    () async {
      for (final presence in WidgetPresence.values) {
        mock(() => presence.name);
        expect((await store.widgets()).widgets, presence);
      }
      for (final answer in [null, true, 0, 'some']) {
        mock(() => answer);
        expect((await store.widgets()).widgets, WidgetPresence.unknown);
      }
      mock(() => throw PlatformException(code: 'x'));
      expect((await store.widgets()).widgets, WidgetPresence.unknown);
      mock(() => Completer<Object?>().future);
      expect((await store.widgets()).widgets, WidgetPresence.unknown);
      messenger.setMockMethodCallHandler(channel, null);
      expect((await store.widgets()).widgets, WidgetPresence.unknown);
    },
  );

  test('the Swift handler has the same channel, calls and names', () {
    final swift = File('ios/Runner/SurfaceStore.swift').readAsStringSync();
    expect(
      swift,
      contains('name = "${MethodChannelSurfaceStore.channelName}"'),
    );
    for (final method in [...operations.keys, 'widgets']) {
      expect(swift, contains('"$method"'));
    }
    final codes = RegExp(r'enum Code: String \{\s*case ([^\n]+)')
        .firstMatch(swift)!
        .group(1)!
        .split(', ');
    expect(codes, [
      for (final failure in SurfaceStoreFailure.values)
        if (!const {
          SurfaceStoreFailure.unavailable,
          SurfaceStoreFailure.notRecorded,
          SurfaceStoreFailure.notDrawn,
        }.contains(failure))
          failure.name,
    ]);
    for (final presence in WidgetPresence.values) {
      expect(swift, contains('"${presence.name}"'));
    }
  });

  test(
    'without a store for the platform nothing is written or deleted',
    () async {
      expect(
        SurfaceStore.forPlatform(TargetPlatform.iOS),
        isA<MethodChannelSurfaceStore>(),
      );
      // Android has its own: see private_surface_store_test.dart.
      final other = SurfaceStore.forPlatform(TargetPlatform.linux);
      expect(other, isA<NoSurfaceStore>());
      final calls = mock(() => true);
      await other.protect();
      expect(await other.delete(), SurfaceDeletion.done);
      expect(await other.deleteOld(), SurfaceDeletion.done);
      expect((await other.widgets()).widgets, WidgetPresence.none);
      await expectLater(
        other.write(content),
        failsWith(SurfaceStoreFailure.noContainer),
      );
      expect(calls, isEmpty);
    },
  );
}
