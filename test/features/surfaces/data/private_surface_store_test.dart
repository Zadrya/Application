// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/surfaces/data/surface_record.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

/// The Android side (docs/adr/0058-android-widget.md). What it shares with
/// [MethodChannelSurfaceStore], above all the answers of `widgets`, is in
/// surface_store_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelSurfaceStore.channelName);
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final content = ActiveWithoutNames(
    lastTakenAt: DateTime.utc(2026, 12, 5, 20),
    showUntil: DateTime.utc(2026, 12, 6, 2),
  );
  late File record;
  late PrivateSurfaceStore store;

  /// Answers every call with [answer] and records the calls.
  List<MethodCall> mock(FutureOr<Object?> Function() answer) {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return await answer();
    });
    return calls;
  }

  setUp(() {
    final temp = Directory.systemTemp.createTempSync('private_surface_store');
    addTearDown(() => temp.deleteSync(recursive: true));
    record = File('${temp.path}/widget-file');
    store = PrivateSurfaceStore(record: SurfaceRecord(() async => record));
    // The record asks for its directory; here nothing may.
    messenger.setMockMethodCallHandler(
      pathProvider,
      (call) async => fail('asked for ${call.method}'),
    );
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(channel, null)
      ..setMockMethodCallHandler(pathProvider, null);
  });

  Matcher failsWith(SurfaceStoreFailure failure) => throwsA(
    isA<SurfaceStoreException>().having((e) => e.failure, 'failure', failure),
  );

  test('Android has this store, and iOS the one with a record', () {
    expect(
      SurfaceStore.forPlatform(TargetPlatform.android),
      isA<PrivateSurfaceStore>(),
    );
    expect(
      SurfaceStore.forPlatform(TargetPlatform.iOS),
      isNot(isA<PrivateSurfaceStore>()),
    );
  });

  test('writes the bytes of the file and deletes it, and leaves no '
      'record', () async {
    final calls = mock(() => true);
    await store.write(content);
    expect(await store.delete(), SurfaceDeletion.done);
    expect([for (final call in calls) call.method], ['write', 'delete']);
    expect(calls.first.arguments, encodeSurfaceContent(content));
  });

  test('a delete is done only when the system says so', () async {
    for (final answer in <FutureOr<Object?> Function()>[
      () => false,
      () => null,
      () => throw PlatformException(code: 'Caffeine'),
      () => throw MissingPluginException(),
    ]) {
      mock(answer);
      await expectLater(
        store.delete(),
        failsWith(SurfaceStoreFailure.unavailable),
      );
      await expectLater(
        store.write(content),
        failsWith(SurfaceStoreFailure.unavailable),
      );
    }
    for (final failure in [
      SurfaceStoreFailure.deleteFailed,
      SurfaceStoreFailure.noContainer,
    ]) {
      mock(() => throw PlatformException(code: failure.name));
      await expectLater(store.delete(), failsWith(failure));
    }
  });

  test('a drawing that failed is no file, and is never called done', () async {
    mock(() => throw PlatformException(code: 'notDrawn'));
    expect(await store.delete(), SurfaceDeletion.notDrawn);
    await expectLater(
      store.write(content),
      failsWith(SurfaceStoreFailure.notDrawn),
    );
  });

  test('a drawing that failed is noted for the later starts, until one '
      'works', () async {
    mock(() => throw PlatformException(code: 'notDrawn'));
    await store.delete();
    expect(record.readAsStringSync(), 'out of reach');
    mock(() => throw PlatformException(code: 'deleteFailed'));
    await expectLater(
      store.delete(),
      failsWith(SurfaceStoreFailure.deleteFailed),
    );
    expect(record.existsSync(), isTrue);
    mock(() => true);
    await store.delete();
    expect(record.existsSync(), isFalse);

    record.writeAsStringSync('out of reach');
    await store.write(content);
    expect(record.existsSync(), isFalse);

    // Without room for the note the answer is the same.
    record.createSync();
    Directory('${record.path}.d').createSync();
    final stuck = PrivateSurfaceStore(
      record: SurfaceRecord(() async => File('${record.path}.d')),
    );
    mock(() => throw PlatformException(code: 'notDrawn'));
    expect(await stuck.delete(), SurfaceDeletion.notDrawn);
    mock(() => true);
    expect(await stuck.delete(), SurfaceDeletion.done);
  });

  test('without a note of a wipe nothing is asked or told', () async {
    final calls = mock(() => throw PlatformException(code: 'notDrawn'));
    expect(await store.deleteOld(), SurfaceDeletion.done);
    for (final said in ['', 'may exist', 'out of']) {
      record.writeAsStringSync(said);
      expect(await store.deleteOld(), SurfaceDeletion.done);
    }
    record.deleteSync();
    Directory(record.path).createSync();
    expect(await store.deleteOld(), SurfaceDeletion.done);
    expect(calls, isEmpty);
  });

  test('what a wipe left is tried again, and a file is not called a '
      'drawing', () async {
    for (final (code, left) in [
      ('notDrawn', SurfaceDeletion.notDrawn),
      ('deleteFailed', SurfaceDeletion.outOfReach),
      ('unavailable', SurfaceDeletion.notDrawn),
    ]) {
      record.writeAsStringSync('out of reach');
      mock(() => throw PlatformException(code: code));
      expect(await store.deleteOld(), left, reason: code);
      expect(record.existsSync(), isTrue);
    }
    mock(() => true);
    expect(await store.deleteOld(), SurfaceDeletion.done);
    expect(record.existsSync(), isFalse);
  });

  test('no answer in time leaves a drawing on Android and a file on '
      'iOS', () async {
    record.writeAsStringSync('out of reach');
    mock(() => Completer<Object?>().future);
    const timeout = Duration(milliseconds: 10);
    final location = SurfaceRecord(() async => record);
    expect(
      await PrivateSurfaceStore(record: location, timeout: timeout).deleteOld(),
      SurfaceDeletion.notDrawn,
    );
    expect(
      await MethodChannelSurfaceStore(
        record: location,
        timeout: timeout,
      ).deleteOld(),
      SurfaceDeletion.outOfReach,
    );
  });

  test('a record that is not read in time is no reason to say '
      'anything', () async {
    record.writeAsStringSync('out of reach');
    final calls = mock(() => true);
    final location = Completer<File>();
    final late = PrivateSurfaceStore(
      record: SurfaceRecord(() => location.future),
      timeout: const Duration(milliseconds: 10),
    );
    expect(await late.deleteOld(), SurfaceDeletion.done);
    expect(calls, isEmpty);
    // It is still tried.
    location.complete(record);
    await late.delete();
    expect(record.existsSync(), isFalse);
  });

  test('says whether there is a file, or that it cannot tell', () async {
    for (final (answer, expected) in <(Object?, SurfacePresence)>[
      (
        {'presence': 'installed', 'hasFile': false},
        (widgets: WidgetPresence.installed, hasFile: false),
      ),
      (
        {'presence': 'none', 'hasFile': true},
        (widgets: WidgetPresence.none, hasFile: true),
      ),
      (
        {'presence': 'unknown', 'hasFile': null},
        (widgets: WidgetPresence.unknown, hasFile: null),
      ),
      (
        {'presence': 1, 'hasFile': 'no'},
        (widgets: WidgetPresence.unknown, hasFile: null),
      ),
      ('installed', (widgets: WidgetPresence.unknown, hasFile: null)),
    ]) {
      mock(() => answer);
      expect(await store.widgets(), expected);
    }
    mock(() => throw PlatformException(code: 'x'));
    expect(await store.widgets(), (
      widgets: WidgetPresence.unknown,
      hasFile: null,
    ));
  });

  test('one call ends before the next begins', () async {
    final answers = [Completer<Object?>(), Completer<Object?>()];
    var next = 0;
    final calls = mock(() => answers[next++].future);
    final written = store.write(content);
    final deleted = store.delete();
    await pumpEventQueue();
    expect(calls.single.method, 'write');
    answers[0].complete(true);
    await written;
    answers[1].complete(true);
    expect(await deleted, SurfaceDeletion.done);
  });

  test('a start asks nothing: the manifest keeps the app out of '
      'backups', () async {
    final calls = mock(() => throw PlatformException(code: 'x'));
    await store.protect();
    expect(calls, isEmpty);
  });

  test('the Kotlin handler has the same channel, calls and names', () {
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/zadrya/app/SurfaceStore.kt',
    ).readAsStringSync();
    expect(
      kotlin,
      contains('CHANNEL = "${MethodChannelSurfaceStore.channelName}"'),
    );
    for (final method in ['write', 'delete', 'widgets']) {
      expect(kotlin, contains('call.method == "$method"'));
    }
    final codes = {
      for (final match in RegExp(
        r'(?:SurfaceStoreException|result\.error)\("(\w+)"',
      ).allMatches(kotlin))
        match[1],
    };
    expect(codes, {
      SurfaceStoreFailure.writeFailed.name,
      SurfaceStoreFailure.deleteFailed.name,
      SurfaceStoreFailure.unavailable.name,
      SurfaceStoreFailure.notDrawn.name,
    });
    for (final presence in WidgetPresence.values) {
      expect(kotlin, contains('"${presence.name}"'));
    }
    expect(kotlin, contains('"presence" to'));
    expect(kotlin, contains('"hasFile" to'));
  });

  test('Kotlin reads the wipe marker where Dart writes it, and as Dart '
      'does', () {
    final dirs = AppDirectories(
      database: Directory('files/database'),
      dataset: Directory('files/dataset'),
    );
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/zadrya/app/WipeMarker.kt',
    ).readAsStringSync();
    String constant(String name) =>
        RegExp('$name = "([^"]*)"').firstMatch(kotlin)![1]!;
    expect('files/${constant('PATH')}', dirs.wipeMarker.path);
    expect(constant('PENDING'), pendingWipeMarker);
  });
}
