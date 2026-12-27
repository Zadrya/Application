// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/presentation/swipe_to_delete.dart';

import 'journal_list_test_support.dart';
import 'journal_screen_test.dart' show cardTitles;

/// Deleting an experience by swiping its card in the journal list, and the
/// undo (docs/adr/0034-experience-screen.md, "Deleting an experience";
/// docs/adr/0035-journal-list.md, "Swipe to delete").
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const favorite = 'Ayahuasca ceremony';
  const untitled = 'Untitled experience';
  const night = 'Night out';
  const quiet = 'Quiet evening';
  const all = [favorite, untitled, night, quiet];
  final deleted = find.text('Experience deleted');
  final failed = find.text('Could not delete. Nothing was deleted.');

  Future<Set<Object>> rows(AppDatabase db) async => {
    ...await db.select(db.experiences).get(),
    ...await db.select(db.ingestions).get(),
  };

  Future<AppDatabase> open(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) async {
    final db = calendarDatabase();
    await seedJournal(db);
    await pumpJournal(tester, db, overrides: overrides);
    return db;
  }

  Finder card(String title) =>
      find.ancestor(of: find.text(title), matching: find.byType(SwipeToDelete));

  /// Moves the card of [title] by [part] of its width, slowly, and lets go.
  Future<void> swipe(WidgetTester tester, String title, double part) async {
    final width = tester.getSize(card(title)).width;
    await tester.timedDrag(
      find.text(title),
      Offset(width * part, 0),
      const Duration(seconds: 1),
    );
  }

  Future<void> undo(WidgetTester tester) async {
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
  }

  testWidgets('a swipe past half deletes the experience with its doses, and '
      'the undo brings all of it back', (tester) async {
    final db = await open(tester);
    final before = await rows(db);

    await swipe(tester, night, -0.7);
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(deleted, findsOneWidget);
    expect(cardTitles(tester), [favorite, untitled, quiet]);
    expect(await rows(db), hasLength(before.length - 4));

    await undo(tester);
    expect(find.text('Undone'), findsOneWidget);
    expect(await rows(db), before);
    expect(cardTitles(tester), all);
    // The card that came back can be swiped again.
    await swipe(tester, night, -0.7);
    await settle(tester);
    expect(cardTitles(tester), [favorite, untitled, quiet]);
  });

  testWidgets('the undo is offered for 10 seconds', (tester) async {
    await open(tester);
    await swipe(tester, night, -0.7);
    await settle(tester);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  group('nothing is deleted, and the card springs back, by', () {
    Future<void> expectNothing(WidgetTester tester, AppDatabase db) async {
      await settle(tester);
      expect(cardTitles(tester), all);
      expect(tester.getTopLeft(find.text(night)).dx, lessThan(40));
      expect(tester.getTopLeft(find.text(night)).dx, greaterThan(0));
      expect(find.byType(SnackBar), findsNothing);
      expect(await countExperiences(db), 4);
    }

    testWidgets('a swipe of less than half', (tester) async {
      final db = await open(tester);
      await swipe(tester, night, -0.45);
      await expectNothing(tester, db);
    });

    testWidgets('a swipe the other way', (tester) async {
      final db = await open(tester);
      await swipe(tester, night, 0.9);
      await expectNothing(tester, db);
    });

    testWidgets('a short fling, however fast', (tester) async {
      final db = await open(tester);
      final width = tester.getSize(card(night)).width;
      await tester.fling(find.text(night), Offset(width * -0.4, 0), 8000);
      await expectNothing(tester, db);
    });

    testWidgets('a swipe past half that is flung back', (tester) async {
      final db = await open(tester);
      final width = tester.getSize(card(night)).width;
      final gesture = await tester.startGesture(
        tester.getCenter(find.text(night)),
      );
      var at = Duration.zero;
      Future<void> move(double part, int ms) => gesture.moveBy(
        Offset(width * part, 0),
        timeStamp: at += Duration(milliseconds: ms),
      );
      for (var n = 0; n < 8; n++) {
        await move(-0.1, 100);
      }
      for (var n = 0; n < 3; n++) {
        await move(0.05, 10);
      }
      await gesture.up(timeStamp: at);
      await expectNothing(tester, db);
    });

    testWidgets('a swipe past half that the system interrupts', (tester) async {
      final db = await open(tester);
      final width = tester.getSize(card(night)).width;
      final gesture = await tester.startGesture(
        tester.getCenter(find.text(night)),
      );
      await gesture.moveBy(Offset(width * -0.3, 0));
      await gesture.moveBy(Offset(width * -0.6, 0));
      await tester.pump();
      expect(find.byIcon(Icons.delete), findsOneWidget);
      await gesture.cancel();
      await expectNothing(tester, db);
    });
  });

  group('a slanted swipe, 60 % of the width, by', () {
    for (final (degrees, deletes) in [
      (20, true),
      (30, true),
      (46, false),
      (60, false),
    ]) {
      for (final up in [false, true]) {
        testWidgets('$degrees degrees ${up ? 'up' : 'down'}', (tester) async {
          final db = await open(tester);
          final width = tester.getSize(card(night)).width;
          final dx = width * 0.6 + 20;
          final dy = dx * math.tan(degrees * math.pi / 180);
          final gesture = await tester.startGesture(
            tester.getCenter(find.text(night)),
          );
          // Sideways first: the list would take it as a scroll otherwise.
          await gesture.moveBy(const Offset(-20, 0));
          await gesture.moveBy(Offset(20 - dx, 0));
          await tester.pump();
          for (var n = 0; n < 10; n++) {
            await gesture.moveBy(Offset(0, (up ? -dy : dy) / 10));
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(
            find.byIcon(deletes ? Icons.delete : Icons.delete_outline),
            findsOneWidget,
          );
          await gesture.up();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 20));
          expect(
            find.byIcon(Icons.delete),
            deletes ? findsOneWidget : findsNothing,
          );
          await settle(tester);
          expect(await countExperiences(db), deletes ? 3 : 4);
          expect(find.text(night), deletes ? findsNothing : findsOneWidget);
        });
      }
    }

    testWidgets('45 degrees in a straight line', (tester) async {
      final db = await open(tester);
      final way = tester.getSize(card(night)).width * 0.6;
      await tester.timedDrag(
        find.text(night),
        Offset(-way, way),
        const Duration(seconds: 1),
      );
      await settle(tester);
      expect(await countExperiences(db), 4);
    });

    testWidgets('25 degrees in a straight line', (tester) async {
      final db = await open(tester);
      final way = tester.getSize(card(night)).width * 0.7;
      await tester.timedDrag(
        find.text(night),
        Offset(-way, way * math.tan(25 * math.pi / 180)),
        const Duration(seconds: 1),
      );
      await settle(tester);
      expect(await countExperiences(db), 3);
    });
  });

  testWidgets('the bin is filled once letting go deletes', (tester) async {
    await open(tester);
    final width = tester.getSize(card(night)).width;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(night)),
    );
    await gesture.moveBy(Offset(width * -0.1, 0));
    await gesture.moveBy(Offset(width * -0.3, 0));
    await tester.pump();
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    await gesture.moveBy(Offset(width * -0.3, 0));
    await tester.pump();
    expect(find.byIcon(Icons.delete), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    await gesture.moveBy(Offset(width * 0.4, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.delete), findsNothing);
  });

  testWidgets('the card never comes back while the journal is read again', (
    tester,
  ) async {
    final again = Completer<void>();
    late AppDatabase db;
    db = await open(
      tester,
      overrides: [
        // The list hears of the delete late.
        experiencesProvider.overrideWith((ref) async* {
          var isFirst = true;
          await for (final read
              in ref.watch(experienceRepositoryProvider).watchAll()) {
            if (!isFirst) await again.future;
            isFirst = false;
            yield read;
          }
        }),
      ],
    );
    await swipe(tester, night, -0.7);
    for (var n = 0; n < 60; n++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.text(night).evaluate().isEmpty) continue;
      expect(n, lessThan(25), reason: 'the card leaves');
      expect(
        tester.getTopLeft(find.text(night)).dx,
        lessThan(0),
        reason: 'frame $n',
      );
    }
    expect(deleted, findsOneWidget);
    expect(await countExperiences(db), 3);
    expect(cardTitles(tester), [favorite, untitled, quiet]);

    again.complete();
    await tester.pumpAndSettle();
    expect(cardTitles(tester), [favorite, untitled, quiet]);
    await undo(tester);
    expect(cardTitles(tester), all);
  });

  testWidgets('of two deletes, the undo brings back the second', (
    tester,
  ) async {
    final db = await open(tester);
    await swipe(tester, night, -0.7);
    // Without waiting for the first one.
    await swipe(tester, quiet, -0.7);
    await settle(tester);
    expect(cardTitles(tester), [favorite, untitled]);
    expect(find.text('Undo'), findsOneWidget);
    await undo(tester);
    expect(cardTitles(tester), [favorite, untitled, quiet]);
    expect(await countExperiences(db), 3);
  });

  testWidgets('a delete that fails puts the card back and says so', (
    tester,
  ) async {
    final db = await open(tester);
    await db.customStatement(
      'CREATE TRIGGER refuse BEFORE DELETE ON experience '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    for (var n = 0; n < 2; n++) {
      await swipe(tester, night, -0.7);
      await settle(tester);
      expect(failed, findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(cardTitles(tester), all);
      expect(tester.getTopLeft(find.text(night)).dx, greaterThan(0));
      expect(tester.getSize(card(night)).height, greaterThan(48));
      expect(await countExperiences(db), 4);
    }
  });

  testWidgets('an experience that is gone already is not deleted again', (
    tester,
  ) async {
    final db = await open(tester);
    // Without telling the list.
    await db.customStatement(
      "DELETE FROM experience WHERE title = 'Night out'",
    );
    await swipe(tester, night, -0.7);
    await settle(tester);
    expect(find.textContaining('is not in the journal'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('the undo works from another tab', (tester) async {
    final db = await open(tester);
    final before = await rows(db);
    await swipe(tester, night, -0.7);
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await undo(tester);
    expect(find.text('Undone'), findsOneWidget);
    expect(await rows(db), before);
    await tester.tap(find.byIcon(Icons.event_note_outlined));
    await tester.pumpAndSettle();
    expect(cardTitles(tester), all);
  });

  testWidgets('a swipe let go just before another tab opens still deletes', (
    tester,
  ) async {
    final db = await open(tester);
    await swipe(tester, night, -0.7);
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(await countExperiences(db), 3);
    expect(deleted, findsOneWidget);
  });

  testWidgets('the undo adds nothing to a journal an import put in place', (
    tester,
  ) async {
    final db = await open(tester);
    await swipe(tester, night, -0.7);
    await settle(tester);
    db.markJournalReplaced();
    await undo(tester);
    expect(find.textContaining('Could not undo'), findsOneWidget);
    expect(await countExperiences(db), 3);
  });

  testWidgets('a search stays, and the last experience leaves the empty '
      'journal', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'evening');
    await tester.pumpAndSettle();
    expect(cardTitles(tester), [quiet]);
    await swipe(tester, quiet, -0.7);
    await settle(tester);
    expect(cardTitles(tester), isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'evening',
    );
    await undo(tester);
    expect(cardTitles(tester), [quiet]);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    for (final title in all) {
      await swipe(tester, title, -0.7);
      await settle(tester);
    }
    expect(find.textContaining('Nothing logged yet'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await undo(tester);
    expect(cardTitles(tester), [quiet]);
  });

  testWidgets('a screen reader has an action for it', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    final node = tester.getSemantics(
      find.ancestor(
        of: find.text(night),
        matching: find.byType(MergeSemantics),
      ),
    );
    const action = CustomSemanticsAction(label: 'Delete experience');
    tester.binding.renderViews.first.owner!.semanticsOwner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(action),
    );
    await tester.pumpAndSettle();
    expect(cardTitles(tester), [favorite, untitled, quiet]);
    expect(find.text('Undo'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('with reduced motion the card goes at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await swipe(tester, night, -0.4);
    await tester.pump();
    expect(tester.getTopLeft(find.text(night)).dx, greaterThan(0));
    await swipe(tester, night, -0.7);
    await tester.pump();
    expect(find.text(night), findsNothing);
    await tester.pumpAndSettle();
    expect(deleted, findsOneWidget);
  });

  for (final (direction, part, deletes) in [
    (TextDirection.ltr, -0.7, 1),
    (TextDirection.ltr, 0.7, 0),
    (TextDirection.rtl, 0.7, 1),
    (TextDirection.rtl, -0.7, 0),
  ]) {
    testWidgets('$direction, by $part: $deletes', (tester) async {
      var count = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: Center(
              child: SizedBox(
                width: 400,
                child: SwipeToDelete(
                  onDelete: () => count++,
                  child: const ColoredBox(
                    color: Colors.black,
                    child: SizedBox(width: 400, height: 80),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.timedDrag(
        find.byType(SwipeToDelete),
        Offset(400 * part, 0),
        const Duration(seconds: 1),
        warnIfMissed: false,
      );
      await settle(tester);
      expect(count, deletes);
    });
  }
}

/// Waits for the card to leave, whose delete is on a timer, and for the rest.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(SwipeToDelete.step);
  await tester.pump(SwipeToDelete.step);
  await tester.pumpAndSettle();
}

Future<int> countExperiences(AppDatabase db) async =>
    (await db.select(db.experiences).get()).length;
