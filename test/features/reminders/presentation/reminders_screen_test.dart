// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/reminders/presentation/reminders_screen.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import 'reminders_test_support.dart';

void main() {
  late AppDatabase db;
  late FakeLocalNotifications system;

  setUp(() {
    db = openTestDatabase();
    system = FakeLocalNotifications();
  });
  tearDown(() => db.close());

  final redose = find.widgetWithText(
    SwitchListTile,
    'Tell me when effects wear off',
  );
  final hydration = find.widgetWithText(
    SwitchListTile,
    'Remind me to drink water',
  );
  final planned = find.widgetWithText(
    SwitchListTile,
    'Remind me of planned doses',
  );
  final notAllowed = find.textContaining('Notifications are not allowed');
  final notPlanned = find.textContaining('could not be passed on');
  bool isOn(WidgetTester tester, Finder tile) =>
      tester.widget<SwitchListTile>(tile).value;
  int count(String call) => system.calls.where((c) => c == call).length;

  /// A supplement needs no journal, so it always has something pending.
  Future<void> supplement(
    WidgetTester tester, {
    int n = 1,
    bool enabled = true,
  }) => insertReminder(
    tester,
    db,
    n,
    'supplement',
    enabled: enabled,
    schedule: '{"minuteOfDay": 540}',
    params: '{"label": "Magnesium"}',
  );

  Future<void> pass(WidgetTester tester, List<AppLifecycleState> states) async {
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    await settlePlan(tester);
  }

  group('turning on', () {
    appTest('everything is off at first, and nothing asked', (tester) async {
      await openReminders(tester, db, system);
      expect(isOn(tester, redose), isFalse);
      expect(isOn(tester, planned), isFalse);
      expect(isOn(tester, hydration), isFalse);
      expect(await storedReminders(tester, db), isEmpty);
      expect(count('ask'), 0);
      expect(notAllowed, findsNothing);
    });

    appTest('the first one asks for the permission, the second does not', (
      tester,
    ) async {
      await openReminders(tester, db, system);
      await tapShown(tester, redose);
      expect(isOn(tester, redose), isTrue);
      expect(count('ask'), 1);
      await tapShown(tester, hydration);
      expect(isOn(tester, hydration), isTrue);
      await tapShown(tester, planned);
      expect(isOn(tester, planned), isTrue);
      expect(count('ask'), 1);
      final rows = await storedReminders(tester, db);
      expect(
        {for (final row in rows) (row.kind, row.enabled)},
        {('redose', true), ('hydration', true), ('planned', true)},
      );
    });

    appTest('nothing is stored before the question is answered, and a second '
        'tap does not ask again', (tester) async {
      final answer = Completer<void>();
      system.onCall = (call) => call == 'ask' ? answer.future : null;
      await openReminders(tester, db, system);
      await tapShown(tester, redose);
      await tapShown(tester, redose);
      expect(await storedReminders(tester, db), isEmpty);
      expect(count('ask'), 1);
      answer.complete();
      await settlePlan(tester);
      expect(isOn(tester, redose), isTrue);
    });

    appTest('an answer after the screen was left still turns it on', (
      tester,
    ) async {
      final answer = Completer<void>();
      system.onCall = (call) => call == 'ask' ? answer.future : null;
      await openReminders(tester, db, system);
      await tapShown(tester, redose);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(RemindersScreen), findsNothing);
      answer.complete();
      await settlePlan(tester);
      expect((await storedReminders(tester, db)).single.enabled, isTrue);
    });

    appTest('a failed write says so and changes nothing', (tester) async {
      await openReminders(tester, db, system);
      await tester.runAsync(
        () => db.customStatement(
          'CREATE TRIGGER refuse BEFORE INSERT ON reminder '
          "BEGIN SELECT RAISE(ABORT, 'no'); END",
        ),
      );
      await tapShown(tester, redose);
      expect(find.textContaining('could not be saved'), findsOneWidget);
      expect(isOn(tester, redose), isFalse);
    });
  });

  group('the permission', () {
    appTest('refused: the reminder is on, and the screen says that nothing '
        'can appear, until it is allowed in the system settings', (
      tester,
    ) async {
      system.allowed = false;
      await supplement(tester, enabled: false);
      await openReminders(tester, db, system);
      await tapShown(tester, redose);
      expect(isOn(tester, redose), isTrue);
      // Above the list, and in a message where the switch is.
      expect(notAllowed, findsWidgets);

      await tester.drag(shownList, const Offset(0, 9000));
      await tester.pumpAndSettle();
      await tapShown(tester, find.text('Open system settings'));
      expect(count('openAppNotificationSettings'), 1);
      system.allowed = true;
      await pass(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      // The message under the list goes by itself.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(notAllowed, findsNothing);
    });

    appTest('given while the app stayed in front: plans again', (tester) async {
      system.allowed = false;
      await supplement(tester);
      await openReminders(tester, db, system);
      expect(notAllowed, findsOneWidget);
      expect(system.pending, isEmpty);
      system.allowed = true;
      await pass(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(notAllowed, findsNothing);
      expect(system.pending, isNotEmpty);
    });

    appTest('that cannot be read, and settings that do not open', (
      tester,
    ) async {
      await insertReminder(tester, db, 1, 'redose', enabled: true);
      await openReminders(tester, db, system);
      system
        ..failing.add('isAllowed')
        ..opensSettings = false;
      await pass(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(find.textContaining('could not be checked'), findsOneWidget);
      await tapShown(tester, find.text('Open system settings'));
      expect(find.textContaining('could not be opened'), findsOneWidget);
    });

    appTest('refused says nothing while no reminder is on', (tester) async {
      system.allowed = false;
      await openReminders(tester, db, system);
      expect(notAllowed, findsNothing);
    });
  });

  group('a plan', () {
    appTest('the system refused is told, and made again on request', (
      tester,
    ) async {
      system.failing.add('cancelPending');
      await supplement(tester);
      await openReminders(tester, db, system);
      // Past the retries, so that only the user can have it made again.
      for (var n = 0; n < 5; n++) {
        await tester.pump(const Duration(minutes: 1));
        await settlePlan(tester);
      }
      expect(notPlanned, findsOneWidget);
      expect(system.pending, isEmpty);
      system.failing.clear();
      await tapShown(tester, find.text('Try again'));
      expect(notPlanned, findsNothing);
      expect(system.pending, isNotEmpty);
    });

    appTest('the system has not answered is told', (tester) async {
      final late = Completer<void>();
      var waits = true;
      await supplement(tester);
      await openReminders(tester, db, system);
      system.onAnswer = (call) {
        if (call != 'cancelPending' || !waits) return null;
        waits = false;
        return late.future;
      };
      // Another plan, whose first cancel is not answered.
      await supplement(tester, n: 2);
      db.markTablesUpdated({db.reminders});
      await settlePlan(tester);
      for (var n = 0; n < 4; n++) {
        await tester.pump(const Duration(seconds: 6));
        await settlePlan(tester);
      }
      final note = find.textContaining('did not answer in time');
      expect(note, findsOneWidget);
      late.complete();
      await settlePlan(tester);
      expect(note, findsNothing);
    });

    for (final (kind, schedule, tile, text) in [
      ('redose', '{}', redose, 'so there is no redose alert for now'),
      ('planned', '{}', planned, 'planned one of those, it brings no reminder'),
      (
        'hydration',
        '{"everyMinutes": 60}',
        hydration,
        'Those doses bring no reminders to drink water',
      ),
    ]) {
      appTest('that misses a dose that cannot be read is told under the switch '
          'of $kind', (tester) async {
        await insertReminder(
          tester,
          db,
          1,
          kind,
          enabled: true,
          schedule: schedule,
        );
        await tester.runAsync(() async {
          const experience = '019ad2a0-0000-7000-8000-0000000000e1';
          await insertRawExperience(db, experience);
          await insertRawIngestion(
            db,
            id: '019ad2a0-0000-7000-8000-0000000000f1',
            experienceId: experience,
            route: ' ',
          );
        });
        await openReminders(tester, db, system);
        expect(find.textContaining('cannot be read'), findsOneWidget);
        expect(find.textContaining(text), findsOneWidget);
        await tapShown(tester, tile);
        expect(find.textContaining('cannot be read'), findsNothing);
      });
    }
  });

  group('hydration', () {
    appTest('keeps the interval chosen before it is on', (tester) async {
      await openReminders(tester, db, system);
      await tapShown(tester, find.text('Time between reminders'));
      await tester.tap(find.text('1 h 30 min'));
      await settlePlan(tester);
      expect(isOn(tester, hydration), isFalse);
      await tapShown(tester, hydration);
      final row = (await storedReminders(tester, db)).single;
      expect(row.enabled, isTrue);
      expect(row.schedule, '{"everyMinutes":90}');
    });

    appTest('shows an imported interval as it is', (tester) async {
      await insertReminder(
        tester,
        db,
        1,
        'hydration',
        schedule: '{"everyMinutes": 100}',
      );
      await openReminders(tester, db, system);
      expect(find.text('1 h 40 min'), findsOneWidget);
    });

    appTest('of two rows left by an import, off means both', (tester) async {
      for (final n in [1, 2]) {
        await insertReminder(
          tester,
          db,
          n,
          'hydration',
          enabled: true,
          schedule: '{"everyMinutes": 60}',
        );
      }
      await openReminders(tester, db, system);
      await tapShown(tester, hydration);
      expect(isOn(tester, hydration), isFalse);
      expect((await storedReminders(tester, db)).map((row) => row.enabled), [
        false,
        false,
      ]);
    });

    appTest('of two rows is turned off whole, or not at all', (tester) async {
      for (final n in [1, 2]) {
        await insertReminder(
          tester,
          db,
          n,
          'hydration',
          enabled: true,
          schedule: '{"everyMinutes": 60}',
        );
      }
      await tester.runAsync(
        () => db.customStatement(
          'CREATE TRIGGER refuse BEFORE UPDATE ON reminder '
          "WHEN OLD.id LIKE '%d2' BEGIN SELECT RAISE(ABORT, 'no'); END",
        ),
      );
      await openReminders(tester, db, system);
      await tapShown(tester, hydration);
      expect(find.textContaining('Nothing was changed'), findsOneWidget);
      expect((await storedReminders(tester, db)).map((row) => row.enabled), [
        true,
        true,
      ]);
    });

    appTest('says its limits in the times of the device', (tester) async {
      await openReminders(tester, db, system);
      expect(
        find.textContaining('between 11:00 PM and 8:00 AM'),
        findsOneWidget,
      );
    });
  });

  group('turning everything off', () {
    Future<void> seed(WidgetTester tester) async {
      await insertReminder(
        tester,
        db,
        1,
        'hydration',
        enabled: true,
        schedule: '{"everyMinutes": 5}',
      );
      await supplement(tester, n: 2);
      await openReminders(tester, db, system);
      expect(system.pending, isNotEmpty);
      system.deliver(system.pending.keys.first);
    }

    appTest('takes back what is pending and on show, and deletes nothing', (
      tester,
    ) async {
      await seed(tester);
      await tapShown(tester, find.text('Turn everything off'));
      expect(system.pending, isEmpty);
      expect(system.shown, isEmpty);
      expect(find.text('Every reminder and alert is off.'), findsOneWidget);
      expect((await storedReminders(tester, db)).map((row) => row.enabled), [
        false,
        false,
      ]);
    });

    appTest('says when the system does not confirm it', (tester) async {
      await seed(tester);
      system.failing.addAll(['cancelAll', 'cancelPending']);
      await tapShown(tester, find.text('Turn everything off'));
      expect(find.textContaining('One may still appear'), findsWidgets);
      expect((await storedReminders(tester, db)).map((row) => row.enabled), [
        false,
        false,
      ]);
    });

    appTest('cancels nothing when it cannot be stored', (tester) async {
      await seed(tester);
      await tester.runAsync(
        () => db.customStatement(
          'CREATE TRIGGER refuse BEFORE UPDATE ON reminder '
          "BEGIN SELECT RAISE(ABORT, 'no'); END",
        ),
      );
      await tapShown(tester, find.text('Turn everything off'));
      expect(find.textContaining('could not be saved'), findsOneWidget);
      expect(system.pending, isNotEmpty);
      expect(count('cancelAll'), 0);
    });
  });

  appTest('a reminder that cannot be read is shown and can be deleted', (
    tester,
  ) async {
    await insertReminder(
      tester,
      db,
      1,
      'hydration',
      enabled: true,
      schedule: '{"everyMinutes": 5}',
    );
    await openReminders(tester, db, system);
    final row = find.text('A reminder that cannot be read');
    await tapShown(tester, find.byTooltip('Delete'));
    await tester.tap(find.text('Cancel'));
    await settlePlan(tester);
    expect(row, findsOneWidget);
    await tapShown(tester, find.byTooltip('Delete'));
    await tester.tap(find.text('Delete'));
    await settlePlan(tester);
    expect(row, findsNothing);
    expect(await storedReminders(tester, db), isEmpty);
  });

  appTest('hidden names are explained, only while they are hidden', (
    tester,
  ) async {
    final note = find.textContaining('Names inside the app are not hidden');
    await openReminders(tester, db, system);
    expect(note, findsNothing);
    await tester.runAsync(
      () => storeSetting(db, 'privacy.hideSubstanceNames', 'true'),
    );
    await settlePlan(tester);
    expect(note, findsOneWidget);
  });

  appTest('says when the reminders cannot be read', (tester) async {
    await tester.runAsync(() => db.customStatement('DROP TABLE reminder'));
    await openReminders(tester, db, system);
    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  for (final language in ['en', 'es']) {
    appTest('fits a small phone with text at 200 % ($language), and each '
        'switch has a node of its own', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      system.allowed = false;
      await insertReminder(tester, db, 1, 'redose', enabled: true);
      await insertReminder(
        tester,
        db,
        2,
        'hydration',
        schedule: '{"everyMinutes": 5}',
      );
      await supplement(tester, n: 3, enabled: false);
      await openReminders(
        tester,
        db,
        system,
        locale: Locale(language),
        textScale: 2,
      );
      final list = shownList;
      final switches = <String>{};
      for (var n = 0; n < 40; n++) {
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        for (final tile in find.byType(SwitchListTile).evaluate()) {
          final node = tester.getSemantics(find.byWidget(tile.widget));
          switches.add(node.label.split('\n').first);
        }
        await tester.drag(list, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(switches, hasLength(4));
      semantics.dispose();
    });
  }
}
