// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelBackupExclusion.channelName);
  final directory = Directory('/app/Library/Application Support/database');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Answers every call with [answer] and records the calls.
  List<MethodCall> mock(Object? Function(MethodCall call) answer) {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
    return calls;
  }

  Matcher failsWith(BackupExclusionFailure failure) => throwsA(
    isA<BackupExclusionException>()
        .having((e) => e.failure, 'failure', failure)
        .having((e) => e.path, 'path', directory.path),
  );

  group('MethodChannelBackupExclusion', () {
    final exclusion = MethodChannelBackupExclusion();

    test('uses the channel the Swift handler listens on', () {
      expect(
        MethodChannelBackupExclusion.channelName,
        'io.github.zadrya.app/backup',
      );
    });

    test('ensureExcluded sends the path and accepts true', () async {
      final calls = mock((_) => true);

      await exclusion.ensureExcluded(directory);

      expect(calls, hasLength(1));
      expect(calls.single.method, 'ensureExcluded');
      expect(calls.single.arguments, {'path': directory.path});
    });

    test('ensureExcluded fails when the flag reads back false', () {
      mock((_) => false);

      expect(
        exclusion.ensureExcluded(directory),
        failsWith(BackupExclusionFailure.notExcluded),
      );
    });

    test('isExcluded returns what the platform reads back', () async {
      final calls = mock((call) => call.method == 'isExcluded');

      expect(await exclusion.isExcluded(directory), isTrue);
      expect(calls.single.arguments, {'path': directory.path});

      mock((_) => false);
      expect(await exclusion.isExcluded(directory), isFalse);
    });

    for (final failure in BackupExclusionFailure.values) {
      test('maps the platform error code ${failure.name}', () {
        mock(
          (_) => throw PlatformException(code: failure.name, message: 'why'),
        );

        expect(
          exclusion.ensureExcluded(directory),
          throwsA(
            isA<BackupExclusionException>()
                .having((e) => e.failure, 'failure', failure)
                .having((e) => e.details, 'details', 'why'),
          ),
        );
      });
    }

    test('knows every error code the Swift handler sends', () {
      final swift = File('ios/Runner/BackupExclusion.swift').readAsStringSync();
      final cases = RegExp(
        r'enum Code: String \{\s*case ((?:[^\n]*,\s*\n\s*)*[^\n]+)',
      ).firstMatch(swift);
      expect(cases, isNotNull, reason: 'BackupExclusionError.Code not found');
      final codes = cases!.group(1)!.split(',').map((c) => c.trim()).toSet();

      expect(codes, {
        for (final failure in BackupExclusionFailure.values)
          if (failure != BackupExclusionFailure.unavailable) failure.name,
      });
    });

    test('maps an unknown platform error code to unavailable', () {
      mock((_) => throw PlatformException(code: 'somethingElse'));

      expect(
        exclusion.isExcluded(directory),
        failsWith(BackupExclusionFailure.unavailable),
      );
    });

    test('fails as unavailable when no handler is registered', () {
      expect(
        exclusion.ensureExcluded(directory),
        failsWith(BackupExclusionFailure.unavailable),
      );
    });

    for (final answer in <Object?>[null, 'true', 1]) {
      test('fails as unavailable on the unexpected result $answer', () {
        mock((_) => answer);

        expect(
          exclusion.ensureExcluded(directory),
          failsWith(BackupExclusionFailure.unavailable),
        );
        expect(
          exclusion.isExcluded(directory),
          failsWith(BackupExclusionFailure.unavailable),
        );
      });
    }
  });

  group('ManifestBackupExclusion', () {
    late Directory temporary;

    setUp(() => temporary = Directory.systemTemp.createTempSync('backup'));
    tearDown(() => temporary.deleteSync(recursive: true));

    test('creates the directory and its missing parents', () async {
      final nested = Directory('${temporary.path}/a/b/datasets');

      await const ManifestBackupExclusion().ensureExcluded(nested);
      await const ManifestBackupExclusion().ensureExcluded(nested);

      expect(nested.existsSync(), isTrue);
      expect(await const ManifestBackupExclusion().isExcluded(nested), isTrue);
    });

    test('fails as createFailed when a file is in the way', () {
      final file = File('${temporary.path}/database')..writeAsStringSync('');

      expect(
        const ManifestBackupExclusion().ensureExcluded(Directory(file.path)),
        throwsA(
          isA<BackupExclusionException>().having(
            (e) => e.failure,
            'failure',
            BackupExclusionFailure.createFailed,
          ),
        ),
      );
    });
  });

  group('BackupExclusion.forPlatform', () {
    test('uses the channel on iOS and the manifest on Android', () {
      expect(
        BackupExclusion.forPlatform(TargetPlatform.iOS),
        isA<MethodChannelBackupExclusion>(),
      );
      expect(
        BackupExclusion.forPlatform(TargetPlatform.android),
        isA<ManifestBackupExclusion>(),
      );
    });

    test('refuses the platforms the app does not support', () {
      for (final platform in [
        TargetPlatform.macOS,
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.fuchsia,
      ]) {
        expect(
          () => BackupExclusion.forPlatform(platform),
          throwsUnsupportedError,
        );
      }
    });
  });

  group('FakeBackupExclusion', () {
    test('records the excluded directories', () async {
      final fake = FakeBackupExclusion();

      expect(await fake.isExcluded(directory), isFalse);
      await fake.ensureExcluded(directory);

      expect(fake.calls, [directory.path]);
      expect(await fake.isExcluded(directory), isTrue);
    });

    test('fails when told to', () {
      final fake = FakeBackupExclusion()
        ..failWith = BackupExclusionFailure.setFailed;

      expect(
        fake.ensureExcluded(directory),
        failsWith(BackupExclusionFailure.setFailed),
      );
      expect(fake.calls, isEmpty);
    });
  });
}
