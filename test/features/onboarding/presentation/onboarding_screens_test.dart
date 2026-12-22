// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../pump_app.dart';
import '../fake_initialization_ports.dart';

const english = Locale('en', 'US');
const spanish = Locale('es', 'ES');

/// The localized messages for [locale].
Future<AppLocalizations> messages(Locale locale) =>
    AppLocalizations.delegate.load(locale);

/// Runs [body] with semantics enabled, disposing the handle even when an
/// expectation fails (see test/navigation/app_shell_test.dart).
Future<void> withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

Future<void> expectGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

/// A small phone, so 200 % text has to wrap and scroll.
void useSmallPhone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(320, 568)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String path(WidgetTester tester) {
  final router = GoRouter.of(tester.element(find.byType(Navigator).first));
  return router.routerDelegate.currentConfiguration.uri.path;
}

void main() {
  for (final locale in [english, spanish]) {
    for (final textScale in [1.0, 2.0]) {
      final variant = '${locale.languageCode}, ${(textScale * 100).round()} %';

      testWidgets('first launch from welcome to the tabs ($variant)', (
        tester,
      ) async {
        final l10n = await messages(locale);
        final device = FakeDevice();
        useSmallPhone(tester);

        await withSemantics(tester, () async {
          await pumpApp(
            tester,
            locale: locale,
            textScale: textScale,
            ports: FakeInitializationPorts(device),
          );

          // Welcome.
          expect(find.byType(WelcomeScreen), findsOneWidget);
          expect(path(tester), '/welcome');
          expect(find.text(l10n.welcomeTitle), findsOneWidget);
          expect(find.text(l10n.harmReductionNoticeTitle), findsOneWidget);
          expect(find.text(l10n.harmReductionNoticeBody), findsOneWidget);
          expect(
            tester.getSemantics(find.text(l10n.welcomeTitle)),
            isSemantics(isHeader: true),
          );
          expect(
            tester.getSemantics(find.text(l10n.harmReductionNoticeTitle)),
            isSemantics(isHeader: true),
          );
          final continueButton = find.widgetWithText(
            FilledButton,
            l10n.welcomeContinue,
          );
          expect(
            tester.widget<FilledButton>(continueButton).onPressed,
            isNull,
            reason: 'Continue waits for the age confirmation',
          );
          expect(device.keyWrites, 0, reason: 'no key before the welcome');
          await expectGuidelines(tester);

          await tapVisible(tester, find.text(l10n.ageConfirmation));
          expect(
            tester.getSemantics(find.byType(CheckboxListTile)),
            isSemantics(isChecked: true, isEnabled: true),
          );
          await tapVisible(tester, continueButton);

          // Choice.
          expect(find.byType(ChoiceScreen), findsOneWidget);
          expect(path(tester), '/start');
          expect(device.keyWrites, 1);
          final importButton = find.widgetWithText(
            OutlinedButton,
            l10n.importFromJournal,
          );
          expect(tester.widget<OutlinedButton>(importButton).onPressed, isNull);
          expect(find.text(l10n.importAvailableLater), findsOneWidget);
          // The note is read with the disabled button, as one node.
          final importNode = tester.getSemantics(
            find.text(l10n.importAvailableLater),
          );
          expect(
            importNode.getSemanticsData().label,
            allOf(
              contains(l10n.importFromJournal),
              contains(l10n.importAvailableLater),
            ),
          );
          expect(
            importNode,
            isSemantics(
              isButton: true,
              hasEnabledState: true,
              isEnabled: false,
            ),
          );
          expect(
            tester.getSemantics(find.text(l10n.choiceTitle)),
            isSemantics(isHeader: true),
          );
          await expectGuidelines(tester);

          await tapVisible(tester, find.text(l10n.startFresh));

          // The tabs.
          expect(find.byType(JournalScreen), findsOneWidget);
          expect(path(tester), '/journal');
          expect(device.onboardingDone, isTrue);
          expect(tester.takeException(), isNull);
        });
      });

      testWidgets('every failure has its message, with a retry only where '
          'it can help ($variant)', (tester) async {
        final l10n = await messages(locale);
        useSmallPhone(tester);
        final failures = <InitializationFailure, String>{
          const KeyStoreUnavailable('x'): l10n.setupFailureKeyStore,
          const KeyMissingForExistingDatabase(): l10n.setupFailureKeyMissing,
          const StoredKeyMalformed(): l10n.setupFailureKeyMalformed,
          const BackupExclusionFailed('x'): l10n.setupFailureBackup,
          const DatabaseUnreadable('x'): l10n.setupFailureDatabaseUnreadable,
          const DatabaseFromNewerApp('x'): l10n.setupFailureDatabaseNewer,
          const BundledDatasetInvalid('x'): l10n.setupFailureDataset,
          const StorageFailed('x'): l10n.setupFailureStorage,
          const WorkStillRunning(): l10n.setupFailureWorkRunning,
        };

        await withSemantics(tester, () async {
          for (final MapEntry(key: failure, value: message)
              in failures.entries) {
            await pumpApp(
              tester,
              locale: locale,
              textScale: textScale,
              ports: FakeInitializationPorts(
                FakeDevice.onboarded(),
                failures: {PortOp.openDatabase: failure},
              ),
            );

            expect(find.byType(SetupScreen), findsOneWidget);
            expect(path(tester), '/setup');
            expect(find.text(l10n.setupFailedTitle), findsOneWidget);
            expect(find.text(message), findsOneWidget, reason: failure.kind);
            expect(
              find.text(l10n.setupRetry),
              failure.canRetry ? findsOneWidget : findsNothing,
              reason: failure.kind,
            );
            await expectGuidelines(tester);
            expect(tester.takeException(), isNull);
          }
        });
      });
    }
  }

  testWidgets('a key store failure is retried from the screen', (tester) async {
    final l10n = await messages(english);
    final ports = FakeInitializationPorts(
      FakeDevice(),
      failures: {PortOp.createKey: const KeyStoreUnavailable('locked')},
    );
    await pumpApp(tester, ports: ports);
    await tapVisible(tester, find.text(l10n.ageConfirmation));
    await tapVisible(tester, find.text(l10n.welcomeContinue));
    expect(find.text(l10n.setupFailureKeyStore), findsOneWidget);

    ports.failures.clear();
    await tapVisible(tester, find.text(l10n.setupRetry));

    expect(find.byType(ChoiceScreen), findsOneWidget);
  });

  testWidgets('shows progress while the check runs, then the tabs', (
    tester,
  ) async {
    final l10n = await messages(spanish);
    final gate = Completer<void>();

    await withSemantics(tester, () async {
      await pumpApp(
        tester,
        locale: spanish,
        settle: false,
        ports: FakeInitializationPorts(
          FakeDevice.onboarded(),
          pauses: {PortOp.openDatabase: gate.future},
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(l10n.setupInProgress)),
        isSemantics(label: l10n.setupInProgress, isLiveRegion: true),
      );

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.byType(JournalScreen), findsOneWidget);
    });
  });

  testWidgets('the welcome screen uses the light theme with the system', (
    tester,
  ) async {
    await withSemantics(tester, () async {
      await pumpApp(
        tester,
        brightness: Brightness.light,
        ports: FakeInitializationPorts(FakeDevice()),
      );

      expect(find.byType(WelcomeScreen), findsOneWidget);
      await expectGuidelines(tester);
    });
  });

  testWidgets('no tab can be opened before the onboarding is done', (
    tester,
  ) async {
    await pumpApp(tester, ports: FakeInitializationPorts(FakeDevice()));

    GoRouter.of(tester.element(find.byType(WelcomeScreen))).go('/settings');
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(path(tester), '/welcome');
  });
}
