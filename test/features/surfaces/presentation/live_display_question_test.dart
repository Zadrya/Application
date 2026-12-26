// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/presentation/swipe_to_delete.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../journal/presentation/journal_list_test_support.dart';
import '../../settings/settings_test_support.dart' show storeSetting;
import '../application/provider_updates.dart';
import '../data/fake_live_display.dart';

/// The question about the live display and its switch in Settings
/// (docs/adr/0062-live-display.md, "The answer").
void main() {
  late AppDatabase db;
  late FakeLiveDisplay display;

  setUp(() {
    db = calendarDatabase();
    display = FakeLiveDisplay();
  });

  const title = 'Show the active experience on the Lock Screen?';
  const withNames = 'With substance names';
  const withoutNames = 'Without substance names';

  Future<void> addDose() async {
    final id = await addListExperience(db, 1, sortAt: '2026-12-01T10:00:00Z');
    await addListIngestion(db, id, 'MDMA', '2026-12-01T10:00:00Z');
  }

  Future<void> open(WidgetTester tester, {LiveDisplayPort? port}) =>
      pumpJournal(tester, db, liveDisplay: port ?? display);

  Future<Map<String, String>> stored() async => {
    for (final row in await db.select(db.settings).get())
      if (row.key != SettingKey.liveDisplayRecord.name) row.key: row.value,
  };

  Future<void> answer(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('the question', () {
    testWidgets('is not asked where no live display is possible', (
      tester,
    ) async {
      await addDose();
      await pumpJournal(tester, db);
      expect(find.byType(Card), findsWidgets);
      expect(find.text(title), findsNothing);
    });

    testWidgets('waits for the first dose', (tester) async {
      await open(tester);
      expect(find.text(title), findsNothing);
      await addDose();
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('does not count a planned dose, nor one of someone else', (
      tester,
    ) async {
      final id = await addListExperience(db, 1, sortAt: '2026-12-01T10:00:00Z');
      await addListIngestion(
        db,
        id,
        'MDMA',
        '2026-12-01T10:00:00Z',
        planned: true,
      );
      await addListIngestion(db, id, 'Caffeine', '2026-12-01T10:00:00Z');
      await (db.update(db.ingestions)
            ..where((i) => i.substanceRef.equals('Caffeine')))
          .write(const IngestionsCompanion(consumerName: Value('Sam')));
      await open(tester);
      expect(find.text(title), findsNothing);
    });

    testWidgets('with names stores the wish and leaves the names alone', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      await answer(tester, withNames);
      expect(await stored(), {'liveDisplay.wanted': 'true'});
      expect(find.text(title), findsNothing);
    });

    testWidgets('without names hides them everywhere outside the app', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      expect(find.textContaining('also hidden in widgets'), findsOneWidget);
      await answer(tester, withoutNames);
      expect(await stored(), {
        'liveDisplay.wanted': 'true',
        'privacy.hideSubstanceNames': 'true',
      });
      expect(find.text(title), findsNothing);
    });

    testWidgets('not at all is an answer too', (tester) async {
      await addDose();
      await open(tester);
      await answer(tester, 'Not at all');
      expect(await stored(), {'liveDisplay.wanted': 'false'});
      expect(find.text(title), findsNothing);
      expect(display.calls, isNot(contains('start')));
    });

    for (final (locale, answers, note) in [
      (
        const Locale('en', 'US'),
        [withNames, withoutNames, 'Not at all'],
        'If you choose "Without substance names", they are also hidden in '
            'widgets and in every other notification.',
      ),
      (
        const Locale('es', 'ES'),
        [
          'Con nombres de sustancias',
          'Sin nombres de sustancias',
          'No mostrarla',
        ],
        'Si eliges «Sin nombres de sustancias», también se ocultan en los '
            'widgets y en todas las demás notificaciones.',
      ),
    ]) {
      testWidgets('gives a screen reader the consequence first, then answers '
          'of equal weight (${locale.languageCode})', (tester) async {
        final handle = tester.ensureSemantics();
        await addDose();
        await pumpJournal(tester, db, locale: locale, liveDisplay: display);
        final read = tester.semantics
            .simulatedAccessibilityTraversal()
            .map((node) => node.label)
            .toList();
        final from = read.indexWhere((label) => label.endsWith(note));
        expect(from, isNonNegative);
        expect(read.sublist(from + 1, from + 4), answers);
        for (final label in answers) {
          expect(
            tester.getSemantics(find.text(label)),
            matchesSemantics(
              label: label,
              isButton: true,
              isFocusable: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              hasFocusAction: true,
            ),
          );
        }
        final sizes = {
          for (final button in tester.widgetList<OutlinedButton>(
            find.byType(OutlinedButton),
          ))
            tester.getSize(find.byWidget(button)),
        };
        expect(sizes, hasLength(1));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }

    for (final (locale, title, body) in [
      (const Locale('en', 'US'), title, 'Anyone who can see the phone'),
      (
        const Locale('es', 'ES'),
        '¿Mostrar la experiencia activa en la pantalla de bloqueo?',
        'Cualquiera que vea el teléfono',
      ),
    ]) {
      /// The smallest phone, with a status bar and three buttons below.
      Future<Rect> openSmall(WidgetTester tester, {double scale = 1}) async {
        const bars = FakeViewPadding(top: 24, bottom: 48);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(320, 640)
          ..padding = bars
          ..viewPadding = bars;
        addTearDown(tester.view.reset);
        for (var n = 1; n <= 2; n++) {
          final at = '2026-12-0${3 - n}T10:00:00Z';
          final id = await addListExperience(
            db,
            n,
            sortAt: at,
            title: 'Day $n',
          );
          await addListIngestion(db, id, 'MDMA', at);
        }
        await pumpJournal(
          tester,
          db,
          locale: locale,
          textScale: scale,
          liveDisplay: display,
        );
        return tester.getRect(find.byType(ListView));
      }

      testWidgets('leaves the latest experience in view on a small phone, with '
          'the warning (${locale.languageCode})', (tester) async {
        final view = await openSmall(tester);
        final card = find.ancestor(
          of: find.text('Day 1'),
          matching: find.byType(Card),
        );
        expect(
          find.descendant(of: card, matching: find.textContaining('2026')),
          findsOneWidget,
        );
        var last = view.top;
        // In this order, and each one whole.
        for (final part in [
          card,
          find.text(title),
          find.textContaining(body),
        ]) {
          final rect = tester.getRect(part);
          expect(rect.top, greaterThanOrEqualTo(last));
          expect(rect.bottom, lessThanOrEqualTo(view.bottom));
          last = rect.bottom;
        }
      });

      testWidgets('is whole with large text on a small phone, and its answers '
          'can be reached (${locale.languageCode})', (tester) async {
        final view = await openSmall(tester, scale: 2);
        expect(tester.takeException(), isNull);
        final buttons = find.byType(OutlinedButton, skipOffstage: false);
        await tester.scrollUntilVisible(
          find.text(title),
          100,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(buttons, findsNWidgets(3));
        for (var n = 0; n < 3; n++) {
          await tester.ensureVisible(buttons.at(n));
          await tester.pumpAndSettle();
          final rect = tester.getRect(buttons.at(n));
          expect(rect.top, greaterThanOrEqualTo(view.top));
          expect(rect.bottom, lessThanOrEqualTo(view.bottom));
          expect(rect.height, greaterThanOrEqualTo(48));
        }
        expect(tester.takeException(), isNull);
        await tester.tap(buttons.at(2));
        await tester.pumpAndSettle();
        expect(await stored(), {'liveDisplay.wanted': 'false'});
      });
    }

    testWidgets('comes between the first experience and the next, and not '
        'during a search', (tester) async {
      for (var n = 1; n <= 3; n++) {
        final at = '2026-12-0${4 - n}T10:00:00Z';
        final id = await addListExperience(db, n, sortAt: at, title: 'Day $n');
        await addListIngestion(db, id, 'MDMA', at);
      }
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 1600);
      addTearDown(tester.view.reset);
      await open(tester);
      final tops = [
        for (final text in ['Day 1', title, 'Day 2', 'Day 3'])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, [...tops]..sort());

      await tester.enterText(find.byType(TextField), 'day');
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      for (var n = 1; n <= 3; n++) {
        expect(find.text('Day $n'), findsOneWidget);
      }
    });

    testWidgets('keeps its place while a card is deleted and comes back', (
      tester,
    ) async {
      for (var n = 1; n <= 3; n++) {
        final at = '2026-12-0${4 - n}T10:00:00Z';
        final id = await addListExperience(db, n, sortAt: at, title: 'Day $n');
        await addListIngestion(db, id, 'MDMA', at);
      }
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 1600);
      addTearDown(tester.view.reset);
      await open(tester);
      void expectOrder(List<String> texts) {
        final tops = [
          for (final text in texts) tester.getTopLeft(find.text(text)).dy,
        ];
        expect(tops, [...tops]..sort());
      }

      await tester.timedDrag(
        find.text('Day 2'),
        const Offset(-300, 0),
        const Duration(seconds: 1),
      );
      await tester.pump();
      await tester.pump(SwipeToDelete.step);
      await tester.pump(SwipeToDelete.step);
      await tester.pumpAndSettle();
      expect(find.text('Day 2'), findsNothing);
      expectOrder(['Day 1', title, 'Day 3']);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expectOrder(['Day 1', title, 'Day 2', 'Day 3']);
    });

    testWidgets('comes under a pinned favorite, above the newest '
        'experience', (tester) async {
      for (final (n, at, title) in [
        (1, '2026-11-01T10:00:00Z', 'Favorite'),
        (2, '2026-12-01T10:00:00Z', 'Newest'),
      ]) {
        final id = await addListExperience(
          db,
          n,
          sortAt: at,
          title: title,
          favorite: n == 1,
        );
        await addListIngestion(db, id, 'MDMA', at);
      }
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 1600);
      addTearDown(tester.view.reset);
      await open(tester);
      final tops = [
        for (final text in ['Favorite', title, 'Newest'])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, [...tops]..sort());
    });

    testWidgets('does not offer names that Settings hides', (tester) async {
      await addDose();
      await storeSetting(db, 'privacy.hideSubstanceNames', 'true');
      await open(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.text(withNames), findsNothing);
      expect(find.textContaining('hidden in Settings'), findsOneWidget);
      await answer(tester, withoutNames);
      expect((await stored())['privacy.hideSubstanceNames'], 'true');
    });

    for (final value in ['true', 'false', '"yes"']) {
      testWidgets('is not asked again over a stored $value', (tester) async {
        await addDose();
        await storeSetting(db, 'liveDisplay.wanted', value);
        await open(tester);
        expect(find.text(title), findsNothing);
      });
    }

    testWidgets('stays, and says so, when the answer cannot be saved', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      await hideTable(db, 'setting');
      await answer(tester, withoutNames);
      expect(
        find.text('The setting could not be saved. Nothing was changed.'),
        findsOneWidget,
      );
      expect(find.text(title), findsOneWidget);
      await showTable(db, 'setting');
      expect(await stored(), isEmpty);
    });

    testWidgets('keeps the first of two answers tapped at once', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      await tester.tap(find.text('Not at all'));
      await tester.tap(find.text(withNames));
      await tester.pumpAndSettle();
      expect(await stored(), {'liveDisplay.wanted': 'false'});
      expect(find.text(title), findsNothing);
      expect(display.calls, isNot(contains('start')));
    });

    testWidgets('takes no other answer while one is being saved', (
      tester,
    ) async {
      await addDose();
      await open(tester);
      final gate = Completer<void>();
      final busy = db.transaction(() => gate.future);
      await tester.pump();
      await tester.tap(find.text('Not at all'));
      await tester.pump();
      final buttons = tester.widgetList<OutlinedButton>(
        find.byType(OutlinedButton),
      );
      expect(buttons, hasLength(3));
      expect(buttons.map((b) => b.onPressed), everyElement(isNull));
      gate.complete();
      await tester.pumpAndSettle();
      await busy;
      expect(await stored(), {'liveDisplay.wanted': 'false'});
    });

    testWidgets('can be answered again after an answer that was not '
        'saved', (tester) async {
      await addDose();
      await open(tester);
      await hideTable(db, 'setting');
      await answer(tester, withNames);
      await showTable(db, 'setting');
      await answer(tester, 'Not at all');
      expect(await stored(), {'liveDisplay.wanted': 'false'});
    });

    testWidgets('goes with the only dose, and stores nothing', (tester) async {
      await addDose();
      await open(tester);
      expect(find.text(title), findsOneWidget);
      await db.delete(db.ingestions).go();
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      expect(await stored(), isEmpty);
    });

    for (final (what, allows, isTold) in [
      ('still does not allow it', false, true),
      ('allows it once asked', true, false),
    ]) {
      testWidgets('a yes on a phone that $what', (tester) async {
        display
          ..state = LiveDisplayState.notAllowed
          ..allowsWhenAsked = allows;
        final asking = Completer<void>();
        display.onCall = (call) => call == 'ask' ? asking.future : null;
        await addDose();
        await open(tester);
        await answer(tester, withNames);
        expect(display.calls, contains('ask'));
        // Not before the user has answered the system.
        expect(find.byType(SnackBar), findsNothing);
        asking.complete();
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Nothing is shown until you allow it'),
          isTold ? findsOneWidget : findsNothing,
        );
        expect((await stored())['liveDisplay.wanted'], 'true');
      });
    }

    testWidgets('says it once after a yes that had to be given twice', (
      tester,
    ) async {
      display.state = LiveDisplayState.notAllowed;
      await addDose();
      await open(tester);
      await hideTable(db, 'setting');
      await answer(tester, withNames);
      await showTable(db, 'setting');
      await answer(tester, withNames);
      final messenger = tester.state<ScaffoldMessengerState>(
        find.byType(ScaffoldMessenger).first,
      )..removeCurrentSnackBar();
      await tester.pumpAndSettle();
      final message = find.textContaining('Nothing is shown until you allow');
      expect(message, findsOneWidget);
      messenger.removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(message, findsNothing);
    });

    testWidgets('says it once the system has said so, not before', (
      tester,
    ) async {
      display
        ..state = LiveDisplayState.notAllowed
        ..onCall = (call) {
          if (call == 'ask') display.state = LiveDisplayState.unknown;
          return null;
        };
      await addDose();
      await open(tester);
      await answer(tester, withNames);
      expect(display.calls, contains('ask'));
      expect(find.byType(SnackBar), findsNothing);
      display.state = LiveDisplayState.notAllowed;
      await tester.pump(LiveDisplayController.retries.first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Nothing is shown until you allow'),
        findsOneWidget,
      );
    });

    testWidgets('says nothing in Settings after a yes that was not stored', (
      tester,
    ) async {
      display.state = LiveDisplayState.notAllowed;
      await addDose();
      await open(tester);
      await hideTable(db, 'setting');
      await answer(tester, withNames);
      await showTable(db, 'setting');
      await answer(tester, 'Not at all');
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .clearSnackBars();
      await storeSetting(db, 'liveDisplay.wanted', 'true');
      await tester.pumpAndSettle();
      expect(display.calls, contains('ask'));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says nothing once it was turned off before the system '
        'answered', (tester) async {
      display
        ..state = LiveDisplayState.notAllowed
        ..onCall = (call) {
          if (call == 'ask') display.state = LiveDisplayState.unknown;
          return null;
        };
      await addDose();
      await open(tester);
      await answer(tester, withNames);
      await storeSetting(db, 'liveDisplay.wanted', 'false');
      await tester.pumpAndSettle();
      display.state = LiveDisplayState.notAllowed;
      await tester.pump(LiveDisplayController.retries.first);
      await tester.pumpAndSettle();
      expect(display.calls.last, 'look');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a no on a phone that does not allow it says nothing', (
      tester,
    ) async {
      display.state = LiveDisplayState.notAllowed;
      await addDose();
      await open(tester);
      await answer(tester, 'Not at all');
      expect(find.byType(SnackBar), findsNothing);
      expect(display.calls, isNot(contains('ask')));
    });

    testWidgets('makes room for a search', (tester) async {
      await addDose();
      await open(tester);
      await tester.enterText(find.byType(TextField), 'mdma');
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
    });
  });

  group('the switch in Settings', () {
    final tile = find.widgetWithText(
      SwitchListTile,
      'Show the active experience',
    );

    Future<void> openSettings(WidgetTester tester) async {
      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('is not there where no live display is possible', (
      tester,
    ) async {
      await pumpJournal(tester, db);
      await openSettings(tester);
      await scrollTo(
        tester,
        find.widgetWithText(SwitchListTile, 'Hide substance names'),
      );
      expect(tile, findsNothing);
    });

    testWidgets('is off without an answer, and changes it', (tester) async {
      await open(tester);
      await openSettings(tester);
      await scrollTo(tester, tile);
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(await stored(), {'liveDisplay.wanted': 'true'});
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(await stored(), {'liveDisplay.wanted': 'false'});
    });

    testWidgets('is off over a value that cannot be understood', (
      tester,
    ) async {
      await storeSetting(db, 'liveDisplay.wanted', '"yes"');
      await open(tester);
      await openSettings(tester);
      await scrollTo(tester, tile);
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      expect(find.textContaining('could not be understood'), findsOneWidget);
    });

    testWidgets('says when the phone does not allow it, while it is '
        'on', (tester) async {
      display.state = LiveDisplayState.notAllowed;
      await open(tester);
      await openSettings(tester);
      await scrollTo(tester, tile);
      final note = find.textContaining('The settings of the phone do not');
      expect(note, findsNothing);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(note, findsNothing);
    });
  });
}
