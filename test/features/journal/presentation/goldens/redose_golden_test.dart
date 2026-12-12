// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/redose_sheet.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../data/journal_test_support.dart';
import '../experience_test_support.dart';
import '../log_test_support.dart';

/// Planning a redose (UC-04): the sheet that asks which substance and
/// consumer, and the logging form in its plan mode with the suggested time;
/// each in English and Spanish, dark and light, at 100 % and 200 % text.
/// The planned dose with its "Mark as taken" button is in the experience
/// screen's goldens.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const states = [
    // name, height at 100 %, height at 200 %
    ('redose_sheet', 900.0, 1400.0),
    ('redose_form', 1700.0, 3200.0),
  ];

  for (final (state, height100, height200) in states) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${state}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            final db = openTestDatabase();
            addTearDown(db.close);
            final seeded = await seedExperience(tester, db, withExtras: false);
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            await openExperience(
              tester,
              db,
              seeded.experienceId,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            final l10n = AppLocalizations.of(
              tester.element(find.byType(NavigationBar)),
            );
            final plan = find.text(l10n.redosePlanAction);
            await tester.scrollUntilVisible(
              plan,
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(plan);
            await tester.pumpAndSettle();
            if (state == 'redose_form') {
              // The first choice: MDMA for me.
              await tester.tap(
                find
                    .descendant(
                      of: find.byType(RedoseChoiceSheet),
                      matching: find.byType(ListTile),
                    )
                    .first,
              );
              await tester.pumpAndSettle();
              // The suggested time needs the journal, read outside fake
              // time.
              for (var tries = 0; tries < 200; tries++) {
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 10)),
                );
                await tester.pumpAndSettle();
                if (find.text(l10n.redoseEstimateNote).evaluate().isNotEmpty) {
                  break;
                }
              }
              expect(find.text(l10n.redoseEstimateNote), findsOneWidget);
            }

            expect(tester.takeException(), isNull);
            // Only the sheet, or the form, must show everything.
            final shown = find.descendant(
              of: state == 'redose_sheet'
                  ? find.byType(RedoseChoiceSheet)
                  : find.byType(LogIngestionScreen),
              matching: find.byType(Scrollable),
            );
            for (final position
                in tester
                    .stateList<ScrollableState>(shown)
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            await expectLater(
              state == 'redose_sheet'
                  ? find.byType(Navigator).first
                  : find.byType(AppShell),
              matchesGoldenFile('$name.png'),
            );
            await closeApp(tester);
          });
        }
      }
    }
  }
}
