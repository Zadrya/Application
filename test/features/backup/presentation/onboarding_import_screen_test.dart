// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/import_questions.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/backup/presentation/onboarding_import_on_tabs.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../journal/data/journal_test_support.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../../settings/settings_test_support.dart';
import '../fake_export.dart';
import '../fake_import_flow.dart';

/// The import screens in the first launch (UC-01;
/// docs/adr/0051-onboarding-import.md, "The screens"), over a flow that shows
/// what the test says and the real launch controller.
void main() {
  late AppDatabase db;
  late FakeImportFlow flow;
  late FakeSecureScreen secure;

  setUpAll(initializeTimeZoneDatabase);
  setUp(() {
    db = openTestDatabase();
    flow = FakeImportFlow();
    secure = FakeSecureScreen();
  });
  tearDown(() => db.close());

  const cancelled = 'Import cancelled. Nothing in your journal was changed.';
  final summaryScreen = find.byType(OnboardingImportSummaryScreen);

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Navigator).first));

  /// Opens the import of the first launch and moves it to [state].
  Future<ProviderContainer> openAt(
    WidgetTester tester, [
    ImportFlowState? state,
    FakeInitializationPorts? ports,
  ]) async {
    await openOnboardingImport(
      tester,
      db: db,
      flow: flow,
      secure: secure,
      ports: ports,
    );
    if (state != null) flow.show(state);
    await passTransition(tester);
    return containerOf(tester);
  }

  /// Everything fits on the screen, so that no finder misses what is below.
  void useTallScreen(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(400, 5000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump();
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (what, plan, namesHidden) in [
      ('Zadrya', planOf(file: fileJournal), false),
      ('Zadrya', planOf(file: fileWithSettings), true),
      ('PsychonautWiki Journal', pwjPlan(), false),
    ]) {
      appTest('the preview of a $what file offers no replace and says before '
          'the confirmation that settings are left out'
          '${namesHidden ? ', but for the hidden names' : ''} '
          '(${locale.languageCode})', (tester) async {
        useTallScreen(tester);
        final l10n = await AppLocalizations.delegate.load(locale);
        await openOnboardingImport(tester, db: db, flow: flow, locale: locale);
        flow.show(ImportFlowPreview(plan));
        await tester.pumpAndSettle();

        expect(find.text(l10n.importModeTitle), findsNothing);
        expect(find.text(l10n.importModeReplace), findsNothing);
        expect(find.byType(RadioListTile<ImportMode>), findsNothing);
        expect(find.text(l10n.importSettingsLeft), findsNothing);
        final notice = find.text(
          namesHidden
              ? l10n.onboardingImportNamesHidden
              : l10n.onboardingImportSettings,
        );
        final confirm = find.text(l10n.importConfirmMerge);
        expect(
          tester.getBottomLeft(notice).dy,
          lessThan(tester.getTopLeft(confirm).dy),
        );
        await tester.tap(confirm);
        expect(flow.confirmed, hasLength(1));
      });
    }
  }

  appTest('a question can be asked before there is a journal to read names '
      'from', (tester) async {
    useTallScreen(tester);
    await openOnboardingImport(tester, db: null, flow: flow);
    flow.show(
      ImportFlowPreview(planOf(device: plannedJournal, file: takenJournal)),
    );
    await passTransition(tester);
    expect(tester.takeException(), isNull);
    expect(containerOf(tester).read(customSubstancesProvider).hasError, isTrue);
    expect(find.byType(ImportQuestionCard), findsNWidgets(2));
  });

  group('the password screen', () {
    const password = ImportFlowPassword(attemptsLeft: 3);

    appTest('opens by itself and is protected until it is gone', (
      tester,
    ) async {
      await openAt(tester);
      expect(secure.users, 0);
      flow.show(password);
      await passTransition(tester);
      expect(find.byType(ImportPasswordScreen), findsOneWidget);
      expect(secure.users, 1);
      flow.show(const ImportFlowDecrypting());
      await passTransition(tester);
      expect(secure.users, 1);
      flow.show(ImportFlowPreview(planOf(file: fileJournal)));
      await tester.pumpAndSettle();
      expect(find.byType(ImportPasswordScreen), findsNothing);
      expect(secure.users, 0);
      expect(flow.cancels, 0);
    });

    appTest('is left with Back: the import is over, and another Back is the '
        'choice', (tester) async {
      await openAt(tester, password);
      await back(tester);
      expect(flow.cancels, 1);
      expect(secure.users, 1, reason: 'until its animation ends');
      await tester.pumpAndSettle();
      expect(secure.users, 0);
      expect(find.byType(ImportScreen), findsOneWidget);
      await back(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceScreen), findsOneWidget);
      expect(find.byType(ImportScreen), findsNothing);
    });

    appTest('goes with its protection when the launch moves on', (
      tester,
    ) async {
      final container = await openAt(tester, password);
      await launchInRealTime(
        tester,
        container,
        container.read(launchControllerProvider.notifier).startFresh,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ImportPasswordScreen), findsNothing);
      expect(find.byType(JournalScreen), findsOneWidget);
      expect(secure.users, 0);
      expect(find.text(cancelled), findsNothing);
      expect(summaryScreen, findsNothing);
    });
  });

  group('leaving', () {
    for (final state in <ImportFlowState>[
      const ImportFlowPicking(),
      const ImportFlowReading(),
      const ImportFlowPlanning(ImportMode.merge),
      ImportFlowPreview(planOf(file: fileJournal)),
    ]) {
      appTest('at ${state.runtimeType} cancels at once and returns to the '
          'choice', (tester) async {
        final container = await openAt(tester, state);
        expect(flow.cancels, 0);
        await back(tester);
        expect(find.byType(ImportScreen), findsOneWidget, reason: 'leaving');
        expect(flow.cancels, 1);
        await tester.pumpAndSettle();
        expect(find.byType(ImportScreen), findsNothing);
        expect(find.byType(ChoiceScreen), findsOneWidget);
        expect(container.read(launchControllerProvider), isA<LaunchChoice>());
      });
    }

    appTest('a write that is taken back says that it was cancelled', (
      tester,
    ) async {
      await openAt(tester, const ImportFlowWriting(ImportMode.merge));
      await back(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceScreen), findsOneWidget);
      expect(find.text(cancelled), findsOneWidget);
    });

    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('Back', back),
      ('Cancel', (tester) => tester.tap(find.text('Cancel'))),
    ]) {
      appTest('too late with $how shows the summary, and never says that it '
          'was cancelled', (tester) async {
        final cancelling = flow.cancelling = Completer<void>();
        final container = await openAt(
          tester,
          const ImportFlowWriting(ImportMode.merge),
        );
        await leave(tester);
        await tester.pump();
        expect(flow.cancels, 1);
        await launchInRealTime(
          tester,
          container,
          () => commitOnboardingImport(container),
        );
        cancelling.complete();
        await tester.pumpAndSettle();
        expect(find.text(cancelled), findsNothing);
        expect(summaryScreen, findsOneWidget);
        expect(find.text('The file is in your journal'), findsOneWidget);
      });
    }
  });

  appTest('once written, never goes back to its start on the way to the '
      'tabs', (tester) async {
    final container = await openAt(
      tester,
      const ImportFlowWriting(ImportMode.merge),
    );
    await launchInRealTime(
      tester,
      container,
      () => commitOnboardingImport(container),
    );
    flow.show(const ImportFlowIdle());
    for (var i = 0; i < 40; i++) {
      expect(find.text('Choose a file'), findsNothing, reason: 'frame $i');
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(summaryScreen, findsOneWidget);
    expect(find.text(cancelled), findsNothing);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (what, file, namesHidden) in [
      ('hides names', fileWithSettings, true),
      ('does not', fileJournal, false),
    ]) {
      appTest('the summary of a file that $what says so '
          '(${locale.languageCode})', (tester) async {
        useTallScreen(tester);
        await openOnboardingImport(tester, db: db, flow: flow, locale: locale);
        await passTransition(tester);
        final container = containerOf(tester);
        await launchInRealTime(
          tester,
          container,
          () => commitOnboardingImport(container, file: file),
        );
        await tester.pumpAndSettle();
        final l10n = AppLocalizations.of(tester.element(summaryScreen));
        expect(
          find.text(l10n.onboardingImportNamesHidden),
          namesHidden ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(l10n.onboardingImportSettings),
          namesHidden ? findsNothing : findsOneWidget,
        );
      });
    }
  }

  appTest('the summary is shown once, says again that settings are left out '
      'and offers no other import', (tester) async {
    useTallScreen(tester);
    final container = await openAt(tester);
    await launchInRealTime(
      tester,
      container,
      () => commitOnboardingImport(container),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Settings are not imported'), findsOneWidget);
    expect(find.text('Choose another file'), findsNothing);
    expect(container.read(lastOnboardingImportProvider), isNull);

    // Read when it appears.
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('The file is in your journal')),
      isSemantics(isLiveRegion: true),
    );
    handle.dispose();

    await back(tester);
    await tester.pumpAndSettle();
    expect(summaryScreen, findsNothing);
    expect(find.byType(JournalScreen), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Journal'),
      ),
    );
    await tester.pumpAndSettle();
    expect(summaryScreen, findsNothing);
  });

  appTest('a last step that fails says that the import is saved, and the '
      'retry opens the tabs with the summary', (tester) async {
    final ports = FakeInitializationPorts(
      FakeDevice(),
      failures: {PortOp.clearOnboardingPending: const StorageFailed('x')},
    );
    final container = await openAt(
      tester,
      const ImportFlowWriting(ImportMode.merge),
      ports,
    );
    await launchInRealTime(
      tester,
      container,
      () => commitOnboardingImport(container),
    );
    flow.show(const ImportFlowIdle());
    await tester.pumpAndSettle();
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.textContaining('Your import is saved'), findsOneWidget);
    expect(find.textContaining('nothing is imported twice'), findsOneWidget);
    // There is a journal now.
    expect(find.textContaining('may still be intact'), findsOneWidget);
    expect(find.text(cancelled), findsNothing);
    expect(summaryScreen, findsNothing);
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.textContaining('Your import is saved')),
      isSemantics(isLiveRegion: true),
    );
    handle.dispose();

    ports.failures.clear();
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(summaryScreen, findsOneWidget);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    for (final scale in [1.0, 2.0]) {
      appTest('every new part meets the guidelines (${locale.languageCode}, '
          '${(scale * 100).round()} %)', (tester) async {
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final l10n = await AppLocalizations.delegate.load(locale);
        final handle = tester.ensureSemantics();
        Future<void> expectGuidelines() async {
          for (final guideline in [
            androidTapTargetGuideline,
            iOSTapTargetGuideline,
            labeledTapTargetGuideline,
            textContrastGuideline,
          ]) {
            await expectLater(tester, meetsGuideline(guideline));
          }
          expect(tester.takeException(), isNull);
        }

        Future<void> show(Finder finder) async {
          await tester.scrollUntilVisible(
            finder,
            200,
            scrollable: find.byType(Scrollable).hitTestable().first,
          );
          await tester.pumpAndSettle();
        }

        try {
          await openOnboardingImport(
            tester,
            db: db,
            flow: flow,
            locale: locale,
            textScale: scale,
          );
          flow.show(ImportFlowPreview(planOf(file: fileJournal)));
          await tester.pumpAndSettle();
          await expectGuidelines();
          await show(find.text(l10n.importConfirmMerge));
          await expectGuidelines();
          final container = containerOf(tester);
          await launchInRealTime(
            tester,
            container,
            () => commitOnboardingImport(container),
          );
          await tester.pumpAndSettle();
          await expectGuidelines();
          await show(find.text(l10n.importDoneAction));
          await expectGuidelines();
        } finally {
          handle.dispose();
        }
      });
    }
  }
}
