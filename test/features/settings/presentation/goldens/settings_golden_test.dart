// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../journal/data/journal_test_support.dart';
import '../../settings_test_support.dart';

/// Some custom units: an estimated dose in a dataset substance's units, an
/// unknown dose, a custom substance's unit and an archived unit.
Future<void> seedUnits(AppDatabase db) async {
  final units = CustomSubstanceRepository(
    db,
    clock: FixedClock(DateTime.utc(2026, 12)),
  );
  final mystery = await units.createSubstance(name: 'Mystery', units: 'drops');
  await units.createUnit(
    substanceRef: 'MDMA',
    name: 'Blue pill',
    unit: 'pill',
    dosePerUnit: 80.5,
    isEstimate: true,
  );
  await units.createUnit(substanceRef: 'MDMA', name: 'Capsule', unit: 'cap');
  await units.createUnit(
    substanceRef: mystery.id,
    name: 'Dropper',
    unit: 'dropper',
    dosePerUnit: 20,
  );
  final old = await units.createUnit(
    substanceRef: 'Caffeine',
    name: 'Old tablet',
    unit: 'tablet',
    dosePerUnit: 100,
  );
  await units.updateUnit(
    CustomUnit(
      id: old.id,
      substanceRef: old.substanceRef,
      name: old.name,
      unit: old.unit,
      createdAt: old.createdAt,
      dosePerUnit: old.dosePerUnit,
      archived: true,
    ),
  );
}

/// The settings screen and the custom units screen, in English and Spanish,
/// dark and light, at 100 % and 200 % text. Each surface is tall enough for
/// the whole screen: the test checks that nothing is left to scroll.
void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  const screens = [
    // name, location, height at 100 %, height at 200 %
    ('settings', '/settings', 1800.0, 3900.0),
    ('custom_units', '/settings/custom-units', 1000.0, 1900.0),
  ];

  for (final (screen, location, height100, height200) in screens) {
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
            if (screen == 'custom_units') {
              await tester.runAsync(() => seedUnits(db));
            }
            await pumpAppWithDatabase(
              tester,
              db: db,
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
