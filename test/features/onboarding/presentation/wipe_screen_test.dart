// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/notification_history.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/domain/data_wipe.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../pump_app.dart';
import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import '../fake_initialization_ports.dart';

const english = Locale('en', 'US');
const spanish = Locale('es', 'ES');

/// The wipe of all data on screen (docs/SPEC.md, UC-14;
/// docs/adr/0043-wiping-all-data.md, "The screen").
void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<AppLocalizations> messages(Locale locale) =>
      AppLocalizations.delegate.load(locale);

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Opens the wipe from Settings, on [ports].
  Future<AppLocalizations> openFromSettings(
    WidgetTester tester,
    FakeInitializationPorts ports, {
    Locale locale = english,
    double textScale = 1,
    List<Override> overrides = const [],
  }) async {
    await pumpAppWithDatabase(
      tester,
      db: db,
      ports: ports,
      locale: locale,
      textScale: textScale,
      overrides: overrides,
    );
    final l10n = await messages(locale);
    GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
    await tester.pumpAndSettle();
    final entry = find.widgetWithText(ListTile, l10n.settingsWipe);
    await tester.scrollUntilVisible(entry, 200);
    await tapVisible(tester, entry);
    expect(find.byType(WipeScreen), findsOneWidget);
    return l10n;
  }

  /// Holds the button and types the word; the caller starts the wipe.
  Future<void> confirm(WidgetTester tester, AppLocalizations l10n) async {
    final hold = find.text(l10n.wipeHoldAction);
    await tester.ensureVisible(hold);
    await tester.pumpAndSettle();
    await tester.longPress(hold);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), l10n.wipeConfirmationWord);
    await tester.pumpAndSettle();
  }

  Finder deleteButton(AppLocalizations l10n) =>
      find.widgetWithText(FilledButton, l10n.wipeAction);

  /// Checks the guidelines with everything on screen: a button cut short by
  /// the edge of the scroll view would count as too small.
  Future<void> expectGuidelines(WidgetTester tester) async {
    final size = tester.view.physicalSize;
    tester.view.physicalSize = Size(size.width, 6000);
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  void useSmallPhone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final locale in [english, spanish]) {
    for (final textScale in [1.0, 2.0]) {
      appTest('from Settings to the welcome screen (${locale.languageCode}, '
          '${(textScale * 100).round()} %)', (tester) async {
        final device = FakeDevice.onboarded()..privateFiles = true;
        useSmallPhone(tester);
        final handle = tester.ensureSemantics();
        try {
          final l10n = await openFromSettings(
            tester,
            FakeInitializationPorts(device),
            locale: locale,
            textScale: textScale,
          );
          for (final text in [
            l10n.wipeIntro,
            l10n.wipeDeletedJournal,
            l10n.wipeDeletedSettings,
            l10n.wipeDeletedKey,
            l10n.wipeDeletedFiles,
            l10n.wipeKeptExports,
            l10n.wipeKeptTraces,
            l10n.wipeKeptSystemFiles,
            l10n.wipeKeptPowerLoss,
          ]) {
            expect(find.text(text), findsOneWidget);
          }
          expect(find.text(l10n.notificationHistoryNote), findsNothing);
          for (final heading in [
            l10n.wipeDeletedTitle,
            l10n.wipeKeptTitle,
            l10n.wipeExportTitle,
            l10n.wipeConfirmTitle,
          ]) {
            expect(
              tester.getSemantics(find.text(heading)),
              isSemantics(isHeader: true),
            );
          }
          expect(find.byType(TextField), findsNothing);
          await expectGuidelines(tester);

          // A tap is not enough, and says so.
          await tapVisible(tester, find.text(l10n.wipeHoldAction));
          expect(find.text(l10n.wipeHoldReminder), findsOneWidget);
          expect(find.byType(TextField), findsNothing);

          await confirm(tester, l10n);
          for (final (typed, enabled) in [
            ('', false),
            (l10n.wipeConfirmationWord.substring(1), false),
            ('${l10n.wipeConfirmationWord} ', false),
            (l10n.wipeConfirmationWord.toLowerCase(), true),
            (l10n.wipeConfirmationWord, true),
          ]) {
            await tester.enterText(find.byType(TextField), typed);
            await tester.pumpAndSettle();
            expect(
              tester.widget<FilledButton>(deleteButton(l10n)).enabled,
              enabled,
              reason: '"$typed"',
            );
          }
          await expectGuidelines(tester);
          // The help is on screen, and part of the field for a screen reader.
          expect(find.text(l10n.wipeTypeHelper), findsOneWidget);
          expect(
            tester.getSemantics(find.byType(EditableText)),
            isSemantics(isTextField: true, hint: l10n.wipeTypeHelper),
          );
          expect(device.hasKey && device.hasDatabase, isTrue);

          await tapVisible(tester, deleteButton(l10n));

          expect(find.byType(WelcomeScreen), findsOneWidget);
          expect(find.byType(WipeScreen), findsNothing);
          expect(find.text(l10n.wipeCompletedTitle), findsOneWidget);
          expect(find.text(l10n.wipeCompletedBody), findsOneWidget);
          await expectGuidelines(tester);
          expect(device.hasKey || device.hasDatabase, isFalse);
          expect(device.privateFiles || device.wipePending, isFalse);

          await tapVisible(tester, find.text(l10n.ageConfirmation));
          await tapVisible(tester, find.text(l10n.welcomeContinue));
          expect(find.byType(ChoiceScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          handle.dispose();
        }
      });
    }

    appTest('a cancelled wipe says once, over the tabs, that nothing was '
        'deleted (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded();
      final l10n = await openFromSettings(
        tester,
        FakeInitializationPorts(
          device,
          failures: {PortOp.deleteKey: const KeyStoreUnavailable('locked')},
        ),
        locale: locale,
      );
      await confirm(tester, l10n);
      await tapVisible(tester, deleteButton(l10n));

      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(find.text(l10n.wipeCancelledTitle), findsOneWidget);
      expect(find.text(l10n.wipeCancelledBody), findsOneWidget);
      expect(find.byType(WipeScreen), findsNothing);
      expect(device.hasKey && device.hasDatabase, isTrue);

      await tapVisible(
        tester,
        find.descendant(of: dialog, matching: find.byType(TextButton)),
      );
      expect(dialog, findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    appTest(
      'a wipe that fails while the database closes, in the session of the '
      'onboarding, still warns about the journal (${locale.languageCode})',
      (tester) async {
        final device = FakeDevice();
        final ports = FakeInitializationPorts(device);
        await pumpAppWithDatabase(tester, db: db, ports: ports, locale: locale);
        final l10n = await messages(locale);
        await tapVisible(tester, find.text(l10n.ageConfirmation));
        await tapVisible(tester, find.text(l10n.welcomeContinue));
        await tapVisible(tester, find.text(l10n.startFresh));
        expect(find.byType(NavigationBar), findsOneWidget);

        ports.failures[PortOp.closeDatabase] = const StorageFailed('x');
        ports.failures[PortOp.openDatabase] = const StorageFailed('x');
        GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
        await tester.pumpAndSettle();
        final entry = find.widgetWithText(ListTile, l10n.settingsWipe);
        await tester.scrollUntilVisible(entry, 200);
        await tapVisible(tester, entry);
        await confirm(tester, l10n);
        await tapVisible(tester, deleteButton(l10n));

        expect(find.byType(SetupScreen), findsOneWidget);
        expect(device.hasKey && device.hasDatabase, isTrue);
        expect(find.text(l10n.setupStorageGiveUp), findsOneWidget);
        expect(find.text(l10n.setupStorageWipeLeft), findsNothing);
      },
    );

    appTest('an unfinished wipe says so, and a retry that finishes it says '
        'that too (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded();
      final ports = FakeInitializationPorts(
        device,
        failures: {PortOp.deletePrivateFiles: const StorageFailed('busy')},
      );
      final l10n = await openFromSettings(tester, ports, locale: locale);
      await confirm(tester, l10n);
      await tapVisible(tester, deleteButton(l10n));

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.text(l10n.wipeUnfinishedTitle), findsOneWidget);
      expect(find.text(l10n.wipeUnfinishedBody), findsOneWidget);
      expect(find.text(l10n.setupFailureStorage), findsOneWidget);
      expect(find.text(l10n.setupFailedTitle), findsNothing);
      expect(find.text(l10n.wipeCompletedTitle), findsNothing);
      expect(device.wipePending, isTrue);

      ports.failures.clear();
      await tapVisible(tester, find.text(l10n.setupRetry));
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text(l10n.wipeCompletedTitle), findsOneWidget);
    });

    for (final (remains, title, body) in [
      (
        WidgetRemains.file,
        (AppLocalizations l10n) => l10n.wipeWidgetFileLeftTitle,
        (AppLocalizations l10n) => l10n.wipeWidgetFileLeftBody,
      ),
      (
        WidgetRemains.drawing,
        (AppLocalizations l10n) => l10n.wipeWidgetDrawingLeftTitle,
        (AppLocalizations l10n) => l10n.wipeWidgetDrawingLeftBody,
      ),
    ]) {
      appTest(
        'a wipe that may leave the ${remains.name} of a widget never says '
        'that everything was deleted (${locale.languageCode})',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            final device = FakeDevice.onboarded()..widgetRemains = remains;
            final l10n = await openFromSettings(
              tester,
              FakeInitializationPorts(device),
              locale: locale,
            );
            await confirm(tester, l10n);
            await tapVisible(tester, deleteButton(l10n));

            expect(find.byType(WelcomeScreen), findsOneWidget);
            expect(find.text(title(l10n)), findsOneWidget);
            expect(find.text(body(l10n)), findsOneWidget);
            expect(find.text(l10n.wipeCompletedTitle), findsNothing);
            await expectGuidelines(tester);

            // The next start, had the app been killed before that was drawn.
            await tester.pumpWidget(const SizedBox());
            await pumpApp(
              tester,
              ports: FakeInitializationPorts(device),
              locale: locale,
            );
            expect(find.byType(WelcomeScreen), findsOneWidget);
            expect(find.text(title(l10n)), findsOneWidget);
          } finally {
            handle.dispose();
          }
        },
      );
    }

    appTest('where no app can clear the notification history, the screen and '
        'the outcome say so (${locale.languageCode})', (tester) async {
      final l10n = await openFromSettings(
        tester,
        FakeInitializationPorts(FakeDevice.onboarded()),
        locale: locale,
        overrides: [
          notificationHistoryStaysProvider.overrideWith((ref) async => true),
        ],
      );
      expect(find.text(l10n.notificationHistoryNote), findsOneWidget);
      await confirm(tester, l10n);
      await tapVisible(tester, deleteButton(l10n));
      expect(
        find.text('${l10n.wipeCompletedBody} ${l10n.notificationHistoryNote}'),
        findsOneWidget,
      );
    });

    appTest('a wipe that could not change the icon back says so, next to what '
        'was deleted (${locale.languageCode})', (tester) async {
      for (final left in WidgetRemains.values) {
        final l10n = await openFromSettings(
          tester,
          FakeInitializationPorts(
            FakeDevice.onboarded()..widgetRemains = left,
            failures: {PortOp.resetAppIcon: const StorageFailed('refused')},
          ),
          locale: locale,
        );
        await confirm(tester, l10n);
        await tapVisible(tester, deleteButton(l10n));

        final (title, body) = switch (left) {
          WidgetRemains.none => (
            l10n.wipeCompletedTitle,
            l10n.wipeCompletedBody,
          ),
          WidgetRemains.file => (
            l10n.wipeWidgetFileLeftTitle,
            l10n.wipeWidgetFileLeftBody,
          ),
          WidgetRemains.drawing => (
            l10n.wipeWidgetDrawingLeftTitle,
            l10n.wipeWidgetDrawingLeftBody,
          ),
        };
        expect(find.text(title), findsOneWidget);
        expect(find.text('$body ${l10n.wipeIconLeftNote}'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    for (final (name, device) in [
      ('lost', () => FakeDevice(hasDatabase: true, onboardingDone: true)),
      (
        'damaged',
        () => FakeDevice(
          hasKey: true,
          keyMalformed: true,
          hasDatabase: true,
          onboardingDone: true,
        ),
      ),
      (
        'rejected',
        () => FakeDevice(
          hasKey: true,
          hasDatabase: true,
          databaseUnreadable: true,
          onboardingDone: true,
        ),
      ),
    ]) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets(
          'a $name key offers the retry, then the wipe, with the same '
          'confirmation and no export (${locale.languageCode}, '
          '${(textScale * 100).round()} %)',
          (tester) async {
            final l10n = await messages(locale);
            final fake = device();
            useSmallPhone(tester);
            final handle = tester.ensureSemantics();
            await pumpApp(
              tester,
              locale: locale,
              textScale: textScale,
              ports: FakeInitializationPorts(fake),
            );
            expect(find.byType(SetupScreen), findsOneWidget);
            for (final text in [
              l10n.unreadableOfferBody,
              l10n.unreadableNoRecovery,
              l10n.unreadableNoUndo,
              l10n.unreadableImportLater,
            ]) {
              expect(find.text(text), findsOneWidget);
            }
            expect(
              tester.getSemantics(find.text(l10n.unreadableOfferTitle)),
              isSemantics(isHeader: true),
            );
            expect(
              find.widgetWithText(FilledButton, l10n.setupRetry),
              findsOneWidget,
            );
            expect(
              tester.getTopLeft(find.text(l10n.setupRetry)).dy,
              lessThan(
                tester.getTopLeft(find.text(l10n.unreadableOfferTitle)).dy,
              ),
            );
            await expectGuidelines(tester);
            handle.dispose();

            await tapVisible(tester, find.text(l10n.setupRetry));
            expect(find.byType(SetupScreen), findsOneWidget);
            expect(fake.hasDatabase, isTrue);

            await tapVisible(tester, find.text(l10n.settingsWipe));
            expect(find.byType(WipeScreen), findsOneWidget);
            expect(find.text(l10n.wipeExportUnavailable), findsOneWidget);
            expect(find.text(l10n.unreadableImportLater), findsOneWidget);
            expect(find.text(l10n.wipeExportAction), findsNothing);
            await confirm(tester, l10n);
            expect(fake.hasDatabase, isTrue);
            await tapVisible(tester, deleteButton(l10n));

            expect(find.byType(WelcomeScreen), findsOneWidget);
            expect(find.byType(WipeScreen), findsNothing);
            expect(find.text(l10n.wipeCompletedTitle), findsOneWidget);
            expect(fake.hasDatabase || fake.hasKey, isFalse);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('no other failure offers the wipe', (tester) async {
    final l10n = await messages(english);
    for (final failure in <InitializationFailure>[
      const KeyStoreUnavailable('x'),
      const BackupExclusionFailed('x'),
      const DatabaseFromNewerApp('x'),
      const BundledDatasetInvalid('x'),
      const StorageFailed('x'),
      const WorkStillRunning(),
      const WidgetFileOutOfReach(),
    ]) {
      await pumpApp(
        tester,
        ports: FakeInitializationPorts(
          FakeDevice.onboarded(),
          failures: {PortOp.openDatabase: failure},
        ),
      );
      expect(find.text(l10n.setupFailedTitle), findsOneWidget);
      expect(find.text(l10n.settingsWipe), findsNothing, reason: failure.kind);
      expect(find.text(l10n.unreadableOfferTitle), findsNothing);
    }
  });

  testWidgets('a wipe that could not start on a device without its key says '
      'that it did not finish, and offers it again', (tester) async {
    final l10n = await messages(english);
    await pumpApp(
      tester,
      ports: FakeInitializationPorts(
        FakeDevice(hasDatabase: true, onboardingDone: true),
        failures: {PortOp.markWipePending: const StorageFailed('full')},
      ),
    );
    await tapVisible(tester, find.text(l10n.settingsWipe));
    await confirm(tester, l10n);
    await tapVisible(tester, deleteButton(l10n));

    expect(find.text(l10n.wipeUnfinishedTitle), findsOneWidget);
    expect(
      find.text('${l10n.wipeUnfinishedBody} ${l10n.wipeUnfinishedAdvice}'),
      findsOneWidget,
    );
    expect(find.text(l10n.setupFailureKeyMissing), findsOneWidget);
    expect(find.text(l10n.settingsWipe), findsOneWidget);
  });

  testWidgets('a start that cannot tell whether a wipe is pending never '
      'speaks of one', (tester) async {
    final l10n = await messages(english);
    await pumpApp(
      tester,
      ports: FakeInitializationPorts(
        FakeDevice.onboarded(),
        failures: {PortOp.isWipePending: const StorageFailed('no directory')},
      ),
    );
    expect(find.text(l10n.setupFailedTitle), findsOneWidget);
    expect(find.text(l10n.setupFailureStorage), findsOneWidget);
    expect(find.text(l10n.wipeUnfinishedTitle), findsNothing);
    expect(find.text(l10n.wipeUnfinishedBody), findsNothing);
  });

  for (final locale in [english, spanish]) {
    /// Confirms the wipe on the failure screen of a lost key, after [change].
    Future<AppLocalizations> wipeAfter(
      WidgetTester tester,
      FakeDevice device,
      void Function(FakeInitializationPorts ports) change,
    ) async {
      final ports = FakeInitializationPorts(device);
      await pumpAppWithDatabase(tester, db: db, ports: ports, locale: locale);
      final l10n = await messages(locale);
      await tapVisible(tester, find.text(l10n.settingsWipe));
      await confirm(tester, l10n);
      change(ports);
      await tapVisible(tester, deleteButton(l10n));
      return l10n;
    }

    appTest('a key that is back before the wipe opens the journal and says '
        'why (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded()..hasKey = false;
      final l10n = await wipeAfter(tester, device, (_) => device.hasKey = true);

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.wipeCancelledTitle), findsOneWidget);
      expect(find.text(l10n.wipeKeyRecoveredBody), findsOneWidget);
      expect(device.hasDatabase, isTrue);
    });

    appTest('a database that can be read again before the wipe opens the '
        'journal and says why (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final l10n = await wipeAfter(
        tester,
        device,
        (_) => device.databaseUnreadable = false,
      );

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.wipeCancelledTitle), findsOneWidget);
      expect(
        find.text(
          '${l10n.unreadableNotConfirmedBody} '
          '${l10n.unreadableNotConfirmedAdvice}',
        ),
        findsOneWidget,
      );
      expect(device.hasKey && device.hasDatabase, isTrue);
    });

    appTest('a key store that stops answering about an unreadable database '
        'is what the message names (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final l10n = await wipeAfter(
        tester,
        device,
        (ports) => ports.failures[PortOp.storedKeyState] =
            const KeyStoreUnavailable('locked'),
      );

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.text(l10n.wipeKeyUnknownBody), findsOneWidget);
      expect(
        find.textContaining(l10n.unreadableNotConfirmedBody),
        findsNothing,
      );
      expect(device.hasKey && device.hasDatabase, isTrue);
    });

    appTest('a database that never opens and is never confirmed unreadable '
        'says what is left to do (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded()
        ..databaseUnreadable = true
        ..unreadableConfirmed = false;
      final l10n = await wipeAfter(tester, device, (_) {});

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.text(l10n.wipeCancelledTitle), findsOneWidget);
      expect(
        find.text(
          '${l10n.unreadableNotConfirmedBody} '
          '${l10n.unreadableNotConfirmedAdvice}',
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.setupFailureDatabaseUnreadable), findsOneWidget);
      expect(find.text(l10n.setupRetry), findsOneWidget);
      expect(device.hasKey && device.hasDatabase, isTrue);
    });

    appTest('a storage failure after a wipe that was not confirmed says how to '
        'give the journal up once, under the retry (${locale.languageCode})', (
      tester,
    ) async {
      final device = FakeDevice.onboarded()..databaseUnreadable = true;
      final l10n = await wipeAfter(tester, device, (ports) {
        device.databaseUnreadable = false;
        ports.failures[PortOp.openDatabase] = const StorageFailed('x');
      });

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.text(l10n.unreadableNotConfirmedBody), findsOneWidget);
      expect(
        find.textContaining(l10n.unreadableNotConfirmedAdvice),
        findsNothing,
      );
      expect(
        tester.getTopLeft(find.text(l10n.setupStorageGiveUp)).dy,
        greaterThan(tester.getBottomLeft(find.text(l10n.setupRetry)).dy),
      );
    });

    appTest('a key store that stops answering before the wipe deletes nothing '
        'and says why (${locale.languageCode})', (tester) async {
      final device = FakeDevice.onboarded()..hasKey = false;
      final l10n = await wipeAfter(
        tester,
        device,
        (ports) => ports.failures[PortOp.storedKeyState] =
            const KeyStoreUnavailable('locked'),
      );

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.text(l10n.setupFailedTitle), findsOneWidget);
      expect(find.text(l10n.wipeCancelledTitle), findsOneWidget);
      expect(find.text(l10n.wipeKeyUnknownBody), findsOneWidget);
      expect(device.hasDatabase, isTrue);
    });
  }

  testWidgets('a start that finds a wipe it cannot finish says so', (
    tester,
  ) async {
    final l10n = await messages(english);
    await pumpApp(
      tester,
      ports: FakeInitializationPorts(
        FakeDevice(hasDatabase: true, wipePending: true),
        failures: {PortOp.deletePrivateFiles: const StorageFailed('busy')},
      ),
    );
    expect(find.text(l10n.wipeUnfinishedTitle), findsOneWidget);
    expect(find.text(l10n.setupFailedTitle), findsNothing);
  });

  testWidgets('a start that fails after a completed wipe does not call it '
      'unfinished', (tester) async {
    final l10n = await messages(english);
    final ports = FakeInitializationPorts(
      FakeDevice(hasDatabase: true, onboardingDone: true),
    );
    await pumpApp(tester, ports: ports);
    ports.crashAfter = PortOp.databaseExists;
    await tapVisible(tester, find.text(l10n.settingsWipe));
    await confirm(tester, l10n);
    await tapVisible(tester, deleteButton(l10n));

    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.text(l10n.wipeCompletedTitle), findsOneWidget);
    expect(find.text(l10n.wipeUnfinishedTitle), findsNothing);
  });

  appTest('shows the progress, and Back does not leave it', (tester) async {
    final gate = Completer<void>();
    final l10n = await openFromSettings(
      tester,
      FakeInitializationPorts(
        FakeDevice.onboarded(),
        pauses: {PortOp.deletePrivateFiles: gate.future},
      ),
    );
    await confirm(tester, l10n);
    await tester.ensureVisible(deleteButton(l10n));
    await tester.pumpAndSettle();
    await tester.tap(deleteButton(l10n));
    // The indicator never settles.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(WipeScreen), findsNothing);
    expect(find.text(l10n.wipeInProgress), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call.method);
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls, isNot(contains('SystemNavigator.pop')));
    expect(find.text(l10n.wipeInProgress), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  appTest('Back before the last button deletes nothing', (tester) async {
    final ports = FakeInitializationPorts(FakeDevice.onboarded());
    final l10n = await openFromSettings(tester, ports);
    await confirm(tester, l10n);
    ports.calls.clear();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(WipeScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(ports.calls, isEmpty);
  });

  group('whoever cannot hold the button', () {
    appTest('activates it once with a screen reader or a switch, and still '
        'types the word', (tester) async {
      final device = FakeDevice.onboarded();
      final handle = tester.ensureSemantics();
      try {
        final l10n = await openFromSettings(
          tester,
          FakeInitializationPorts(device),
        );
        await tester.ensureVisible(find.text(l10n.wipeHoldAction));
        await tester.pumpAndSettle();
        final node = find.semantics.byLabel(l10n.wipeHoldAction);
        expect(
          node.evaluate().single,
          isSemantics(
            isButton: true,
            isEnabled: true,
            hasTapAction: true,
            hasLongPressAction: true,
            hint: l10n.wipeHoldHint,
          ),
        );
        tester.semantics.tap(node);
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester.widget<FilledButton>(deleteButton(l10n)).enabled,
          isFalse,
        );
        expect(device.hasKey, isTrue);
      } finally {
        handle.dispose();
      }
    });

    appTest('activates it once with a keyboard', (tester) async {
      final l10n = await openFromSettings(
        tester,
        FakeInitializationPorts(FakeDevice.onboarded()),
      );
      final label = find.text(l10n.wipeHoldAction);
      await tester.ensureVisible(label);
      Focus.of(tester.element(label)).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text(l10n.wipeHoldReminder), findsNothing);
    });
  });
}
