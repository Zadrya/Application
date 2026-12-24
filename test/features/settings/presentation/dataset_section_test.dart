// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/presentation/dataset_update_prompt.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/dataset_section.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../dataset/application/fake_dataset_settings.dart';
import '../../dataset/application/fake_dataset_update.dart';
import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

const autoTitle = 'Automatic update checks';
const restoreTitle = 'Restore bundled dataset';

Future<void> openSection(
  WidgetTester tester,
  AppDatabase db,
  FakeDatasetState dataset, {
  FakeUpdateState? update,
  Locale locale = const Locale('en', 'US'),
  double textScale = 1,
}) async {
  await pumpAppWithDatabase(
    tester,
    db: db,
    locale: locale,
    textScale: textScale,
    datasetSettings: dataset,
    overrides: [if (update != null) update.override],
  );
  GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byIcon(Icons.restore),
    200,
    scrollable: find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Finder switchTile() => find.widgetWithText(SwitchListTile, autoTitle);

/// The section is taller than the surface: scroll to the switch first.
Future<void> tapSwitch(WidgetTester tester) async {
  await tester.ensureVisible(switchTile());
  await tester.pumpAndSettle();
  await tester.tap(switchTile());
}

Future<String?> stored(WidgetTester tester, AppDatabase db) =>
    tester.runAsync<String?>(
      () async =>
          (await (db.select(db.settings)
                    ..where((s) => s.key.equals('dataset.updates.enabled')))
                  .getSingleOrNull())
              ?.value,
    );

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  group('details', () {
    appTest('a fresh install: bundled, never checked', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSection(tester, db, FakeDatasetState());
      await tester.ensureVisible(find.text('Substance data').first);
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.text('Substance data').first),
        matchesSemantics(label: 'Substance data', isHeader: true),
      );
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('Bundled with the app'), findsOneWidget);
      expect(
        find.text(
          DateFormat.yMMMd('en-US')
              .format(DateTime.utc(2026, 11, 2, 8).toLocal()),
        ),
        findsOneWidget,
      );
      expect(find.text('Never'), findsOneWidget);
      // A label and its value are read together.
      expect(
        tester.getSemantics(find.text('Never')),
        matchesSemantics(label: 'Last update check\nNever'),
      );
      expect(find.byType(DatasetSettingsSection), findsOneWidget);
      semantics.dispose();
    });

    appTest('a download, checked before, in Spanish', (tester) async {
      final checked = DateTime.utc(2026, 11, 30, 21, 5);
      await openSection(
        tester,
        db,
        FakeDatasetState(
          DatasetDetails(
            version: '1.1.0',
            origin: DatasetOrigin.downloaded,
            installedAt: DateTime.utc(2026, 11, 20),
            lastCheckAt: checked,
            recorded: true,
          ),
        ),
        locale: const Locale('es', 'ES'),
      );

      expect(find.text('Datos de sustancias'), findsWidgets);
      expect(find.text('Descargados'), findsOneWidget);
      expect(
        find.text(DateFormat.yMMMd('es-ES').add_jm().format(checked.toLocal())),
        findsOneWidget,
      );
    });

    appTest('without a record, every detail is unknown, not "never"', (
      tester,
    ) async {
      await openSection(
        tester,
        db,
        FakeDatasetState(
          const DatasetDetails(
            version: null,
            origin: DatasetOrigin.unknown,
            installedAt: null,
            lastCheckAt: null,
            recorded: false,
          ),
        ),
      );
      expect(find.text('Unknown'), findsNWidgets(4));
      expect(find.text('Never'), findsNothing);
    });

    appTest('a read failure says so and keeps the restore', (tester) async {
      final dataset = FakeDatasetState()..failRead = true;
      await openSection(tester, db, dataset);

      expect(
        find.textContaining('details of the substance data could not be read'),
        findsOneWidget,
      );
      expect(find.text('Bundled with the app'), findsNothing);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, restoreTitle))
            .enabled,
        isNot(isFalse),
      );
    });

    appTest('a failure after a good read hides the old details', (
      tester,
    ) async {
      final dataset = FakeDatasetState();
      await openSection(tester, db, dataset);
      expect(find.text('1.0.0'), findsOneWidget);
      // The error is shorter than the details: keep its place on screen.
      await tester.ensureVisible(find.text('1.0.0'));
      await tester.pumpAndSettle();

      dataset.failRead = true;
      ProviderScope.containerOf(
        tester.element(find.byType(DatasetSettingsSection)),
      ).invalidate(datasetSettingsProvider);
      await tester.pumpAndSettle();

      // Riverpod 3 keeps the old value in the error: hasError comes first.
      expect(find.text('1.0.0'), findsNothing);
      expect(
        find.textContaining('details of the substance data could not be read'),
        findsOneWidget,
      );
    });
  });

  group('fallback notice', () {
    appTest('a newer bundled dataset after an app update is calm', (
      tester,
    ) async {
      await openSection(
        tester,
        db,
        FakeDatasetState(
          DatasetDetails(
            version: '1.2.0',
            origin: DatasetOrigin.bundled,
            installedAt: DateTime.utc(2026, 12),
            lastCheckAt: null,
            recorded: true,
            fallback: FallbackNotice.newerBundled,
          ),
        ),
      );
      expect(
        find.textContaining('This app update came with newer substance data'),
        findsOneWidget,
      );
      final section = find.byType(DatasetSettingsSection);
      expect(
        find.descendant(of: section, matching: find.byIcon(Icons.info_outline)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.byIcon(Icons.warning_amber_outlined),
        ),
        findsNothing,
      );
    });

    for (final (notice, words) in [
      (FallbackNotice.missing, 'is missing'),
      (FallbackNotice.notVerified, 'could not be verified'),
      (FallbackNotice.incompatible, 'cannot read the downloaded'),
      (FallbackNotice.unreadable, 'could not be read, so'),
    ]) {
      appTest('${notice.name} is a warning with its reason', (tester) async {
        await openSection(
          tester,
          db,
          FakeDatasetState(
            DatasetDetails(
              version: '1.0.0',
              origin: DatasetOrigin.bundled,
              installedAt: DateTime.utc(2026, 12),
              lastCheckAt: null,
              recorded: true,
              fallback: notice,
            ),
          ),
        );
        expect(find.textContaining(words), findsOneWidget);
        expect(
          find.textContaining('the data that came with the app is in use'),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(DatasetSettingsSection),
            matching: find.byIcon(Icons.warning_amber_outlined),
          ),
          findsOneWidget,
        );
      });
    }
  });

  group('automatic update checks', () {
    appTest('are off by default, and a tap stores the choice', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSection(tester, db, FakeDatasetState());

      // Its semantics are hidden while it is off the surface.
      await tester.ensureVisible(switchTile());
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
      expect(
        find.textContaining('Only while this is on, the app looks for'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.byType(Switch)),
        matchesSemantics(
          hasToggledState: true,
          hasSelectedState: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(await stored(tester, db), isNull);

      await tapSwitch(tester);
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'true');
      expect(tester.widget<SwitchListTile>(switchTile()).value, isTrue);
      expect(
        tester.getSemantics(find.byType(Switch)),
        matchesSemantics(
          hasToggledState: true,
          isToggled: true,
          hasSelectedState: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantics.dispose();

      await tapSwitch(tester);
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'false');
      expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
    });

    appTest('turning them off ends a start-up check before the choice is '
        'stored', (tester) async {
      final update = FakeUpdateState();
      await openSection(tester, db, FakeDatasetState(), update: update);
      await tapSwitch(tester);
      await tester.pumpAndSettle();
      expect(update.automaticOffs, 0, reason: 'turned on');

      await tapSwitch(tester);
      // At the tap itself: nothing has been written yet.
      expect(update.automaticOffs, 1);
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'false');
    });

    appTest('an invalid stored value reads as off, with a note', (
      tester,
    ) async {
      await tester.runAsync(
        () => storeSetting(db, 'dataset.updates.enabled', '"yes"'),
      );
      await openSection(tester, db, FakeDatasetState());

      expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
      expect(
        find.descendant(
          of: switchTile(),
          matching: find.textContaining('could not be understood'),
        ),
        findsOneWidget,
      );
      await tapSwitch(tester);
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'true');
    });

    appTest('a read failure shows off and blocks the change', (tester) async {
      await tester.runAsync(
        () => storeSetting(db, 'dataset.updates.enabled', 'true'),
      );
      await pumpAppWithDatabase(
        tester,
        db: db,
        datasetSettings: FakeDatasetState(),
        overrides: [
          datasetUpdatesEnabledSettingProvider.overrideWith(
            (ref) => Stream.error(const SettingsStorageException('X')),
          ),
        ],
      );
      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        switchTile(),
        200,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();

      final tile = tester.widget<SwitchListTile>(switchTile());
      expect(tile.value, isFalse);
      expect(tile.onChanged, isNull);
      expect(
        find.descendant(
          of: switchTile(),
          matching: find.textContaining('could not be read'),
        ),
        findsOneWidget,
      );
      await tapSwitch(tester);
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'true');
    });

    appTest('a failed write is reported', (tester) async {
      await openSection(tester, db, FakeDatasetState());
      await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
      await tapSwitch(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('The setting could not be saved. Nothing was changed.'),
        findsOneWidget,
      );
    });
  });

  group('restore', () {
    Future<void> tapRestore(WidgetTester tester) async {
      await tester.tap(find.text(restoreTitle));
      await tester.pumpAndSettle();
    }

    Finder dialogButton(String text) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(text),
    );

    appTest('asks first, and cancel changes nothing', (tester) async {
      final dataset = FakeDatasetState();
      await openSection(tester, db, dataset);
      await tapRestore(tester);

      expect(find.text('Restore the bundled dataset?'), findsOneWidget);
      expect(
        find.textContaining('Your journal does not change'),
        findsOneWidget,
      );
      await tester.tap(dialogButton('Cancel'));
      await tester.pumpAndSettle();
      expect(dataset.restores, 0);
      expect(find.byType(SnackBar), findsNothing);
    });

    appTest('restores after the confirmation and clears the notice', (
      tester,
    ) async {
      final dataset = FakeDatasetState(
        DatasetDetails(
          version: '1.1.0',
          origin: DatasetOrigin.bundled,
          installedAt: DateTime.utc(2026, 12),
          lastCheckAt: null,
          recorded: true,
          fallback: FallbackNotice.notVerified,
        ),
      );
      await openSection(tester, db, dataset);
      await tapRestore(tester);
      await tester.tap(dialogButton('Restore'));
      await tester.pumpAndSettle();

      expect(dataset.restores, 1);
      expect(find.text('The bundled dataset is in use.'), findsOneWidget);
      expect(find.textContaining('could not be verified'), findsNothing);
      expect(find.text('1.0.0'), findsOneWidget);
    });

    appTest('a failure is reported', (tester) async {
      final dataset = FakeDatasetState()..failRestore = true;
      await openSection(tester, db, dataset);
      await tapRestore(tester);
      await tester.tap(dialogButton('Restore'));
      await tester.pumpAndSettle();

      expect(dataset.restores, 1);
      expect(
        find.text('The bundled dataset could not be restored. Try again.'),
        findsOneWidget,
      );
    });
  });

  group('check now', () {
    const newer = UpdateCheckResult(
      UpdateCheckOutcome.installed,
      version: SemanticVersion(1, 1, 0),
    );

    Finder inSection(Finder finder) => find.descendant(
      of: find.byType(DatasetSettingsSection),
      matching: finder,
    );

    Future<void> start(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Check now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check now'));
      await tester.pump();
    }

    FakeDatasetUpdate controller(WidgetTester tester) =>
        ProviderScope.containerOf(
          tester.element(find.byType(DatasetSettingsSection)),
        ).read(datasetUpdateProvider.notifier) as FakeDatasetUpdate;

    appTest('says what GitHub sees, also under the automatic checks', (
      tester,
    ) async {
      await openSection(tester, db, FakeDatasetState());
      expect(
        inSection(find.textContaining("GitHub sees your device's IP address")),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: switchTile(),
          matching: find.textContaining(
            "GitHub then sees your device's IP address",
          ),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('sends nothing'), findsNothing);
    });

    appTest('shows each phase, one check at a time', (tester) async {
      final semantics = tester.ensureSemantics();
      final update = FakeUpdateState();
      await openSection(tester, db, FakeDatasetState(), update: update);
      await start(tester);

      expect(update.checks, 1);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Looking for new substance data')),
        isSemantics(
          label: 'Looking for new substance data',
          isLiveRegion: true,
        ),
      );
      // The row is disabled while a check runs.
      await tester.tap(find.text('Check now'));
      await tester.pump();
      expect(update.checks, 1);

      controller(tester).enter(UpdatePhase.downloading);
      await tester.pump();
      expect(find.text('Downloading new substance data'), findsOneWidget);
      expect(inSection(find.text('Cancel')), findsOneWidget);

      // The verification and the atomic write cannot be cancelled.
      controller(tester).enter(UpdatePhase.verifying);
      await tester.pump();
      expect(find.textContaining('Checking the signature'), findsOneWidget);
      expect(inSection(find.text('Cancel')), findsNothing);

      update.running!.complete(
        const UpdateCheckResult(UpdateCheckOutcome.upToDate),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      semantics.dispose();
    });

    appTest('cancel stops it and says so', (tester) async {
      final update = FakeUpdateState();
      await openSection(tester, db, FakeDatasetState(), update: update);
      await start(tester);
      await tester.ensureVisible(inSection(find.text('Cancel')));
      await tester.pump();
      await tester.tap(inSection(find.text('Cancel')));
      await tester.pumpAndSettle();

      expect(update.cancels, 1);
      expect(find.text('Check cancelled. Nothing changed.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final (outcome, words, icon) in [
      (
        UpdateCheckOutcome.upToDate,
        'No newer substance data was found.',
        Icons.check_circle_outline,
      ),
      (
        UpdateCheckOutcome.offline,
        'GitHub could not be reached',
        Icons.info_outline,
      ),
      (
        UpdateCheckOutcome.notVerified,
        'it could not be verified, so it was not used',
        Icons.warning_amber_outlined,
      ),
      (
        UpdateCheckOutcome.incompatible,
        'needs a newer version of the app',
        Icons.info_outline,
      ),
      (UpdateCheckOutcome.tooLarge, 'larger than expected', Icons.info_outline),
      (
        UpdateCheckOutcome.unexpectedResponse,
        'answered in an unexpected way',
        Icons.info_outline,
      ),
      (
        UpdateCheckOutcome.storageFailed,
        'could not be completed on this device',
        Icons.info_outline,
      ),
    ]) {
      appTest('${outcome.name} is said in words', (tester) async {
        final update = FakeUpdateState();
        await openSection(tester, db, FakeDatasetState(), update: update);
        await start(tester);
        update.running!.complete(UpdateCheckResult(outcome));
        await tester.pumpAndSettle();

        expect(find.textContaining(words), findsOneWidget);
        expect(inSection(find.byIcon(icon)), findsOneWidget);
        if (outcome != UpdateCheckOutcome.upToDate) {
          expect(inSection(find.textContaining('Nothing changed')), findsOne);
        }
        expect(find.byType(AlertDialog), findsNothing);
      });
    }

    test('no outcome says that nothing was downloaded: part of it may have '
        'been', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        for (final outcome in UpdateCheckOutcome.values) {
          if (outcome.isNewDataset) continue;
          expect(
            updateOutcomeText(l10n, UpdateCheckResult(outcome)),
            isNot(matches(RegExp('download|descarg', caseSensitive: false))),
            reason: '$outcome in $locale',
          );
        }
      }
    });

    appTest('"Later" keeps the new dataset for the next start', (tester) async {
      final update = FakeUpdateState();
      final dataset = FakeDatasetState();
      await openSection(tester, db, dataset, update: update);
      await start(tester);
      update.running!.complete(newer);
      await tester.pumpAndSettle();

      expect(find.text('Use the new substance data now?'), findsOneWidget);
      expect(find.textContaining('1.1.0 was downloaded'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();

      expect(dataset.uses, 0);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('1.1.0 is ready'), findsOneWidget);

      // It can still be used now, from the section.
      await tester.ensureVisible(find.text('Use now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use now'));
      await tester.pumpAndSettle();
      expect(dataset.uses, 1);
      expect(find.text('The new substance data is in use.'), findsOneWidget);
      expect(find.textContaining('1.1.0 is ready'), findsNothing);
    });

    for (final (result, words) in [
      (true, 'The new substance data is in use.'),
      (
        false,
        'could not be used, so the data that came with the app is in use',
      ),
      (null, 'could not be loaded now'),
    ]) {
      appTest('"Use now" that ends with $result says so', (tester) async {
        final update = FakeUpdateState();
        final dataset = FakeDatasetState()..useResult = result;
        await openSection(tester, db, dataset, update: update);
        await start(tester);
        update.running!.complete(newer);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Use now'),
          ),
        );
        await tester.pumpAndSettle();

        expect(dataset.uses, 1);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining(words),
          ),
          findsOneWidget,
        );
      });
    }

    appTest('a check that ends on another tab never opens a dialog', (
      tester,
    ) async {
      final update = FakeUpdateState();
      final dataset = FakeDatasetState();
      await openSection(tester, db, dataset, update: update);
      await start(tester);
      GoRouter.of(tester.element(find.byType(NavigationBar))).go('/journal');
      await tester.pumpAndSettle();
      update.running!.complete(newer);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('New substance data is ready.'), findsOneWidget);
      await tester.tap(find.text('Use now'));
      await tester.pumpAndSettle();
      expect(dataset.uses, 1);
      expect(find.text('The new substance data is in use.'), findsOneWidget);
    });

    appTest('"Use now" is off while a check runs', (tester) async {
      final update = FakeUpdateState(
        const DatasetUpdateState(ready: SemanticVersion(1, 1, 0)),
      );
      final dataset = FakeDatasetState(waitingDetails);
      await openSection(tester, db, dataset, update: update);
      TextButton useNow() =>
          tester.widget<TextButton>(find.widgetWithText(TextButton, 'Use now'));
      expect(useNow().onPressed, isNotNull);

      await start(tester);
      expect(useNow().onPressed, isNull);

      update.running!.complete(
        const UpdateCheckResult(UpdateCheckOutcome.upToDate),
      );
      await tester.pumpAndSettle();
      expect(useNow().onPressed, isNotNull);
    });

    appTest('"Use now" in a snack bar waits for a running check', (
      tester,
    ) async {
      final update = FakeUpdateState();
      final dataset = FakeDatasetState();
      await openSection(tester, db, dataset, update: update);
      final context = tester.element(find.byType(DatasetSettingsSection));
      showNewDatasetReady(
        ProviderScope.containerOf(context),
        AppLocalizations.of(context),
        ScaffoldMessenger.of(context),
      );
      await tester.pumpAndSettle();
      unawaited(controller(tester).checkNow());
      await tester.pump();
      await tester.tap(find.widgetWithText(SnackBarAction, 'Use now'));
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(dataset.uses, 0);
      expect(find.textContaining('A check is running.'), findsOneWidget);
      update.running!.complete(
        const UpdateCheckResult(UpdateCheckOutcome.upToDate),
      );
      await tester.pumpAndSettle();
    });

    appTest('the outcome of the start-up check stays quiet', (tester) async {
      await openSection(
        tester,
        db,
        FakeDatasetState(),
        update: FakeUpdateState(
          const DatasetUpdateState(
            quiet: true,
            result: UpdateCheckResult(UpdateCheckOutcome.offline),
          ),
        ),
      );
      expect(find.textContaining('GitHub could not'), findsNothing);
    });

    appTest('while a dataset waits, the date in use is left out', (
      tester,
    ) async {
      await openSection(
        tester,
        db,
        FakeDatasetState(waitingDetails),
        update: FakeUpdateState(
          const DatasetUpdateState(ready: SemanticVersion(1, 1, 0)),
        ),
      );
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('In use since'), findsNothing);
      expect(find.text('Unknown'), findsNothing);
    });
  });

  appTest('nothing overflows at 200 % text', (tester) async {
    await openSection(
      tester,
      db,
      FakeDatasetState(
        DatasetDetails(
          version: '1.0.0',
          origin: DatasetOrigin.bundled,
          installedAt: DateTime.utc(2026, 12),
          lastCheckAt: DateTime.utc(2026, 12, 5, 23, 59),
          recorded: true,
          fallback: FallbackNotice.incompatible,
        ),
      ),
      locale: const Locale('es', 'ES'),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
