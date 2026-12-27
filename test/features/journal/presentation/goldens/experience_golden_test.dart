// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../data/journal_test_support.dart';
import '../experience_test_support.dart';
import '../log_test_support.dart';

/// The experience screen: with ratings and notes, without them, an
/// experience that is not stored, and one with rows that could not be read;
/// each in English and Spanish, dark and light, at 100 % and 200 % text.
/// Each surface is tall enough for the whole screen.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const states = [
    // name, height at 100 %, height at 200 %
    ('experience_normal', 2000.0, 3800.0),
    ('experience_empty', 1800.0, 3400.0),
    ('experience_not_found', 500.0, 700.0),
    ('experience_problems', 2000.0, 3900.0),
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
            var id = '019ad2a0-0000-7000-8000-0000000000e9';
            if (state != 'experience_not_found') {
              final seeded = await seedExperience(
                tester,
                db,
                withExtras: state != 'experience_empty',
              );
              id = seeded.experienceId;
              // The test dataset gives MDMA no class, so it would be grey.
              await tester.runAsync(
                () => db
                    .into(db.substanceColors)
                    .insert(
                      SubstanceColorsCompanion.insert(
                        substanceRef: 'MDMA',
                        colorArgb: SubstanceColor.pink.assignedArgb,
                      ),
                    ),
              );
            }
            if (state == 'experience_problems') {
              await tester.runAsync(
                () => insertRawIngestion(
                  db,
                  id: '019ad2a0-0000-7000-8000-000000000008',
                  experienceId: id,
                  substanceRef: ' ',
                  startAt: logNow.millisecondsSinceEpoch,
                ),
              );
            }
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            await openExperience(
              tester,
              db,
              id,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );

            expect(tester.takeException(), isNull);
            for (final position
                in tester
                    .stateList<ScrollableState>(find.byType(Scrollable))
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            await expectLater(
              find.byType(AppShell),
              matchesGoldenFile('$name.png'),
            );
            await closeApp(tester);
          });
        }
      }
    }
  }
}
