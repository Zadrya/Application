// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the app starts on the Journal tab', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ZadryaApp()));
    await tester.pumpAndSettle();

    expect(find.byType(JournalScreen), findsOneWidget);
  });

  // One file on purpose: every integration test file is a separate build and
  // launch on the device. The channel is registered by AppDelegate.swift.
  group('backup exclusion through the real iOS channel', () {
    // The app container holds tmp/ (the system temporary directory) next to
    // Library/Application Support.
    final applicationSupport = Directory.fromUri(
      Directory.systemTemp.absolute.uri.resolveUri(
        Uri(path: '../Library/Application Support/'),
      ),
    );
    final directory = Directory(
      '${applicationSupport.path}integration-test/backup',
    );
    final exclusion = BackupExclusion.forPlatform();

    tearDown(() async {
      final created = directory.parent;
      if (created.existsSync()) await created.delete(recursive: true);
    });

    testWidgets('creates, excludes and reads back a directory', (_) async {
      await exclusion.ensureExcluded(directory);

      expect(directory.existsSync(), isTrue);
      expect(await exclusion.isExcluded(directory), isTrue);
    });

    testWidgets('refuses a directory outside Application Support', (_) async {
      final outside = Directory('${Directory.systemTemp.path}/backup-test');

      await expectLater(
        exclusion.ensureExcluded(outside),
        throwsA(
          isA<BackupExclusionException>().having(
            (e) => e.failure,
            'failure',
            BackupExclusionFailure.outsideApplicationSupport,
          ),
        ),
      );
      expect(outside.existsSync(), isFalse);
    });
  }, skip: !Platform.isIOS);
}
