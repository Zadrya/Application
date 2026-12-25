// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../journal/presentation/journal_list_test_support.dart';
import '../../../settings/settings_test_support.dart' show storeSetting;
import '../../data/fake_live_display.dart';

/// The question about the live display above the journal, with names that may
/// be shown and with names that Settings hides; in English and Spanish, dark
/// and light, at 100 % and 200 % text. Nothing is left to scroll.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  for (final screen in ['question', 'question_hidden']) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              'live_display_${screen}_${brightness.name}_'
              '${locale.languageCode}_${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            setGoldenSurface(tester, height: scale == 1 ? 900 : 2000);
            final db = calendarDatabase();
            final id = await addListExperience(
              db,
              1,
              sortAt: '2026-12-01T10:00:00Z',
              title: 'Sunday',
            );
            await addListIngestion(db, id, 'MDMA', '2026-12-01T10:00:00Z');
            if (screen == 'question_hidden') {
              await storeSetting(db, 'privacy.hideSubstanceNames', 'true');
            }
            final display = FakeLiveDisplay();
            await pumpJournal(
              tester,
              db,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              overrides: [liveDisplayPortProvider.overrideWithValue(display)],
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
          });
        }
      }
    }
  }
}
