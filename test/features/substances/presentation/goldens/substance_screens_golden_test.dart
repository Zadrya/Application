// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../../pump_app.dart';
import '../screen_dataset.dart';

/// The three substance screens and the palette of a substance's color, each in
/// English and Spanish, dark and light, at 100 % and 200 % text (docs/SPEC.md,
/// Quality: substance pages in both languages, both themes and both text
/// sizes), on the small dataset of `screen_dataset.dart`.
///
/// Each surface is tall enough for the whole screen: the test checks that
/// nothing is left to scroll, so the image shows every section.
void main() {
  const screens = [
    // name, location, height at 100 %, height at 200 %
    ('catalog', '/substances', 1000.0, 1500.0),
    ('substance_mdma', '/substances/substance/MDMA', 2450.0, 5050.0),
    ('color_palette', '/substances/substance/MDMA', 1150.0, 2250.0),
    ('checker', '/substances/checker?substance=MDMA', 1500.0, 3300.0),
  ];

  for (final (screen, location, height100, height200) in screens) {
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
            await pumpApp(
              tester,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              overrides: [
                ownSubstances([
                  CustomSubstance(
                    id: '019ad2a0-0000-7000-8000-0000000000c1',
                    name: 'House blend',
                    units: 'ml',
                  ),
                ]),
              ],
            );
            final router = GoRouter.of(
              tester.element(find.byType(NavigationBar)),
            );
            if (screen == 'checker') {
              // Two more substances, so the matrix has a dangerous pair, an
              // uncertain pair and a pair without data.
              router.go(location);
              await tester.pumpAndSettle();
              for (final query in ['Caffeine', 'Ayahuasca']) {
                await tester.enterText(find.byType(TextField), query);
                await tester.pumpAndSettle();
                await tester.tap(find.widgetWithText(ListTile, query));
                await tester.pumpAndSettle();
              }
            } else {
              router.go(location);
              await tester.pumpAndSettle();
            }
            if (screen == 'color_palette') {
              await tester.tap(find.byIcon(Icons.palette_outlined));
              await tester.pumpAndSettle();
            }

            expect(tester.takeException(), isNull);
            for (final position
                in tester
                    .stateList<ScrollableState>(
                      screen == 'color_palette'
                          ? find.descendant(
                              of: find.byType(BottomSheet),
                              matching: find.byType(Scrollable),
                            )
                          : find.byType(Scrollable),
                    )
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            // The shell, not the app: the debug banner sits above it.
            await expectLater(
              screen == 'color_palette'
                  ? find.byType(BottomSheet)
                  : find.byType(AppShell),
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
