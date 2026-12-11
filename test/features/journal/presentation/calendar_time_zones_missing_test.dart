// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/presentation/calendar_grid.dart';

import 'calendar_test_support.dart';

/// This file never loads the time zone database (each test file runs in its
/// own isolate), as if `main` had not: the calendar must say so instead of
/// offering a retry that cannot help, or showing an empty month.
void main() {
  testWidgets('a missing time zone database has its own message', (
    tester,
  ) async {
    final db = calendarDatabase();
    await seedDecember(db);
    await pumpCalendar(tester, db);
    expect(
      find.text(
        'The time zone data could not be loaded, so the calendar cannot '
        'place your doses on days. Restart the app to try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsNothing);
    expect(find.byType(CalendarGrid), findsNothing);
  });
}
