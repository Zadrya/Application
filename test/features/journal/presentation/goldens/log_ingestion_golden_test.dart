// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../../pump_app.dart';
import '../../data/journal_test_support.dart';
import '../log_test_support.dart';

/// The logging form with a dose typed, and the interaction warning of a
/// dangerous combination, each in English and Spanish, dark and light, at
/// 100 % and 200 % text. Each surface is tall enough for the whole screen.
void main() {
  const screens = [
    // name, height at 100 %, height at 200 %
    ('log_form', 1450.0, 2300.0),
    ('log_warning', 900.0, 1700.0),
  ];

  for (final (screen, height100, height200) in screens) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${screen}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            final db = openTestDatabase();
            addTearDown(db.close);
            await tester.runAsync(
              () => IngestionRepository(database: db, clock: FixedClock(logNow))
                  .log(
                    IngestionDraft(
                      substanceRef: 'Phenelzine',
                      route: const DatasetRoute(AdministrationRoute.oral),
                      units: 'mg',
                      dose: 15,
                      startAt: logNow.subtract(const Duration(hours: 2)),
                      zoneId: 'Europe/Madrid',
                    ),
                  ),
            );
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            await pumpApp(
              tester,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              dataset: logDataset,
              overrides: logOverrides(db),
            );
            final l10n = AppLocalizations.of(
              tester.element(find.byType(NavigationBar)),
            );
            await tester.tap(find.byTooltip(l10n.logIngestionTitle));
            await tester.pumpAndSettle();
            await tester.tap(find.text(l10n.logSubstanceChoose));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField), 'MDMA');
            await tester.pumpAndSettle();
            await tester.tap(find.byType(ListTile).last);
            await tester.pumpAndSettle();
            await tester.enterText(
              find.widgetWithText(TextField, l10n.logDoseLabel),
              '120',
            );
            await tester.pumpAndSettle();
            if (screen == 'log_warning') {
              final save = find.widgetWithText(FilledButton, l10n.logSave);
              await tester.scrollUntilVisible(
                save,
                300,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.tap(save);
              await tester.pumpAndSettle();
            }
            // Clear the cursor so the image does not depend on its blink.
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();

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
              // The warning covers the tabs, bar included.
              find.byType(
                screen == 'log_warning' ? InteractionWarningScreen : AppShell,
              ),
              matchesGoldenFile('$name.png'),
            );
            await closeApp(tester);
          });
        }
      }
    }
  }
}
