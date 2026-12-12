// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:zadrya/app.dart';
import 'package:zadrya/core/platform/backup_exclusion.dart';
import 'package:zadrya/core/security/secure_storage_key_store.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Pumps until [finder] finds something: the initialization runs real I/O
/// (the key store, the database, the dataset), so a fixed number of frames
/// is not enough.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      throw TestFailure('timed out waiting for $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

/// Starts the app as a new process would: a new ProviderScope, so nothing is
/// kept from an earlier launch in this test.
Future<void> launchApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(key: UniqueKey(), child: const ZadryaApp()),
  );
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

/// Pumps until [finder] finds something, without settling: a snackbar lasts
/// 5 s of real time, and pumpAndSettle can outlast it.
Future<void> pollUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      throw TestFailure('timed out waiting for $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls the first Scrollable of [screen] down until [finder] is built
/// and visible: a lazy list builds only what is near the screen.
Future<void> scrollToIn(
  WidgetTester tester,
  Finder finder, {
  required Finder screen,
}) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(of: screen, matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
}

/// From the journal list, logs [dose] in the default unit of the catalog
/// substance [substance] by its default route, and taps Save without
/// settling, so that the caller can still reach the undo snackbar.
Future<void> logCatalogDose(
  WidgetTester tester,
  AppLocalizations l10n, {
  required String substance,
  required String dose,
}) async {
  await tapVisible(tester, find.byTooltip(l10n.logIngestionTitle));
  await pumpUntilFound(tester, find.byType(LogIngestionScreen));
  await tapVisible(tester, find.text(l10n.logSubstanceChoose));
  await pumpUntilFound(tester, find.byType(SubstancePickerScreen));
  await tester.enterText(find.byType(TextField), substance);
  await tester.pumpAndSettle();
  await tapVisible(tester, find.widgetWithText(ListTile, substance).last);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, l10n.logDoseLabel),
    dose,
  );
  await tester.pumpAndSettle();
  // Close the keyboard first, so it cannot cover the snackbar later.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  // The form is a lazy list: on a phone the Save button is built only once
  // it is scrolled into view.
  final save = find.widgetWithText(FilledButton, l10n.logSave);
  await scrollToIn(tester, save, screen: find.byType(LogIngestionScreen));
  await tester.tap(save);
  await tester.pump();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // UC-01 on the device: the real Keychain or Keystore, the real backup
  // exclusion, SQLite3MultipleCiphers and the bundled dataset.
  group('first launch', () {
    final keyStore = SecureStorageKeyStore();
    late AppDirectories directories;

    setUpAll(() async {
      directories = await appDirectories();
      // Start from a fresh install: the database first, then its key (never
      // a database without its key, even here).
      for (final directory in [directories.database, directories.dataset]) {
        if (directory.existsSync()) await directory.delete(recursive: true);
      }
      await keyStore.delete();
    });

    testWidgets('welcome, then the choice, then the tabs', (tester) async {
      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(WelcomeScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(WelcomeScreen)),
      );
      expect(await keyStore.read(), isNull, reason: 'no key before welcome');

      await tapVisible(tester, find.text(l10n.ageConfirmation));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text(l10n.welcomeContinue));
      await pumpUntilFound(tester, find.byType(ChoiceScreen));

      final importButton = find.widgetWithText(
        OutlinedButton,
        l10n.importFromJournal,
      );
      expect(tester.widget<OutlinedButton>(importButton).onPressed, isNull);
      expect(await keyStore.read(), isNotNull);
      final header = directories.databaseFile.readAsBytesSync().take(15);
      expect(header, isNot(ascii.encode('SQLite format 3')));

      await tapVisible(tester, find.text(l10n.startFresh));
      await pumpUntilFound(tester, find.byType(JournalScreen));
    });

    testWidgets('a later launch checks and opens the tabs directly', (
      tester,
    ) async {
      final key = await keyStore.read();
      expect(key, isNotNull, reason: 'left by the first launch');

      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));

      expect(find.byType(WelcomeScreen), findsNothing);
      expect(await keyStore.read(), key, reason: 'the key is never replaced');
    });

    // UC-02 on the device: the bundled dataset, the encrypted database and
    // the real time zone channel.
    testWidgets('logs an ingestion from the Journal tab', (tester) async {
      await launchApp(tester);
      await pumpUntilFound(tester, find.byType(JournalScreen));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JournalScreen)),
      );

      await logCatalogDose(tester, l10n, substance: 'Caffeine', dose: '100');

      // Undo deletes it through the real database and says so. The snackbar
      // lasts 5 s of real time, so its action is tapped as soon as it can be
      // hit (it slides in, and the closed route may still be leaving),
      // without settling first (pumpAndSettle can outlast the snackbar).
      final undo = find
          .widgetWithText(SnackBarAction, l10n.logUndo)
          .hitTestable();
      await pollUntilFound(tester, undo);
      expect(find.text(l10n.logSaved), findsOneWidget);
      await tester.tap(undo);
      await tester.pump();
      await pumpUntilFound(tester, find.text(l10n.logUndone));
      expect(find.byType(LogIngestionScreen), findsNothing);
    });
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

  // Registered by AppDelegate.swift and MainActivity.kt
  // (docs/adr/0026-journal-data-layer.md).
  group('device time zone through the real channel', () {
    testWidgets('reports an IANA zone, not the fallback', (_) async {
      final zone = await MethodChannelDeviceTimeZone().current();

      expect(zone.isFallback, isFalse, reason: zone.id);
      initializeTimeZoneDatabase();
      expect(tz.timeZoneDatabase.locations.containsKey(zone.id), isTrue);
    });
  });
}
