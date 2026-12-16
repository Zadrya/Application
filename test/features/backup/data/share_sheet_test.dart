// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/share_sheet.dart';

/// The share port over the channel of share_plus (ADR 0044).
void main() {
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<ShareOutcome> share() => const SharePlusSheet().share(
    File('/tmp/zadrya.zadrya'),
    mimeType: 'application/octet-stream',
  );

  test('shares the file alone, with no text and no link', () async {
    Object? arguments;
    messenger.setMockMethodCallHandler(channel, (call) async {
      arguments = call.arguments;
      return 'com.example.target';
    });

    expect(await share(), ShareOutcome.shared);
    expect(arguments, {
      'paths': ['/tmp/zadrya.zadrya'],
      'mimeTypes': ['application/octet-stream'],
    });
  });

  for (final (answer, outcome) in [
    ('', ShareOutcome.dismissed),
    ('dev.fluttercommunity.plus/share/unavailable', ShareOutcome.unknown),
  ]) {
    test('the answer "$answer" is ${outcome.name}', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => answer);
      expect(await share(), outcome);
    });
  }

  for (final (message, diskFull) in [
    ('write failed: ENOSPC (No space left on device)', true),
    ('/data/secret/zadrya.json', false),
    (null, false),
  ]) {
    test('a platform error is typed, without its text: $message', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'error', message: message),
      );
      await expectLater(
        share(),
        throwsA(
          isA<ShareSheetException>()
              .having((e) => e.diskFull, 'diskFull', diskFull)
              .having((e) => '$e', 'text', isNot(contains('secret'))),
        ),
      );
    });
  }

  test('a missing plugin is a typed failure', () async {
    await expectLater(share(), throwsA(isA<ShareSheetException>()));
  });
}
