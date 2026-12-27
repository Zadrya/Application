// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../../pump_app.dart';
import '../../data/journal_test_support.dart';
import '../log_test_support.dart';
import '../own_substance_form_test.dart' show lithiumDataset;

/// The user's own substances: the logging picker with a search, the form with
/// a catalog name and with a unit that cannot change, and the page of one the
/// catalog lists, each in English and Spanish, dark and light, at 100 % and
/// 200 % text, on the width of a phone.
void main() {
  const screens = [
    // name, height at 100 %, height at 200 %
    ('own_substance_picker', 700.0, 700.0),
    ('own_substance_form', 800.0, 1650.0),
    ('own_substance_edit', 800.0, 1500.0),
    ('own_substance_page', 950.0, 2000.0),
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
            final lithium = (await tester.runAsync(() => _seed(db)))!;
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            await pumpApp(
              tester,
              dataset: screen == 'own_substance_page'
                  ? lithiumDataset
                  : logDataset,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              overrides: logOverrides(db),
            );
            final l10n = AppLocalizations.of(
              tester.element(find.byType(AppShell)),
            );
            final router = GoRouter.of(
              tester.element(find.byType(NavigationBar)),
            );
            switch (screen) {
              case 'own_substance_picker':
                await tester.tap(find.byTooltip(l10n.logIngestionTitle));
                await tester.pumpAndSettle();
                await tester.tap(find.text(l10n.logSubstanceChoose));
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField), 'li');
              case 'own_substance_form':
                router.go('/substances');
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField), 'Molly');
                await tester.pumpAndSettle();
                await tester.tap(find.byType(AddOwnSubstanceButton));
              case 'own_substance_edit':
                router.go('/substances/own/$lithium');
                await tester.pumpAndSettle();
                final edit = find.text(l10n.ownSubstanceEdit);
                await tester.scrollUntilVisible(
                  edit,
                  200,
                  scrollable: find.byType(Scrollable).last,
                );
                await tester.tap(edit);
              default:
                router.go('/substances/own/$lithium');
            }
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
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

/// Adds a Lithium of the user's own with one dose; gives its id.
Future<String> _seed(AppDatabase db) async {
  final clock = FixedClock(logNow);
  final lithium = await CustomSubstanceRepository(db, clock: clock)
      .createSubstance(
        name: 'Lithium',
        units: 'mg',
        description: 'Lithium carbonate, 300 mg tablets, in the evening.',
      );
  await IngestionRepository(database: db, clock: clock).log(
    IngestionDraft(
      substanceRef: lithium.id,
      route: const DatasetRoute(AdministrationRoute.oral),
      units: 'mg',
      dose: 300,
      startAt: logNow,
      zoneId: 'Europe/Madrid',
    ),
  );
  return lithium.id;
}
