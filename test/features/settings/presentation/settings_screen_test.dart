// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/theme/night_palette.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/settings/presentation/custom_units_screen.dart';
import 'package:zadrya/features/settings/presentation/licenses_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_widgets.dart';

import '../../../goldens.dart';
import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

Future<void> openSettings(
  WidgetTester tester,
  AppDatabase db, {
  Locale locale = const Locale('en', 'US'),
}) async {
  await pumpAppWithDatabase(tester, db: db, locale: locale);
  GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
  await tester.pumpAndSettle();
}

Future<String?> storedSetting(
  WidgetTester tester,
  AppDatabase db,
  String key,
) => tester.runAsync<String?>(
  () async => (await (db.select(
    db.settings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value,
);

Finder tile(String title) => find.widgetWithText(ListTile, title);

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Opens the dialog of [setting] and picks [option].
Future<void> choose(WidgetTester tester, String setting, String option) async {
  await scrollTo(tester, tile(setting));
  await tester.tap(tile(setting));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(option)),
  );
  await tester.pumpAndSettle();
}

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  appTest('lists every section, with the later entry disabled', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSettings(tester, db);

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Appearance')),
      matchesSemantics(label: 'Appearance', isHeader: true),
    );
    semantics.dispose();
    expect(tile('Theme'), findsOneWidget);
    expect(find.text('Same as the device'), findsNWidgets(2));
    expect(tile('Language'), findsOneWidget);
    expect(find.text('12 hours'), findsOneWidget);
    await scrollTo(tester, tile('Export data'));
    expect(tester.widget<ListTile>(tile('Export data')).enabled, isTrue);
    await scrollTo(tester, tile('Import data'));
    expect(tester.widget<ListTile>(tile('Import data')).enabled, isTrue);
    await scrollTo(tester, tile('Wipe everything'));
    expect(tester.widget<ListTile>(tile('Wipe everything')).enabled, isTrue);
    await scrollTo(tester, tile('Licenses'));
    expect(find.text('Not medical advice'), findsOneWidget);
    expect(find.text('Your journal stays on this device'), findsOneWidget);
    expect(find.text('Version $appVersion'), findsOneWidget);
    expect(
      find.textContaining('PsychonautWiki, under CC BY-SA 4.0'),
      findsOneWidget,
    );
    expect(find.textContaining('GPL-3.0-or-later'), findsWidgets);
  });

  appTest('every heading and entry has its own semantics node', (tester) async {
    final semantics = tester.ensureSemantics();
    setGoldenSurface(tester, height: 2780);
    await openSettings(tester, db);

    for (final heading in [
      'Appearance',
      'Journal',
      'Reminders and alerts',
      'Lock Screen visibility',
      'Your data',
      'Substance data',
      'About',
    ]) {
      expect(
        tester.getSemantics(
          find.descendant(
            of: find.widgetWithText(SettingsSectionHeading, heading),
            matching: find.text(heading),
          ),
        ),
        matchesSemantics(label: heading, isHeader: true),
      );
    }
    for (final title in [
      'Theme',
      'Language',
      'Experience grouping window',
      'Custom units',
      'Set reminders and alerts',
      'Hide substance names',
      'Export data',
      'Import data',
      'Wipe everything',
      'Automatic update checks',
      'Check now',
      'Restore bundled dataset',
      'Licenses',
    ]) {
      final node = tester.getSemantics(tile(title));
      expect(node.label, startsWith(title));
      expect(
        node.rect.size,
        tester.getSize(tile(title)),
        reason: '"$title" covers its own entry only',
      );
    }
    semantics.dispose();
  });

  appTest('the wipe offers the export first', (tester) async {
    await openSettings(tester, db);
    await scrollTo(tester, tile('Wipe everything'));
    await tester.tap(tile('Wipe everything'));
    await tester.pumpAndSettle();
    expect(find.byType(WipeScreen), findsOneWidget);

    await tester.ensureVisible(find.text('Export first'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export first'));
    await tester.pumpAndSettle();
    expect(find.byType(WipeScreen), findsNothing);
    expect(find.byType(ExportScreen), findsOneWidget);
  });

  appTest('Export data opens the export', (tester) async {
    await openSettings(tester, db);
    await scrollTo(tester, tile('Export data'));
    await tester.tap(tile('Export data'));
    await tester.pumpAndSettle();
    expect(find.byType(ExportScreen), findsOneWidget);
  });

  appTest('a chosen theme is stored and applied', (tester) async {
    await openSettings(tester, db);
    await choose(tester, 'Theme', 'Light');

    expect(await storedSetting(tester, db, 'appearance.themeMode'), '"light"');
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme.surface,
      NightPalette.dawn,
    );
    expect(find.text('Light'), findsOneWidget);
  });

  appTest('a chosen language is stored and applied', (tester) async {
    await openSettings(tester, db);
    await choose(tester, 'Language', 'Español');

    expect(await storedSetting(tester, db, 'appearance.language'), '"es"');
    expect(find.text('Ajustes'), findsWidgets);
    expect(find.text('Idioma'), findsOneWidget);

    await choose(tester, 'Idioma', 'English');
    expect(find.text('Language'), findsOneWidget);
  });

  appTest('the grouping window says it only affects new ingestions', (
    tester,
  ) async {
    await openSettings(tester, db);
    expect(
      find.textContaining('past experiences are not regrouped'),
      findsOneWidget,
    );

    await choose(tester, 'Experience grouping window', '4 hours');
    expect(
      await storedSetting(tester, db, 'journal.groupingWindowMinutes'),
      '240',
    );
    expect(find.text('4 hours'), findsOneWidget);
  });

  appTest('a stored window that is not a preset is shown as it is', (
    tester,
  ) async {
    await tester.runAsync(
      () => storeSetting(db, 'journal.groupingWindowMinutes', '95'),
    );
    await openSettings(tester, db);
    expect(find.text('1 h 35 min'), findsOneWidget);

    await tester.tap(tile('Experience grouping window'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('1 h 35 min'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('0 hours'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      await storedSetting(tester, db, 'journal.groupingWindowMinutes'),
      '95',
    );
  });

  appTest('a zero window from an import reads as 0 hours', (tester) async {
    await tester.runAsync(
      () => storeSetting(db, 'journal.groupingWindowMinutes', '0'),
    );
    await openSettings(tester, db);
    expect(find.text('0 hours'), findsOneWidget);
  });

  appTest('an invalid stored value shows the default and says so', (
    tester,
  ) async {
    await tester.runAsync(
      () => storeSetting(db, 'appearance.themeMode', '"sepia"'),
    );
    await openSettings(tester, db);

    expect(find.textContaining('could not be understood'), findsOneWidget);
    expect(await storedSetting(tester, db, 'appearance.themeMode'), '"sepia"');

    // Choosing the value already in use still replaces the invalid one.
    await choose(tester, 'Theme', 'Same as the device');
    expect(await storedSetting(tester, db, 'appearance.themeMode'), '"system"');
    expect(find.textContaining('could not be understood'), findsNothing);
  });

  appTest('a read failure shows the default and blocks the change', (
    tester,
  ) async {
    await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
    await openSettings(tester, db);

    expect(find.textContaining('could not be read'), findsNWidgets(3));
    for (final title in ['Theme', 'Language']) {
      expect(tester.widget<ListTile>(tile(title)).enabled, isFalse);
    }
    await tester.tap(tile('Theme'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('12 hours'), findsOneWidget);
  });

  appTest('a failed write is reported and changes nothing', (tester) async {
    await openSettings(tester, db);
    await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
    await choose(tester, 'Theme', 'Light');

    expect(
      find.text('The setting could not be saved. Nothing was changed.'),
      findsOneWidget,
    );
    // The dark system theme is still the one in use.
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme.surface,
      NightPalette.night,
    );
    expect(find.text('Same as the device'), findsNWidgets(2));
  });

  appTest('a read failure while the dialog is open writes nothing', (
    tester,
  ) async {
    await tester.runAsync(
      () => storeSetting(db, 'appearance.themeMode', '"dark"'),
    );
    await openSettings(tester, db);
    await tester.tap(tile('Theme'));
    await tester.pumpAndSettle();
    final create = (await tester.runAsync(
      () async =>
          (await db
                  .customSelect(
                    "SELECT sql FROM sqlite_master WHERE name = 'setting'",
                  )
                  .getSingle())
              .read<String>('sql'),
    ))!;
    await tester.runAsync(() async {
      await db.customStatement('DROP TABLE setting');
      db.notifyUpdates({TableUpdate.onTable(db.settings)});
    });
    // The stream reports the failure...
    await tester.pumpAndSettle();
    // ...then the table is back, without telling the stream: a write would
    // now succeed, so only the re-check before it can stop it.
    // No time may pass from here: Riverpod soon reads a failed setting again.
    await tester.runAsync(() => db.customStatement(create));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Light'),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(
      find.text('The setting could not be saved. Nothing was changed.'),
      findsOneWidget,
    );
    expect(await storedSetting(tester, db, 'appearance.themeMode'), isNull);
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme.surface,
      NightPalette.night,
    );
  });

  appTest('a value chosen during a reload is not compared with the old '
      'one', (tester) async {
    const key = 'appearance.themeMode';
    await tester.runAsync(() => storeSetting(db, key, '"dark"'));
    await openSettings(tester, db);
    await tester.tap(tile('Theme'));
    await tester.pumpAndSettle();
    // Without telling the stream: only the reload can find it.
    await tester.runAsync(
      () => db.customStatement('UPDATE setting SET value = ? WHERE "key" = ?', [
        '"light"',
        key,
      ]),
    );
    ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)))
        .invalidate(themePreferenceSettingProvider);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Dark'),
      ),
    );
    await tester.pumpAndSettle();

    // Compared with the old value, the choice would be dropped in silence.
    expect(
      find.text('The setting could not be saved. Nothing was changed.'),
      findsOneWidget,
    );
    expect(await storedSetting(tester, db, key), '"light"');
  });

  appTest('opens the licenses', (tester) async {
    await openSettings(tester, db);
    await scrollTo(tester, tile('Licenses'));
    await tester.tap(tile('Licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensesScreen), findsOneWidget);
    expect(find.text('Substance data'), findsOneWidget);
  });

  appTest('opens the custom units', (tester) async {
    await openSettings(tester, db);

    await scrollTo(tester, tile('Custom units'));
    await tester.tap(tile('Custom units'));
    await tester.pumpAndSettle();
    expect(find.byType(CustomUnitsScreen), findsOneWidget);
  });

  test('the theme and language keys are the ones the app reads', () {
    expect(SettingKey.themePreference.defaultValue, ThemePreference.system);
    expect(
      SettingKey.languagePreference.defaultValue,
      LanguagePreference.system,
    );
  });
}
