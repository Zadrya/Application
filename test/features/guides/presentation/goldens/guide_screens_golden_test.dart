// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../../pump_app.dart';

/// The guide list and two guides (drug checking: headings, paragraphs, a
/// bullet list, links and sources; emergency: numbered steps too), each in
/// English and Spanish, dark and light, at 100 % and 200 % text, on the
/// bundled guides.
///
/// Each surface is tall enough for the whole screen: the test checks that
/// nothing is left to scroll, so the image shows every block.
void main() {
  const screens = [
    // name, location, height at 100 %, height at 200 %
    ('guides', '/guides', 1100.0, 2800.0),
    ('guide_drug_checking', '/guides/drug-checking', 2250.0, 6700.0),
    ('guide_emergency', '/guides/emergency', 3500.0, 11100.0),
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
            );
            GoRouter.of(tester.element(find.byType(NavigationBar)))
                .go(location);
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
            // The shell, not the app: the debug banner sits above it.
            await expectLater(
              find.byType(AppShell),
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
