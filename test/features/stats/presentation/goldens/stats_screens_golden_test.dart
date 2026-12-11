// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../../pump_app.dart';
import '../../stats_test_data.dart';

/// The stats screens on the test journal (stats_test_data.dart), each in
/// English and Spanish, dark and light, at 100 % and 200 % text: the
/// overview of each period, the history and tolerance of MDMA, the
/// tolerance of its cross-tolerance class, an empty journal and a read
/// error.
///
/// Each surface grows to the screen's full height, measured first, so the
/// image shows every part and nothing is left to scroll.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const screens = [
    // name, location, period chip (English, Spanish), journal state
    ('stats_30_days', '/stats', null, _Journal.full),
    ('stats_26_weeks', '/stats', ('26 weeks', '26 semanas'), _Journal.full),
    ('stats_12_months', '/stats', ('12 months', '12 meses'), _Journal.full),
    ('stats_year', '/stats', ('Year', 'Año'), _Journal.full),
    ('stats_substance', '/stats/substance/MDMA', null, _Journal.full),
    ('stats_tolerance_class', '/stats/class/serotonergic', null, _Journal.full),
    ('stats_empty', '/stats', null, _Journal.empty),
    ('stats_read_error', '/stats', null, _Journal.failed),
  ];

  for (final (screen, location, chip, journal) in screens) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${screen}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            const start = 900.0;
            setGoldenSurface(tester, height: start);
            await pumpApp(
              tester,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              dataset: statsDataset,
              overrides: statsOverrides(
                ingestions: journal == _Journal.empty ? const [] : null,
                failure: journal == _Journal.failed
                    ? StateError('read failed')
                    : null,
              ),
            );
            GoRouter.of(tester.element(find.byType(NavigationBar)))
                .go(location);
            await tester.pumpAndSettle();
            if (chip != null) {
              await tester.tap(
                find.text(locale.languageCode == 'en' ? chip.$1 : chip.$2),
              );
              await tester.pumpAndSettle();
            }

            double extent() => tester
                .stateList<ScrollableState>(find.byType(Scrollable))
                .map((s) => s.position)
                .where((p) => p.axis == Axis.vertical)
                .fold(
                  0,
                  (a, p) => p.maxScrollExtent > a ? p.maxScrollExtent : a,
                );
            // A lazy list only estimates its extent: grow until it fits.
            var height = start;
            for (var i = 0; i < 8 && extent() > 0; i++) {
              height += extent();
              setGoldenSurface(tester, height: height);
              await tester.pumpAndSettle();
            }

            expect(tester.takeException(), isNull);
            expect(extent(), 0, reason: 'the surface shows the whole screen');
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

enum _Journal { full, empty, failed }
