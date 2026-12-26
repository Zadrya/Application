// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/journal/application/journal_list_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../journal_list_test_support.dart';

/// The journal list (seedJournal) in each state: the list, a search with
/// results, a search with none, an empty journal, a read that failed, rows
/// that could not be read, custom substance names that could not be read
/// (with the notice and its retry), loading, and a card swiped far enough to
/// be deleted; in English and Spanish,
/// dark and light, at 100 % and 200 % text.
///
/// Each surface is tall enough for the whole list: the test checks that
/// nothing is left to scroll, so the image shows every card and notice.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  const states = [
    'journal_list',
    'journal_search',
    'journal_no_results',
    'journal_empty',
    'journal_error',
    'journal_problems',
    'journal_names_unavailable',
    'journal_loading',
    'journal_swipe',
  ];

  for (final state in states) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${state}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            // Two more cards and two notices need more room.
            final extra = switch (state) {
              'journal_problems' => 1.15,
              'journal_names_unavailable' => 1.15,
              _ => 1.0,
            };
            setGoldenSurface(tester, height: (scale == 1 ? 900 : 1800) * extra);
            final db = calendarDatabase();
            if (state != 'journal_empty') await seedJournal(db);
            if (state == 'journal_problems') await seedProblems(db);
            await pumpJournal(
              tester,
              db,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              settle: state != 'journal_loading',
              overrides: [
                if (state == 'journal_error')
                  experiencesProvider.overrideWith(
                    (ref) => Stream.error(StateError('locked')),
                  ),
                if (state == 'journal_names_unavailable')
                  customSubstancesProvider.overrideWith(
                    (ref) => Stream.error(StateError('locked')),
                  ),
                if (state == 'journal_loading')
                  journalListSourceProvider.overrideWith(
                    (ref) => Completer<JournalListSource>().future,
                  ),
              ],
            );
            if (state == 'journal_loading') {
              for (var i = 0; i < 10; i++) {
                await tester.pump(const Duration(milliseconds: 100));
              }
            }
            if (state == 'journal_search') {
              await tester.enterText(find.byType(TextField), 'cafe');
              await tester.pump();
            }
            if (state == 'journal_no_results') {
              await tester.enterText(find.byType(TextField), 'zebra');
              await tester.pump();
            }
            if (state == 'journal_swipe') {
              final card = find.text('Night out');
              final gesture = await tester.startGesture(tester.getCenter(card));
              await gesture.moveBy(const Offset(-40, 0));
              await gesture.moveBy(const Offset(-240, 0));
              await tester.pump();
            }
            // The cursor blinks; the image must not depend on when.
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pump();
            for (final position
                in tester
                    .stateList<ScrollableState>(find.byType(Scrollable))
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole list',
              );
            }
            expect(tester.takeException(), isNull);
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
