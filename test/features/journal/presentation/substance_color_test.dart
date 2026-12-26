// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/core/widgets/substance_dot.dart';
import 'package:zadrya/features/journal/presentation/calendar_screen.dart';

import 'calendar_test_support.dart';

/// The colors of the substances in the calendar (docs/adr/0066-substance-colors.md).
void main() {
  setUpAll(initializeTimeZoneDatabase);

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
