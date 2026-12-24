// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../../goldens.dart';
import '../../../journal/data/journal_test_support.dart';
import '../../../settings/settings_test_support.dart';
import '../../fake_export.dart';
import '../../fake_import_flow.dart';

/// The import screens (UC-12, ADR 0050) in English and Spanish, dark and light,
/// at 100 % and 200 % text: the start, the password after a wrong one, the
/// preview of a file with notices about it, the questions about planned doses,
/// by id and about similar ones, a replace with its typed confirmation, one of
/// a journal that cannot be exported first, a journal nothing can be added
/// to, a refused file and the summary. Each surface is tall enough for the
/// whole screen.
void main() {
  late AppDatabase db;
  setUpAll(initializeTimeZoneDatabase);
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  final screens = <(String, double, double, ImportFlowState)>[
    // name, height at 100 %, height at 200 %, state
    ('import', 520, 1000, const ImportFlowIdle()),
    (
      'import_password',
      560,
      1100,
      const ImportFlowPassword(
        attemptsLeft: 2,
        problem: ImportPasswordProblem.notOpened,
      ),
    ),
    (
      'import_preview',
      1500,
      3440,
      ImportFlowPreview(pwjPlan(zoneIsFallback: true)),
    ),
    (
      'import_questions',
      1840,
      4620,
      ImportFlowPreview(
        planOf(device: plannedJournal, file: takenJournal),
        journalChanged: true,
      ),
    ),
    (
      'import_questions_similar',
      1980,
      5120,
      ImportFlowPreview(planOf(device: plannedSimilar, file: similarJournal)),
    ),
    (
      'import_replace',
      1620,
      3760,
      ImportFlowPreview(
        planOf(
          device: deviceJournal,
          file: fileJournal,
          mode: ImportMode.replace,
        ),
      ),
    ),
    (
      'import_replace_no_export',
      1560,
      3640,
      ImportFlowPreview(unexportablePlan()),
    ),
    (
      'import_damaged',
      620,
      1240,
      const ImportFlowMergeRefused({
        ImportRecordKind.ingestion: 2,
        ImportRecordKind.timedNote: 1,
      }),
    ),
    (
      'import_refused',
      420,
      720,
      const ImportFlowRefused(ImportRefusal(ImportRefusalKind.damaged)),
    ),
    (
      'import_done',
      800,
      1320,
      ImportFlowDone(
        ImportSummary.of(planOf(device: deviceJournal, file: fileJournal)),
      ),
    ),
  ];

  for (final (screen, height100, height200, state) in screens) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${screen}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          appTest(name, (tester) async {
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            // The image holds the root navigator, under the debug banner.
            WidgetsApp.debugAllowBannerOverride = false;
            addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
            final flow = FakeImportFlow();
            await openImport(
              tester,
              db: db,
              flow: flow,
              secure: FakeSecureScreen(),
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            flow.show(state);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            for (final position
                in tester
                    .stateList<ScrollableState>(
                      find.byType(Scrollable).hitTestable(),
                    )
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            await expectLater(
              find.byType(Navigator).first,
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
