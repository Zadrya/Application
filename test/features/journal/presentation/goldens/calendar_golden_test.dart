// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/presentation/calendar_grid.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../calendar_test_support.dart';

/// December 2026 (seedDecember): the month with a dot per substance, the
/// intensity mode, and the sheet of December 6, a continuation, in English
/// (weeks from Sunday) and Spanish (weeks from Monday), dark and light, at
/// 100 % and 200 % text.
///
/// Each surface is tall enough for the whole month: the test checks that
/// nothing is left to scroll, so the image shows every day and notice.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const screens = [
    // name, height at 100 %, height at 200 %
    ('calendar_month', 760.0, 1160.0),
    ('calendar_intensity', 760.0, 1160.0),
    ('calendar_day', 760.0, 1160.0),
  ];

  for (final (screen, height100, height200) in screens) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${screen}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            // The sheet is above the shell, so the image is the root
            // navigator's, without the debug banner that would cover it.
            WidgetsApp.debugAllowBannerOverride = false;
            addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
            final db = calendarDatabase();
            await seedDecember(db);
            await pumpCalendar(
              tester,
              db,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            if (screen == 'calendar_intensity') {
              await tester.tap(find.byIcon(Icons.grid_on));
              await tester.pumpAndSettle();
            }
            if (screen == 'calendar_day') {
              await tester.tap(
                find.byWidgetPredicate(
                  (w) =>
                      w is CalendarDayCell &&
                      w.day.isInMonth &&
                      w.day.date.day == 6,
                ),
              );
              await tester.pumpAndSettle();
            }
            for (final position
                in tester
                    .stateList<ScrollableState>(find.byType(Scrollable))
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole month',
              );
            }
            expect(tester.takeException(), isNull);
            await expectLater(
              screen == 'calendar_day'
                  ? find.byType(Navigator).first
                  : find.byType(AppShell),
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
