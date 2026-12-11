// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/presentation/calendar_labels.dart';

void main() {
  // CLDR week data through intl (docs/adr/0032-calendar-screen.md).
  for (final (tag, weekday) in [
    ('en-US', DateTime.sunday),
    ('en', DateTime.sunday),
    ('en-GB', DateTime.monday),
    ('en_GB', DateTime.monday),
    ('es', DateTime.monday),
    ('es-ES', DateTime.monday),
    ('es-MX', DateTime.sunday),
    ('es-US', DateTime.sunday),
    ('ar-EG', DateTime.saturday),
    ('xx-YY', DateTime.monday),
  ]) {
    test('$tag starts the week on weekday $weekday', () {
      expect(firstWeekdayForLocale(tag), weekday);
    });
  }
}
