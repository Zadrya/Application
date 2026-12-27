// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/settings/presentation/custom_units_screen.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';
import 'package:zadrya/navigation/app_link_inbox.dart';
import 'package:zadrya/navigation/app_shell.dart';
import 'package:zadrya/navigation/routes.dart';

import '../features/journal/data/journal_test_support.dart';
import '../features/journal/presentation/experience_test_support.dart';
import '../features/journal/presentation/log_test_support.dart';
import '../features/settings/settings_test_support.dart';
import '../pump_app.dart';
import 'app_shell_test.dart' show selectTab;

const _goneId = '0197a3c2-1b4d-7e5f-8a6b-0c1d2e3f4a5b';

/// A link that opens while a screen writes: the screen then closes itself and
/// never the place the link opened (docs/adr/0056-deep-links.md).
void main() {
  late AppDatabase db;

  setUpAll(initializeTimeZoneDatabase); // as main() does
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  /// Steps frames and real time: a spinner waits on the paused database, so
  /// the app never settles meanwhile.
  Future<void> step(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
  }

  /// Holds a transaction open, so that every write after it waits. The
  /// returned function lets them go.
  Future<Future<void> Function()> pauseWrites(WidgetTester tester) async {
    final open = Completer<void>();
    final held = db.transaction(() async {
      await db.customSelect('SELECT 1').get();
      await open.future;
    });
    await step(tester);
    return () async {
      open.complete();
      await held;
    };
  }

  Future<void> receive(WidgetTester tester, String text) async {
    final inbox = ProviderScope.containerOf(
      tester.element(find.byType(ZadryaApp)),
    ).read(appLinkInboxProvider.notifier);
    expect(inbox.receive(text), isTrue);
    await step(tester);
  }

  /// Opens the link [text] over the screen that writes, then lets the write
  /// end with [resume]: at once when [sameFrame], after the router has the
  /// place of the link and before the navigator shows it in the next frame.
  Future<void> openWhileWriting(
    WidgetTester tester,
    String text,
    Future<void> Function() resume, {
    required bool sameFrame,
  }) async {
    if (!sameFrame) {
      await receive(tester, text);
      final writing = resume();
      await step(tester);
      await writing;
      return;
    }
    final router = GoRouter.of(tester.element(find.byType(AppShell)));
    RouteMatch top() => router.routerDelegate.currentConfiguration.last;
    final before = top();
    ProviderScope.containerOf(tester.element(find.byType(ZadryaApp)))
        .read(appLinkInboxProvider.notifier)
        .receive(text);
    await tester.pump();
    expect(top(), isNot(before));
    final writing = resume();
    // The write ends without a frame.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.idle();
    }
    await step(tester);
    await writing;
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await step(tester);
  }

  Finder everywhere(Type type) => find.byType(type, skipOffstage: false);

  /// Taps the [action] of the item [name] of the experience.
  Future<void> menu(WidgetTester tester, String name, String action) async {
    await tester.tap(find.byTooltip('Actions for $name').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(action).last);
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester, String label) async {
    final save = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await step(tester);
  }

  /// A surface on which every section of a long screen is built.
  void tallSurface(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(400, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Fills the form of a new dose with 100 mg of MDMA.
  Future<void> fillDose(WidgetTester tester) async {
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
  }

  Future<int> doses(WidgetTester tester) async =>
      (await tester.runAsync(() => countRows(db, 'ingestion')))!;

  for (final sameFrame in [false, true]) {
    final when = sameFrame ? ', in the frame that opens it' : '';

    appTest(
      'a new dose is logged once, and its form closes without closing the '
      'place of the link$when',
      (tester) async {
        tallSurface(tester);
        await pumpApp(tester, dataset: logDataset, overrides: logOverrides(db));
        await fillDose(tester);
        final resume = await pauseWrites(tester);
        await tapSave(tester, 'Save');

        await openWhileWriting(
          tester,
          'experience:$_goneId',
          resume,
          sameFrame: sameFrame,
        );

        expect(await doses(tester), 1);
        expect(find.byType(ExperienceScreen), findsOneWidget);

        await back(tester);

        expect(everywhere(LogIngestionScreen), findsNothing);
        expect(find.byType(JournalScreen), findsOneWidget);
        expect(await doses(tester), 1);
      },
    );

    appTest('an edit closes its form under the place of the link$when', (
      tester,
    ) async {
      tallSurface(tester);
      final seeded = await seedExperience(tester, db);
      await openExperience(tester, db, seeded.experienceId);
      await menu(tester, 'MDMA', 'Edit');
      await tester.enterText(find.widgetWithText(TextField, 'Dose'), '100');
      await tester.pumpAndSettle();
      final resume = await pauseWrites(tester);
      await tapSave(tester, 'Save');

      await openWhileWriting(
        tester,
        'log-ingestion',
        resume,
        sameFrame: sameFrame,
      );

      expect(find.byType(LogIngestionScreen), findsOneWidget);
      expect(everywhere(LogIngestionScreen), findsOneWidget);
      expect(find.text('Edit ingestion', skipOffstage: false), findsNothing);
      expect(find.text('Saved'), findsOneWidget);

      await back(tester);
      expect(find.byType(ExperienceScreen), findsOneWidget);
    });

    appTest(
      'deleting the last dose closes the experience, not the form that the '
      'link opened$when',
      (tester) async {
        tallSurface(tester);
        final seeded = await seedExperience(tester, db);
        await tester.runAsync(
          () => (db.delete(
            db.ingestions,
          )..where((t) => t.id.equals(seeded.firstId).not())).go(),
        );
        await openExperience(tester, db, seeded.experienceId);
        await menu(tester, 'MDMA', 'Delete');
        final resume = await pauseWrites(tester);
        await tester.tap(find.text('Delete experience'));
        await step(tester);

        await openWhileWriting(
          tester,
          'log-ingestion',
          resume,
          sameFrame: sameFrame,
        );

        expect(await doses(tester), 0);
        expect(find.byType(LogIngestionScreen), findsOneWidget);

        await back(tester);
        expect(everywhere(ExperienceScreen), findsNothing);
        expect(find.byType(JournalScreen), findsOneWidget);
      },
    );

    appTest('a new custom unit is saved once, and its form closes under the '
        'place of the link$when', (tester) async {
      tallSurface(tester);
      await pumpApp(tester, dataset: logDataset, overrides: logOverrides(db));
      const NewCustomUnitRoute().go(tester.element(find.byType(AppShell)));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Substance'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'MDMA').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'blue');
      await tester.enterText(find.widgetWithText(TextField, 'Unit'), 'pill');
      await tester.pumpAndSettle();
      final resume = await pauseWrites(tester);
      await tapSave(tester, 'Save unit');

      await openWhileWriting(
        tester,
        'log-ingestion',
        resume,
        sameFrame: sameFrame,
      );

      expect(find.byType(LogIngestionScreen), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(
                FilledButton,
                'Save unit',
                skipOffstage: false,
              ),
            )
            .onPressed,
        isNull,
        reason: 'the form that waits to close cannot save again',
      );

      await back(tester);
      expect(everywhere(NewCustomUnitScreen), findsNothing);
      expect(find.byType(CustomUnitsScreen), findsOneWidget);
      expect(await tester.runAsync(() => countRows(db, 'custom_unit')), 1);
    });
  }

  // A plain pop passes this too: each tab has its own navigator. It guards the
  // waiting of LeaveOwnRoute: a form whose tab is hidden when its write ends
  // must still close when the tab is back, and not stay with Save disabled.
  appTest('a new dose logged while another tab is shown keeps the place of the '
      'link there, and its form closes when its tab is back', (tester) async {
    tallSurface(tester);
    await pumpApp(tester, dataset: logDataset, overrides: logOverrides(db));
    await fillDose(tester);
    final resume = await pauseWrites(tester);
    await tapSave(tester, 'Save');
    await tester.tap(find.widgetWithText(NavigationDestination, 'Settings'));
    await step(tester);
    await openWhileWriting(
      tester,
      'experience:$_goneId',
      resume,
      sameFrame: false,
    );
    expect(find.byType(ExperienceScreen), findsOneWidget);

    await selectTab(tester, 'Journal');
    await step(tester);

    expect(everywhere(LogIngestionScreen), findsNothing);
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(await doses(tester), 1);
  });
}
