// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/redose_sheet.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';
import 'package:zadrya/navigation/app_link_inbox.dart';
import 'package:zadrya/navigation/app_shell.dart';
import 'package:zadrya/navigation/routes.dart';

import '../features/backup/fake_export.dart';
import '../features/journal/data/journal_test_support.dart';
import '../features/journal/presentation/experience_test_support.dart';
import '../features/journal/presentation/log_test_support.dart';
import '../features/onboarding/fake_initialization_ports.dart';
import '../features/settings/settings_test_support.dart';
import 'app_shell_test.dart' show location, selectTab, selectedIndex;

const _goneId = '0197a3c2-1b4d-7e5f-8a6b-0c1d2e3f4a5b';
const _gone = 'experience:$_goneId';
const _log = 'log-ingestion';

/// Links opened in the whole app (docs/adr/0056-deep-links.md).
void main() {
  late AppDatabase db;

  setUpAll(initializeTimeZoneDatabase); // as main() does
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  /// The clock and the zone that the experience screen reads.
  final journalOverrides = [
    clockProvider.overrideWithValue(FixedClock(logNow)),
    deviceTimeZoneProvider.overrideWithValue(MadridZone()),
  ];

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(ZadryaApp)));

  /// Gives [text] to the app, as the native side will.
  bool receive(WidgetTester tester, String text) =>
      container(tester).read(appLinkInboxProvider.notifier).receive(text);

  /// A surface on which every part of a long screen is built.
  void tallSurface(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(400, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Taps the [action] of the item [name] of the experience shown.
  Future<void> openMenu(WidgetTester tester, String name, String action) async {
    await tester.tap(find.byTooltip('Actions for $name').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(action).last);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  group('a link that starts the app', () {
    appTest('opens over the Journal once the launch is ready', (tester) async {
      final open = Completer<void>();
      final ports = FakeInitializationPorts(
        FakeDevice.onboarded(),
        pauses: {PortOp.openDatabase: open.future},
      );
      final seeded = await seedExperience(tester, db);
      await pumpAppWithDatabase(
        tester,
        db: db,
        ports: ports,
        settle: false,
        overrides: journalOverrides,
      );
      await tester.pump();
      expect(find.byType(SetupScreen), findsOneWidget);

      expect(receive(tester, 'experience:${seeded.experienceId}'), isTrue);
      await tester.pump();
      expect(find.byType(SetupScreen), findsOneWidget);
      open.complete();
      await tester.pumpAndSettle();

      expect(find.byType(ExperienceScreen), findsOneWidget);
      expect(find.text('Night at home'), findsWidgets);
      expect(selectedIndex(tester), 0);

      await back(tester);

      expect(find.byType(ExperienceScreen), findsNothing);
      expect(find.byType(JournalScreen), findsOneWidget);
    });

    appTest('is dropped by a first launch', (tester) async {
      final start = Completer<void>();
      final ports = FakeInitializationPorts(
        FakeDevice(),
        pauses: {PortOp.databaseExists: start.future},
      );
      await pumpAppWithDatabase(tester, db: db, ports: ports, settle: false);
      expect(receive(tester, _log), isTrue);
      start.complete();
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      final launch = container(tester).read(launchControllerProvider.notifier);

      await launch.confirmWelcome();
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceScreen), findsOneWidget);
      expect(receive(tester, _log), isFalse);
      await launch.startFresh();
      await tester.pumpAndSettle();

      expect(find.byType(JournalScreen), findsOneWidget);
      expect(find.byType(LogIngestionScreen), findsNothing);
    });

    appTest('is dropped by a wipe that the start finishes', (tester) async {
      final start = Completer<void>();
      final device = FakeDevice.onboarded()..wipePending = true;
      await pumpAppWithDatabase(
        tester,
        db: db,
        ports: FakeInitializationPorts(
          device,
          pauses: {PortOp.isWipePending: start.future},
        ),
        settle: false,
      );
      expect(receive(tester, _log), isTrue);
      start.complete();
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(container(tester).read(appLinkInboxProvider), isNull);
    });
  });

  group('a link to the running app', () {
    appTest('opens over a form of another tab, and Back returns to it with '
        'what was typed', (tester) async {
      await pumpAppWithDatabase(tester, db: db);
      const NewCustomUnitRoute().go(tester.element(find.byType(AppShell)));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(NewCustomUnitScreen),
        matching: find.byType(TextField),
      );
      await tester.enterText(field.first, 'half a spoon');

      receive(tester, _log);
      await tester.pumpAndSettle();
      expect(find.byType(LogIngestionScreen), findsOneWidget);
      expect(find.byType(NewCustomUnitScreen), findsNothing);

      await back(tester);

      expect(find.byType(LogIngestionScreen), findsNothing);
      expect(find.text('half a spoon'), findsOneWidget);
      expect(selectedIndex(tester), 4);
    });

    appTest('leaves the tabs working after it opened in one', (tester) async {
      await pumpAppWithDatabase(tester, db: db, overrides: journalOverrides);
      await selectTab(tester, 'Stats');
      receive(tester, _gone);
      await tester.pumpAndSettle();
      expect(find.byType(ExperienceScreen), findsOneWidget);
      expect(selectedIndex(tester), 2);

      await selectTab(tester, 'Journal');
      expect(find.byType(JournalScreen), findsOneWidget);
      expect(find.byType(ExperienceScreen), findsNothing);
      await selectTab(tester, 'Stats');
      expect(find.byType(ExperienceScreen), findsOneWidget);
      await back(tester);

      expect(find.byType(ExperienceScreen), findsNothing);
      expect(selectedIndex(tester), 2);
      expect(location(tester), '/stats');
    });

    appTest('opens no second form over the one on top', (tester) async {
      await pumpAppWithDatabase(tester, db: db);
      for (var i = 0; i < 2; i++) {
        receive(tester, _log);
        await tester.pumpAndSettle();
      }
      expect(find.byType(LogIngestionScreen), findsOneWidget);

      await back(tester);

      expect(
        find.byType(LogIngestionScreen, skipOffstage: false),
        findsNothing,
      );
    });

    appTest('opens no second form over the one that the Journal opened, with '
        'what was typed', (tester) async {
      tallSurface(tester);
      await pumpAppWithDatabase(tester, db: db, overrides: journalOverrides);
      await tester.tap(find.byTooltip('Log ingestion'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Notes'), 'typed');

      receive(tester, _log);
      await tester.pumpAndSettle();

      expect(
        find.byType(LogIngestionScreen, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('typed'), findsOneWidget);
    });

    appTest('to an experience that is being edited leaves the edit in front', (
      tester,
    ) async {
      tallSurface(tester);
      final seeded = await seedExperience(tester, db);
      await openExperience(tester, db, seeded.experienceId);
      await openMenu(tester, 'MDMA', 'Edit');
      final dose = find.widgetWithText(TextField, 'Dose');
      await tester.enterText(dose, '99');

      receive(tester, 'experience:${seeded.experienceId}');
      await tester.pumpAndSettle();

      expect(find.text('Edit ingestion'), findsOneWidget);
      expect(find.text('99'), findsOneWidget);
      expect(
        find.byType(ExperienceScreen, skipOffstage: false),
        findsOneWidget,
      );
    });

    appTest('opens over a sheet, and Back brings the sheet back', (
      tester,
    ) async {
      tallSurface(tester);
      final seeded = await seedExperience(tester, db);
      await openExperience(tester, db, seeded.experienceId);
      final plan = find.text('Plan a redose');
      await tester.tap(plan);
      await tester.pumpAndSettle();
      expect(find.byType(RedoseChoiceSheet), findsOneWidget);
      final choices = tester
          .widget<RedoseChoiceSheet>(find.byType(RedoseChoiceSheet))
          .choices;

      receive(tester, _log);
      await tester.pumpAndSettle();
      expect(find.byType(LogIngestionScreen), findsOneWidget);
      expect(find.byType(RedoseChoiceSheet), findsNothing);
      await back(tester);

      expect(find.byType(LogIngestionScreen), findsNothing);
      final sheet = find.byType(RedoseChoiceSheet);
      expect(sheet, findsOneWidget);
      expect(tester.widget<RedoseChoiceSheet>(sheet).choices, choices);
      // It still answers the screen that asked.
      await tester.tap(
        find.descendant(of: sheet, matching: find.byType(ListTile)).first,
      );
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.byType(LogIngestionScreen), findsOneWidget);
    });

    appTest('to an experience that is gone says so', (tester) async {
      await pumpAppWithDatabase(tester, db: db, overrides: journalOverrides);

      receive(tester, _gone);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('This experience is not in the journal'),
        findsOneWidget,
      );
      await back(tester);
      expect(find.byType(JournalScreen), findsOneWidget);
    });

    appTest('that is not a link opens nothing', (tester) async {
      await pumpAppWithDatabase(tester, db: db);

      expect(receive(tester, '/settings'), isFalse);
      await tester.pumpAndSettle();

      expect(location(tester), '/journal');
    });
  });

  group('while something covers the tabs, a link', () {
    appTest('waits for the password screen, which keeps its text and its '
        'protection', (tester) async {
      final secure = FakeSecureScreen();
      await pumpAppWithDatabase(
        tester,
        db: db,
        overrides: [
          exportServiceProvider.overrideWithValue(FakeExportService()),
          secureScreenProvider.overrideWithValue(secure),
        ],
      );
      const ExportRoute().go(tester.element(find.byType(AppShell)));
      await tester.pumpAndSettle();
      await openExportPassword(tester);
      await tester.enterText(find.byType(TextField).first, 'aaaaaaaaaa');

      expect(receive(tester, _log), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(ExportPasswordScreen), findsOneWidget);
      expect(find.text('aaaaaaaaaa'), findsOneWidget);
      expect(secure.users, 1);
      expect(
        find.byType(LogIngestionScreen, skipOffstage: false),
        findsNothing,
      );

      await back(tester);

      expect(secure.users, 0);
      expect(find.byType(LogIngestionScreen), findsOneWidget);
      await back(tester);
      expect(find.byType(ExportScreen), findsOneWidget);
    });

    appTest('waits for a dialog and for the one that follows it', (
      tester,
    ) async {
      await pumpAppWithDatabase(tester, db: db);
      final context = tester.element(find.byType(AppShell));
      Future<void> ask(String text) => showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(content: Text(text)),
      );
      unawaited(ask('the date').then((_) => ask('the time')));
      await tester.pumpAndSettle();
      receive(tester, _log);
      await tester.pumpAndSettle();
      expect(find.text('the date'), findsOneWidget);

      await back(tester);
      expect(find.text('the time'), findsOneWidget);
      expect(
        find.byType(LogIngestionScreen, skipOffstage: false),
        findsNothing,
      );

      await back(tester);
      expect(find.byType(LogIngestionScreen), findsOneWidget);
    });

    /// Saves 100 mg of MDMA, an hour after Phenelzine, up to the warning.
    Future<void> openWarning(WidgetTester tester) async {
      tallSurface(tester);
      await tester.runAsync(
        () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
          IngestionDraft(
            substanceRef: 'Phenelzine',
            route: const DatasetRoute(AdministrationRoute.oral),
            units: 'mg',
            dose: 10,
            startAt: logNow.subtract(const Duration(hours: 1)),
            zoneId: 'Europe/Madrid',
          ),
        ),
      );
      await pumpAppWithDatabase(
        tester,
        db: db,
        dataset: logDataset,
        overrides: journalOverrides,
      );
      await tester.tap(find.byTooltip('Log ingestion'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a substance'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'MDMA');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).last);
      await tester.pumpAndSettle();
      await chooseRoute(tester, 'Oral');
      await tester.enterText(find.widgetWithText(TextField, 'Dose'), '100');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractionWarningScreen), findsOneWidget);
    }

    appTest('waits for the interaction warning', (tester) async {
      await openWarning(tester);

      receive(tester, _gone);
      await tester.pumpAndSettle();
      expect(find.byType(InteractionWarningScreen), findsOneWidget);
      expect(find.byType(ExperienceScreen, skipOffstage: false), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ExperienceScreen), findsOneWidget);
      await back(tester);
      expect(find.byType(LogIngestionScreen), findsOneWidget);
      expect(await tester.runAsync(() => countRows(db, 'ingestion')), 1);
    });

    appTest('opens after "Log anyway", and the dose is logged once', (
      tester,
    ) async {
      await openWarning(tester);
      receive(tester, _gone);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Log anyway'));
      await tester.pumpAndSettle();

      expect(find.byType(ExperienceScreen), findsOneWidget);
      await back(tester);
      expect(find.byType(JournalScreen), findsOneWidget);
      expect(
        find.byType(LogIngestionScreen, skipOffstage: false),
        findsNothing,
      );
      // With the one from an hour before.
      expect(await tester.runAsync(() => countRows(db, 'ingestion')), 2);
    });

    appTest('is dropped by the wipe', (tester) async {
      final ports = FakeInitializationPorts(FakeDevice.onboarded());
      await pumpAppWithDatabase(tester, db: db, ports: ports);
      unawaited(openWipeScreen(tester.element(find.byType(AppShell))));
      await tester.pumpAndSettle();
      expect(receive(tester, _log), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(WipeScreen), findsOneWidget);

      // What the last button of the screen does.
      final launch = container(tester).read(launchControllerProvider.notifier);
      Navigator.of(tester.element(find.byType(WipeScreen))).pop();
      unawaited(launch.wipeAllData());
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(container(tester).read(appLinkInboxProvider), isNull);
    });
  });
}
