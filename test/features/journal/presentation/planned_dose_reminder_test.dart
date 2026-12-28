// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/reminders/application/reminder_plan.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../../goldens.dart';
import '../../../pump_app.dart';
import '../../reminders/presentation/reminders_test_support.dart';
import '../data/journal_test_support.dart';
import 'log_test_support.dart';

/// The switch of the reminder of planned doses in the form of a dose
/// (docs/adr/0063-reminder-screens.md, "Planned doses").
void main() {
  late AppDatabase db;
  late FakeLocalNotifications system;

  setUpAll(initializeTimeZoneDatabase);
  setUp(() {
    db = openTestDatabase();
    system = FakeLocalNotifications();
  });
  tearDown(() => db.close());

  final tile = find.widgetWithText(
    SwitchListTile,
    'Remind me of planned doses',
  );
  final planned = find.widgetWithText(SwitchListTile, 'Planned');
  final notAllowed = find.textContaining('Notifications are not allowed');
  bool isOn(WidgetTester tester) => tester.widget<SwitchListTile>(tile).value;
  int asked() => system.calls.where((call) => call == 'ask').length;

  Future<Ingestion> store(
    WidgetTester tester, {
    Duration start = const Duration(days: 5),
    bool isPlanned = true,
    String? consumer,
  }) async => (await tester.runAsync(
    () => IngestionRepository(database: db, clock: FixedClock(logNow)).log(
      IngestionDraft(
        substanceRef: 'MDMA',
        route: const DatasetRoute(AdministrationRoute.oral),
        units: 'mg',
        startAt: logNow.add(start),
        zoneId: 'Europe/Madrid',
        isPlanned: isPlanned,
        consumerName: consumer,
      ),
    ),
  ))!.ingestion;

  Future<void> open(WidgetTester tester, LogIngestionScreen form) async {
    setGoldenSurface(tester, height: 3000);
    await pumpApp(
      tester,
      dataset: logDataset,
      notifications: system,
      overrides: [
        ...logOverrides(db),
        planRunnerProvider.overrideWithValue(
          (input) async => planRequests(input),
        ),
      ],
    );
    Navigator.of(
      tester.element(find.byType(NavigationBar)),
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => form));
    await settlePlan(tester);
    expect(planned, findsOneWidget);
  }

  void formTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        await body(tester);
        await closeApp(tester);
      });

  formTest('turns the reminder on for every planned dose, asks once, and is '
      'the same setting as on the reminders screen', (tester) async {
    final dose = await store(tester);
    await store(tester, start: const Duration(days: 9));
    await open(tester, LogIngestionScreen(editing: dose));
    expect(isOn(tester), isFalse);
    expect(asked(), 0);
    expect(find.textContaining('every dose you plan'), findsOneWidget);

    await tapShown(tester, tile);
    expect(isOn(tester), isTrue);
    expect(asked(), 1);
    final row = (await storedReminders(tester, db)).single;
    expect((row.kind, row.enabled), ('planned', true));
    expect(system.pending, hasLength(2));

    await tapShown(tester, tile);
    expect(isOn(tester), isFalse);
    expect((await storedReminders(tester, db)).single.enabled, isFalse);
    expect(system.pending, isEmpty);
  });

  formTest(
    'a new dose at a future time is saved as planned and reminded then',
    (tester) async {
      await open(tester, const LogIngestionScreen());
      await tester.tap(find.text('Choose a substance'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'MDMA');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).last);
      await tester.pumpAndSettle();
      await chooseRoute(tester, 'Oral');
      await tester.enterText(find.widgetWithText(TextField, 'Dose'), '100');
      await tester.pumpAndSettle();
      expect(tile, findsNothing);

      await tester.tap(find.widgetWithText(ListTile, 'Start'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(planned).value, isTrue);
      await tapShown(tester, tile);
      expect(isOn(tester), isTrue);
      expect(system.pending, isEmpty, reason: 'the dose is not saved yet');

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settlePlan(tester);
      expect(find.byType(LogIngestionScreen), findsNothing);
      final row = (await tester.runAsync(
        () => db.select(db.ingestions).getSingle(),
      ))!;
      expect(row.isPlanned, isTrue);
      final at = DateTime.fromMillisecondsSinceEpoch(row.startAt, isUtc: true);
      expect(at, logNow.add(const Duration(days: 19)));
      final (notification, time) = system.pending.values.single;
      expect(time, at);
      expect(notification.body, startsWith('You planned a dose of MDMA'));
    },
  );

  formTest('goes with an experience that is deleted, and comes back with its '
      'undo', (tester) async {
    final dose = await store(tester);
    await open(tester, LogIngestionScreen(editing: dose));
    await tapShown(tester, tile);
    final pending = {...system.pending};
    expect(pending, hasLength(1));

    final undo = ProviderScope.containerOf(tester.element(tile))
        .read(journalUndoProvider);
    final deleted = await tester.runAsync(
      () => undo.deleteExperience(dose.experienceId),
    );
    await settlePlan(tester);
    expect(system.pending, isEmpty);

    await tester.runAsync(() => undo.restore(deleted!));
    await settlePlan(tester);
    expect(system.pending.values.single.$2, pending.values.single.$2);
  });

  formTest('stays on without the permission, and says that nothing can appear '
      'until it is given', (tester) async {
    system.allowed = false;
    await open(tester, LogIngestionScreen(editing: await store(tester)));
    expect(notAllowed, findsNothing);
    await tapShown(tester, tile);
    expect(isOn(tester), isTrue);
    expect(find.descendant(of: tile, matching: notAllowed), findsOneWidget);

    system.allowed = true;
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await settlePlan(tester);
    expect(find.descendant(of: tile, matching: notAllowed), findsNothing);
    expect(system.pending, hasLength(1));
  });

  formTest('is there for a planned redose', (tester) async {
    final dose = await store(
      tester,
      start: const Duration(hours: -1),
      isPlanned: false,
    );
    await open(tester, LogIngestionScreen(redoseOf: dose));
    expect(tile, findsOneWidget);
  });

  formTest('goes while somebody else is the one who takes the dose', (
    tester,
  ) async {
    await open(tester, LogIngestionScreen(editing: await store(tester)));
    final consumer = find.widgetWithText(TextField, 'Taken by');
    await tester.enterText(consumer, 'Alex');
    await tester.pumpAndSettle();
    expect(tile, findsNothing);
    await tester.enterText(consumer, ' ');
    await tester.pumpAndSettle();
    expect(tile, findsOneWidget);
  });

  for (final (what, start, isPlanned, consumer) in [
    ("a companion's planned dose", const Duration(days: 5), true, 'Alex'),
    (
      'a planned dose whose time is over',
      -const Duration(hours: 1),
      true,
      null,
    ),
    ('a dose that was taken', -const Duration(hours: 1), false, null),
  ]) {
    formTest('is not there for $what', (tester) async {
      final dose = await store(
        tester,
        start: start,
        isPlanned: isPlanned,
        consumer: consumer,
      );
      await open(tester, LogIngestionScreen(editing: dose));
      expect(tile, findsNothing);
    });
  }

  formTest('is not there while a dose is marked as taken', (tester) async {
    final dose = await store(tester);
    await open(tester, LogIngestionScreen(editing: dose, markingTaken: true));
    expect(tile, findsNothing);
  });

  formTest('is not there when the reminders cannot be read, and the dose can '
      'still be saved', (tester) async {
    final dose = await store(tester);
    await tester.runAsync(() => db.customStatement('DROP TABLE reminder'));
    await open(tester, LogIngestionScreen(editing: dose));
    expect(tile, findsNothing);
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
  });
}
