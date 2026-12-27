// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/notification_history.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/presentation/dataset_update_prompt.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/surfaces/application/live_display_question.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_shell.dart';

import '../../../../goldens.dart';
import '../../../dataset/application/fake_dataset_settings.dart';
import '../../../dataset/application/fake_dataset_update.dart';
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
    baseUnit: 'drops',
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

/// The substance data section after a start that set a download aside:
/// the bundled dataset, checked before, with the reason.
final fallbackDetails = DatasetDetails(
  version: '1.0.0',
  origin: DatasetOrigin.bundled,
  installedAt: DateTime.utc(2026, 12, 3, 9),
  lastCheckAt: DateTime.utc(2026, 12, 3, 9, 30),
  recorded: true,
  fallback: FallbackNotice.notVerified,
);

/// What the update checks show on each screen: a check that failed under the
/// fallback notice, and a running check while a download waits.
DatasetUpdateState updateStateOf(String screen) => switch (screen) {
  'settings_dataset' => const DatasetUpdateState(
    result: UpdateCheckResult(UpdateCheckOutcome.notVerified),
  ),
  'settings_update' => const DatasetUpdateState(
    phase: UpdatePhase.downloading,
    ready: SemanticVersion(1, 1, 0),
  ),
  _ => const DatasetUpdateState(),
};

/// Decodes the pictures of the icons, which a fake clock never does.
Future<void> showPictures(WidgetTester tester) async {
  final context = tester.element(find.byType(AppShell));
  await tester.runAsync(() async {
    for (final icon in AppIcon.values) {
      await precacheImage(AssetImage(icon.picture), context);
    }
  });
  await tester.pump();
}

/// The settings screen (also with a hidden names setting that cannot be
/// understood, the substance data section's fallback notice and a failed
/// check, with a running check while a download waits, and with the note about
/// the notification history of Android 11 and the switch of the live
/// display), the "Use now" dialog, the custom units screen and the licenses,
/// in English and Spanish, dark and light, at 100 % and 200 % text. Each
/// surface is tall enough for the whole screen: the test
/// checks that nothing is left to scroll.
void main() {
  final bundled = SubstanceDataset.fromJson(
    jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
        as Map<String, Object?>,
  );
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  const screens = [
    // name, location, height at 100 %, height at 200 %
    ('settings', '/settings', 2760.0, 7580.0),
    ('settings_dataset', '/settings', 2980.0, 8450.0),
    ('settings_update', '/settings', 2880.0, 7840.0),
    ('settings_android11', '/settings', 3060.0, 8700.0),
    ('custom_units', '/settings/custom-units', 1000.0, 1900.0),
    ('licenses', '/settings/licenses', 1950.0, 5100.0),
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
            if (screen == 'settings_dataset') {
              await tester.runAsync(
                () => storeSetting(db, 'privacy.hideSubstanceNames', '"yes"'),
              );
            }
            await pumpAppWithDatabase(
              tester,
              db: db,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              dataset: screen == 'licenses' ? bundled : null,
              datasetSettings: FakeDatasetState(switch (screen) {
                'settings_dataset' => fallbackDetails,
                'settings_update' => waitingDetails,
                _ => null,
              }),
              overrides: [
                FakeUpdateState(updateStateOf(screen)).override,
                notificationHistoryStaysProvider.overrideWith(
                  (ref) async => screen == 'settings_android11',
                ),
                // The live display too, so that both show together.
                liveDisplayOfferedProvider.overrideWithValue(
                  screen == 'settings_android11',
                ),
              ],
            );
            GoRouter.of(tester.element(find.byType(NavigationBar)))
                .go(location);
            // A progress bar never settles: pump a fixed time.
            for (var frame = 0; frame < 20; frame++) {
              await tester.pump(const Duration(milliseconds: 50));
            }

            await showPictures(tester);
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

  for (final brightness in Brightness.values) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final scale in [1.0, 2.0]) {
        final name =
            'app_icon_dialog_${brightness.name}_${locale.languageCode}_'
            '${scale == 1 ? '100' : '200'}';
        appTest(name, (tester) async {
          setGoldenSurface(tester, height: scale == 1 ? 800 : 1400);
          await pumpAppWithDatabase(
            tester,
            db: db,
            locale: locale,
            brightness: brightness,
            textScale: scale,
          );
          GoRouter.of(tester.element(find.byType(NavigationBar)))
              .go('/settings');
          await tester.pumpAndSettle();
          final entry = find.text(
            lookupAppLocalizations(locale).settingsAppIconTitle,
          );
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pumpAndSettle();
          await showPictures(tester);

          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(AlertDialog),
            matchesGoldenFile('$name.png'),
          );
        });
      }
    }
  }

  for (final brightness in Brightness.values) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final scale in [1.0, 2.0]) {
        final name =
            'dataset_update_dialog_${brightness.name}_${locale.languageCode}_'
            '${scale == 1 ? '100' : '200'}';
        appTest(name, (tester) async {
          setGoldenSurface(tester, height: 800);
          await pumpAppWithDatabase(
            tester,
            db: db,
            locale: locale,
            brightness: brightness,
            textScale: scale,
          );
          unawaited(
            showUseNewDatasetDialog(
              tester.element(find.byType(AppShell)),
              const SemanticVersion(1, 1, 0),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(AlertDialog),
            matchesGoldenFile('$name.png'),
          );
        });
      }
    }
  }
}
