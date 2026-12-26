// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/features/reminders/application/reminder_providers.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/surfaces/data/android_live_display.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';
import 'package:zadrya/features/surfaces/domain/surface_content.dart';
import 'package:zadrya/features/surfaces/domain/surface_content_codec.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../journal/data/journal_test_support.dart';
import '../../journal/domain/fixture_ingestions.dart';
import '../../onboarding/real_ports.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../data/fake_live_display.dart';
import '../data/fake_surface_store.dart';

/// The live display from the first dose to the wipe, over the real providers,
/// database and files; only the system is a fake
/// (docs/adr/0062-live-display.md).
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const title = 'Show the active experience on the Lock Screen?';
  const withNames = 'With substance names';
  const withoutNames = 'Without substance names';
  final card = find.text(title);

  late FakeLiveDisplay display;
  late RealPorts real;
  late ProviderContainer app;

  setUp(() {
    display = FakeLiveDisplay();
    real = RealPorts(liveDisplay: display);
  });

  /// Lets the database, the files and the isolates work, and shows frames.
  Future<void> spin(WidgetTester tester, [int times = 25]) async {
    for (var n = 0; n < times; n++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> until(
    WidgetTester tester,
    bool Function() condition,
    String what,
  ) async {
    for (var n = 0; n < 300 && !condition(); n++) {
      await spin(tester, 1);
    }
    expect(condition(), isTrue, reason: what);
  }

  /// Runs [action] with real time, and frames meanwhile: it may have to wait
  /// for a read that a frame began, which only the next frames end.
  Future<T> work<T>(WidgetTester tester, Future<T> Function() action) async {
    late final T result;
    var isDone = false;
    await tester.runAsync(() async {
      unawaited(
        action().then((value) {
          result = value;
          isDone = true;
        }),
      );
    });
    await until(tester, () => isDone, 'the work ends');
    return result;
  }

  /// A new process of the app, whose system answers through [port].
  Future<void> start(
    WidgetTester tester, {
    LiveDisplayPort? port,
    FakeLocalNotifications? notifications,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          initializationPortsProvider.overrideWithValue(real.ports),
          lostPickDataProvider.overrideWithValue(FakeLostPickData()),
          localNotificationsProvider.overrideWithValue(
            notifications ?? FakeLocalNotifications(),
          ),
          appIconSwitcherProvider.overrideWithValue(FakeAppIconSwitcher()),
          activeDatasetProvider.overrideWith((ref) async => screenDataset),
          surfaceStoreProvider.overrideWithValue(
            FakeSurfaceStore()..presence = WidgetPresence.none,
          ),
          liveDisplayPortProvider.overrideWithValue(port ?? display),
        ],
        child: const ZadryaApp(),
      ),
    );
    app = ProviderScope.containerOf(tester.element(find.byType(ZadryaApp)));
    await spin(tester);
  }

  /// The end of the process: the database is closed, the files stay.
  Future<void> kill(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await spin(tester, 3);
    await work(tester, real.ports.close);
  }

  /// The first launch, up to the empty journal.
  Future<void> onboard(WidgetTester tester) async {
    final launch = app.read(launchControllerProvider.notifier);
    await work(tester, launch.confirmWelcome);
    await work(tester, launch.startFresh);
    await spin(tester);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
  }

  AppDatabase db() => app.read(appDatabaseProvider);

  /// Logs dose [n] of [substance], taken [ago].
  Future<void> dose(
    WidgetTester tester,
    int n, {
    required Duration ago,
    String substance = 'MDMA',
  }) async {
    final at = DateTime.now().subtract(ago).millisecondsSinceEpoch;
    await work(
      tester,
      () => db().write(() async {
        if (n == 1) await insertRawExperience(db(), uuid('e1'), sortAt: at);
        await insertRawIngestion(
          db(),
          id: uuid('i$n'),
          experienceId: uuid('e1'),
          substanceRef: substance,
          startAt: at,
        );
      }),
    );
    await spin(tester);
  }

  Future<void> answer(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pump();
    await tester.tap(find.text(label));
    await until(tester, () => card.evaluate().isEmpty, 'the card goes');
  }

  Future<void> hideNames(WidgetTester tester, {required bool isOn}) async {
    await work(
      tester,
      () => app
          .read(settingsRepositoryProvider)
          .write(SettingKey.hideSubstanceNames, isOn),
    );
    await spin(tester);
  }

  /// All that was asked of the system besides what is there.
  Iterable<String> asked() => display.calls.where((call) => call != 'look');

  Future<void> wipe(WidgetTester tester) async {
    final launch = app.read(launchControllerProvider.notifier);
    expect(await work(tester, launch.wipeAllData), const WipeCompleted());
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await spin(tester, 3);
    await work(tester, real.dispose);
  }

  const limit = Timeout(Duration(minutes: 3));

  testWidgets('from the first dose to the wipe', timeout: limit, (
    tester,
  ) async {
    await start(tester);
    await onboard(tester);
    expect(card, findsNothing);

    await dose(tester, 1, ago: const Duration(minutes: 30));
    expect(card, findsOneWidget);
    expect(asked(), isEmpty, reason: 'nobody has answered');

    await answer(tester, withoutNames);
    await until(tester, () => display.shown != null, 'it starts');
    expect(display.shown, isA<ActiveWithoutNames>());
    expect(asked(), ['start']);
    final first = display.shown!;

    await dose(tester, 2, ago: const Duration(minutes: 5));
    await until(
      tester,
      () => display.shown!.lastTakenAt.isAfter(first.lastTakenAt),
      'the second dose is on show',
    );
    expect(display.shown, isA<ActiveWithoutNames>());
    expect(card, findsNothing);

    // The answer hid the names everywhere: Settings shows them again.
    await hideNames(tester, isOn: false);
    await until(
      tester,
      () => display.shown is ActiveWithNames,
      'the name is on show',
    );
    expect((display.shown! as ActiveWithNames).substance, 'MDMA');
    await hideNames(tester, isOn: true);
    await until(
      tester,
      () => display.shown is ActiveWithoutNames,
      'the name is gone',
    );
    expect(asked().toSet(), {'start', 'update'});

    final files = <bool>[];
    display.onCall = (call) {
      if (call == 'end') files.add(real.dirs.databaseFile.existsSync());
      return null;
    };
    await wipe(tester);
    expect(display.shown, isNull);
    expect(files, [true], reason: 'ended once, before the files');
    expect(real.dirs.databaseFile.existsSync(), isFalse);
    var before = asked().length;
    await spin(tester, 40);
    expect(asked(), hasLength(before), reason: 'nothing starts it again');

    // The system lists one only now, which the wipe could not see: it goes
    // while the welcome screen is there, also in a later process.
    final leftover = ActiveWithNames(
      lastTakenAt: first.lastTakenAt,
      showUntil: first.showUntil,
      substance: 'MDMA',
      isEndKnown: true,
    );
    display.shown = leftover;
    const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await until(tester, () => display.shown == null, 'the leftover goes');
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await kill(tester);
    display.shown = leftover;
    await start(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(display.shown, isNull);
    expect(real.dirs.databaseFile.existsSync(), isFalse);
    before = asked().length;

    // A new journal is asked again: the wipe took the answer too.
    await onboard(tester);
    await dose(tester, 1, ago: const Duration(minutes: 5));
    expect(card, findsOneWidget);
    expect(find.text(withNames), findsOneWidget);
    expect(asked(), hasLength(before));

    // One seen only once there is a journal goes too, without an answer.
    await kill(tester);
    display.shown = leftover;
    await start(tester);
    expect(card, findsOneWidget);
    expect(display.shown, isNull);
    await end(tester);
  });

  testWidgets(
    'ends with an experience that is deleted, and starts again '
    'with its undo',
    timeout: limit,
    (tester) async {
      await start(tester);
      await onboard(tester);
      await dose(tester, 1, ago: const Duration(minutes: 30));
      await answer(tester, withNames);
      await until(tester, () => display.shown != null, 'it starts');
      final shown = display.shown!;

      final undo = app.read(journalUndoProvider);
      final deleted = await work(
        tester,
        () => undo.deleteExperience(uuid('e1')),
      );
      await until(tester, () => display.shown == null, 'it ends');
      await work(tester, () => undo.restore(deleted));
      await until(tester, () => display.shown != null, 'it starts again');
      expect(display.shown!.lastTakenAt, shown.lastTakenAt);
      await end(tester);
    },
  );

  for (final areNamesHidden in [false, true]) {
    testWidgets(
      'after an update, with an active experience and names '
      '${areNamesHidden ? 'hidden' : 'visible'}: only the question',
      timeout: limit,
      (tester) async {
        // The version before had no live display.
        await start(tester, port: const NoLiveDisplay());
        await onboard(tester);
        if (areNamesHidden) await hideNames(tester, isOn: true);
        await dose(tester, 1, ago: const Duration(minutes: 30));
        expect(card, findsNothing);
        await kill(tester);

        // Also at the starts after the first one, while nobody answers.
        for (var n = 0; n < 2; n++) {
          await start(tester);
          expect(card, findsOneWidget);
          expect(
            find.text(withNames),
            areNamesHidden ? findsNothing : findsOneWidget,
          );
          await spin(tester, 40);
          expect(display.calls, contains('look'));
          expect(asked(), isEmpty);
          await kill(tester);
        }

        await start(tester);
        await answer(tester, areNamesHidden ? withoutNames : withNames);
        await until(tester, () => display.shown != null, 'it starts');
        expect(
          display.shown,
          areNamesHidden ? isA<ActiveWithoutNames>() : isA<ActiveWithNames>(),
        );
        await end(tester);
      },
    );
  }

  testWidgets(
    'over the channel of Android: the question, the switch, and the '
    'reminders that wait for the same permission',
    timeout: limit,
    (tester) async {
      const channel = MethodChannel(AndroidLiveDisplay.channelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final notifications = FakeLocalNotifications()..allowed = false;
      // As LiveDisplay.kt answers.
      Uint8List? shown;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'look') calls.add(call.method);
        if (call.method == 'end') {
          shown = null;
          return 'done';
        }
        if (!notifications.allowed) return 'notAllowed';
        if (call.method == 'look') return shown == null ? 'nothing' : 'onShow';
        shown = call.arguments as Uint8List;
        return 'done';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      // The dialog of the system, which stays until the user allows it.
      final dialog = Completer<void>();
      final port = AndroidLiveDisplay(
        ask: () async {
          calls.add('ask');
          await dialog.future;
          notifications.allowed = true;
        },
      );
      await tester.runAsync(real.dispose);
      real = RealPorts(liveDisplay: port);
      await start(tester, port: port, notifications: notifications);
      await onboard(tester);
      await work(
        tester,
        () => app
            .read(reminderRepositoryProvider)
            .create((id) => HydrationReminder(id: id, enabled: true)),
      );
      await dose(tester, 1, ago: const Duration(minutes: 5));
      expect(card, findsOneWidget);
      expect(calls, isEmpty);
      expect(notifications.pending, isEmpty);

      await answer(tester, withoutNames);
      // Long enough for a plan of any other reason, which finds no permission.
      await spin(tester, 40);
      expect(calls, ['ask']);
      expect(notifications.pending, isEmpty);
      dialog.complete();
      await until(tester, () => shown != null, 'it starts');
      expect(calls, ['ask', 'start']);
      expect(decodeSurfaceContent(shown!), isA<ActiveWithoutNames>());
      // The dialog paused the app and no more, so only the question tells.
      await until(
        tester,
        () => notifications.pending.isNotEmpty,
        'the reminders are planned again',
      );

      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
      await spin(tester);
      final tile = find.widgetWithText(
        SwitchListTile,
        'Show the active experience',
      );
      await tester.scrollUntilVisible(
        tile,
        200,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(tile);
      await spin(tester, 3);
      await tester.tap(tile);
      await until(tester, () => shown == null, 'the switch ends it');
      await tester.tap(tile);
      await until(tester, () => shown != null, 'the switch brings it back');
      expect(decodeSurfaceContent(shown!), isA<ActiveWithoutNames>());
      expect(calls.where((call) => call == 'ask'), hasLength(1));

      await wipe(tester);
      expect(shown, isNull);
      expect(calls.last, 'end');
      await end(tester);
    },
  );
}
