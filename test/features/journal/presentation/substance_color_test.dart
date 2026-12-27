// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/presentation/calendar_screen.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';

import 'calendar_test_support.dart';

/// The color of a substance: the row on its page, the palette and the legend
/// of the calendar (docs/adr/0066-substance-colors.md).
void main() {
  setUpAll(initializeTimeZoneDatabase);

  Future<Map<String, int>> colors(AppDatabase db) async => {
    for (final row in await db.select(db.substanceColors).get())
      row.substanceRef: row.colorArgb,
  };

  Future<void> openSubstance(WidgetTester tester, String name) async {
    GoRouter.of(tester.element(find.byType(NavigationBar)))
        .go('/substances/substance/$name');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(SubstanceColorTile),
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
  }

  testWidgets('the page of a substance shows and changes its color', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 4800);
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    final db = calendarDatabase();
    final e = await addExperience(db, 1);
    await addIngestion(db, e, 'MDMA', '2026-12-05T21:30:00Z');
    await pumpCalendar(tester, db);
    expect(await colors(db), {'MDMA': SubstanceColor.pink.assignedArgb});

    await openSubstance(tester, 'MDMA');
    expect(find.text('Pink'), findsOne);
    await tester.tap(find.byType(SubstanceColorTile));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(ChoiceChip),
      ),
      findsNWidgets(24),
    );
    expect(
      tester.getSemantics(find.widgetWithText(ChoiceChip, 'Pink')),
      isSemantics(label: 'Pink', isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(find.text('Entactogen').last),
      isSemantics(isHeader: true),
    );

    // The very same color is a choice too.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pink'));
    await tester.pumpAndSettle();
    expect(await colors(db), {'MDMA': SubstanceColor.pink.argb});
    expect(find.text('Pink'), findsOne);

    await tester.tap(find.byType(SubstanceColorTile));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark green'));
    await tester.pumpAndSettle();
    expect(await colors(db), {'MDMA': SubstanceColor.darkGreen.argb});
    expect(find.text('Dark green'), findsOne);
    handle.dispose();
  });

  testWidgets('a color from a file and no color yet are named as such', (
    tester,
  ) async {
    final db = calendarDatabase();
    await db
        .into(db.substanceColors)
        .insert(
          SubstanceColorsCompanion.insert(
            substanceRef: 'MDMA',
            colorArgb: 0xFFE57373,
          ),
        );
    await pumpCalendar(tester, db);
    await openSubstance(tester, 'MDMA');
    expect(find.text('A color from an imported file'), findsOne);
    await openSubstance(tester, 'Caffeine');
    expect(find.text('Zadrya chooses one when you log it'), findsOne);
    SubstanceDot dot() => tester.widget(
      find.descendant(
        of: find.byType(SubstanceColorTile),
        matching: find.byType(SubstanceDot),
      ),
    );
    expect(dot().argb, SubstanceColor.gold.argb, reason: 'what it would get');
    // The user gives that shade to another one: the next one is shown.
    await db
        .into(db.substanceColors)
        .insert(
          SubstanceColorsCompanion.insert(
            substanceRef: 'Nicotine',
            colorArgb: SubstanceColor.gold.argb,
          ),
        );
    await tester.pumpAndSettle();
    expect(dot().argb, SubstanceColor.lightGold.argb);
  });

  testWidgets('the calendar names the families of the month', (tester) async {
    final db = calendarDatabase();
    final e = await addExperience(db, 1);
    await addIngestion(db, e, 'MDMA', '2026-12-05T21:30:00Z');
    await addIngestion(db, e, 'Caffeine', '2026-12-05T21:00:00Z');
    final other = await addExperience(db, 2);
    await addIngestion(db, other, 'Ketamine', '2026-11-10T12:00:00Z');
    // Gold is the stimulants', which MDMA must not be called for it.
    await db
        .into(db.substanceColors)
        .insert(
          SubstanceColorsCompanion.insert(
            substanceRef: 'MDMA',
            colorArgb: SubstanceColor.darkGold.argb,
          ),
        );
    await pumpCalendar(tester, db);
    Finder shown(String text) => find.descendant(
      of: find.byType(CalendarScreen),
      matching: find.text(text),
    );
    expect(shown('Stimulant'), findsOne);
    expect(shown('Entactogen'), findsNothing);
    expect(shown('Dissociative'), findsNothing);
    await tester.tap(find.byIcon(Icons.grid_on));
    await tester.pumpAndSettle();
    expect(shown('Stimulant'), findsNothing);
  });

  testWidgets('a color of another family is not in the legend', (tester) async {
    final db = calendarDatabase();
    final e = await addExperience(db, 1);
    await addIngestion(db, e, 'MDMA', '2026-12-05T21:30:00Z');
    await db
        .into(db.substanceColors)
        .insert(
          SubstanceColorsCompanion.insert(
            substanceRef: 'MDMA',
            colorArgb: SubstanceColor.gold.argb,
          ),
        );
    await pumpCalendar(tester, db);
    expect(find.text('Stimulant'), findsNothing);
    expect(find.text('Entactogen'), findsNothing);
  });

  test('a color looks the same whoever chose it, in each theme', () {
    for (final scheme in [AppTheme.lightScheme, AppTheme.darkScheme]) {
      for (final color in SubstanceColor.values) {
        expect(
          substanceColorOn(scheme, color.assignedArgb),
          substanceColorOn(scheme, color.argb),
        );
      }
      expect(
        substanceColorOn(scheme, 0x00123456),
        const Color(0xFF123456),
        reason: 'a color of a file is drawn opaque',
      );
    }
    expect(
      substanceColorOn(AppTheme.lightScheme, SubstanceColor.gold.argb),
      const Color(0xFFD89B07),
    );
  });
}
