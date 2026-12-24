// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../../goldens.dart';
import '../../../journal/data/journal_test_support.dart';
import '../../../onboarding/fake_initialization_ports.dart';
import '../../../settings/settings_test_support.dart';
import '../../fake_import_flow.dart';

/// The import of the first launch (UC-01, ADR 0051) in English and Spanish,
/// dark and light, at 100 % and 200 % text: the choice, the preview without a
/// replace, the summary over the tabs and the failure after the commit. Each
/// surface is tall enough for the whole screen.
void main() {
  late AppDatabase db;
  setUpAll(initializeTimeZoneDatabase);
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  const screens = [
    // name, height at 100 %, height at 200 %
    ('onboarding_choice', 400.0, 700.0),
    ('onboarding_import_preview', 760.0, 1500.0),
    ('onboarding_import_summary', 720.0, 1400.0),
    ('onboarding_import_saved', 810.0, 2250.0),
  ];

  for (final (screen, height100, height200) in screens) {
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
            await openOnboardingImport(
              tester,
              db: db,
              flow: flow,
              ports: FakeInitializationPorts(
                FakeDevice(),
                failures: {
                  if (screen == 'onboarding_import_saved')
                    PortOp.clearOnboardingPending: const StorageFailed('x'),
                },
              ),
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            switch (screen) {
              case 'onboarding_choice':
                await tester.binding.handlePopRoute();
              case 'onboarding_import_preview':
                flow.show(ImportFlowPreview(planOf(file: fileWithSettings)));
              default:
                final container = ProviderScope.containerOf(
                  tester.element(find.byType(Navigator).first),
                );
                await launchInRealTime(
                  tester,
                  container,
                  () => commitOnboardingImport(container),
                );
            }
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
