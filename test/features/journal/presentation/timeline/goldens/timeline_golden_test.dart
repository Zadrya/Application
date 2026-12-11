// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:zadrya/features/journal/presentation/timeline/experience_timeline.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../../../goldens.dart';
import '../timeline_scenarios.dart';

/// The timeline in English and Spanish, dark and light, at 100 % and 200 %
/// text (docs/SPEC.md, Quality: timeline goldens), for a single ingestion,
/// several substances with a planned redose and a note, an infusion,
/// missing and approximate data (with the undrawn effects of a real and
/// a planned dose), and the drag readout.
void main() {
  setUpAll(tz_data.initializeTimeZones);

  final cases = {...scenarios().keys, 'drag'};
  for (final name in cases) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final file =
              'timeline_${name}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(file, (tester) async {
            final surface = scale == 1 ? 1000.0 : 2000.0;
            setGoldenSurface(tester, height: surface);
            await pumpTimeline(
              tester,
              scenarios()[name == 'drag' ? 'single' : name]!,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            if (name == 'drag') {
              // From now (22:40) back an hour to 21:40, a third of the way
              // up the come-up, with the adjust actions a drag also drives.
              final handle = tester.ensureSemantics();
              final plot = find.semantics.byAction(SemanticsAction.increase);
              for (var i = 0; i < 4; i++) {
                tester.semantics.decrease(plot);
              }
              await tester.pumpAndSettle();
              handle.dispose();
            }
            expect(tester.takeException(), isNull);
            expect(find.byType(ExperienceTimeline), findsOneWidget);
            final timeline = find.byKey(timelineBox);
            expect(
              tester.getRect(timeline).bottom,
              lessThanOrEqualTo(surface),
              reason: 'the surface shows the whole timeline',
            );
            await expectLater(timeline, matchesGoldenFile('$file.png'));
          });
        }
      }
    }
  }
}
