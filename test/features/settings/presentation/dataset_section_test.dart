// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/dataset_section.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';

import '../../dataset/application/fake_dataset_settings.dart';
import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

const autoTitle = 'Automatic update checks';
const restoreTitle = 'Restore bundled dataset';

Future<void> openSection(
  WidgetTester tester,
  AppDatabase db,
  FakeDatasetState dataset, {
  Locale locale = const Locale('en', 'US'),
  double textScale = 1,
}) async {
  await pumpAppWithDatabase(
    tester,
    db: db,
    locale: locale,
    textScale: textScale,
    datasetSettings: dataset,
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

      await tester.tap(switchTile());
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

      await tester.tap(switchTile());
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'false');
      expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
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
      await tester.tap(switchTile());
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
      await tester.tap(switchTile());
      await tester.pumpAndSettle();
      expect(await stored(tester, db), 'true');
    });

    appTest('a failed write is reported', (tester) async {
      await openSection(tester, db, FakeDatasetState());
      await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
      await tester.tap(switchTile());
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
