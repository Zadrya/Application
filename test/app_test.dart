// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/theme/night_palette.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';

import 'features/journal/data/journal_test_support.dart';
import 'features/settings/settings_test_support.dart';
import 'pump_app.dart';

Locale localeOfJournal(WidgetTester tester) =>
    Localizations.localeOf(tester.element(find.byType(JournalScreen)));

void main() {
  testWidgets('starts on the Journal tab, in English by default', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byType(JournalScreen), findsOneWidget);
    expect(localeOfJournal(tester), const Locale('en'));
  });

  testWidgets('follows the system language when it is Spanish', (tester) async {
    await pumpApp(tester, locale: const Locale('es', 'ES'));

    expect(localeOfJournal(tester), const Locale('es'));
    expect(find.widgetWithText(AppBar, 'Diario'), findsOneWidget);
  });

  testWidgets('falls back to English for an unsupported language', (
    tester,
  ) async {
    await pumpApp(tester, locale: const Locale('fr', 'FR'));

    expect(localeOfJournal(tester), const Locale('en'));
  });

  for (final (brightness, background) in [
    (Brightness.dark, NightPalette.night),
    (Brightness.light, NightPalette.dawn),
  ]) {
    testWidgets('uses the ${brightness.name} Night theme with the system', (
      tester,
    ) async {
      await pumpApp(tester, brightness: brightness);

      final theme = Theme.of(tester.element(find.byType(JournalScreen)));
      expect(theme.colorScheme.surface, background);
    });
  }

  testWidgets('follows a brightness change while the app runs', (tester) async {
    await pumpApp(tester);
    final journal = find.byType(JournalScreen);
    expect(
      Theme.of(tester.element(journal)).colorScheme.surface,
      NightPalette.night,
    );

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(journal)).colorScheme.surface,
      NightPalette.dawn,
    );
  });

  group('the theme and language chosen in Settings (ADR 0029)', () {
    late AppDatabase db;

    setUp(() => db = openTestDatabase());
    tearDown(() => db.close());

    Color surface(WidgetTester tester) =>
        Theme.of(tester.element(find.byType(JournalScreen)))
            .colorScheme
            .surface;

    testWidgets('a stored theme wins over the system brightness', (
      tester,
    ) async {
      await tester.runAsync(
        () => storeSetting(db, 'appearance.themeMode', '"light"'),
      );
      await pumpAppWithDatabase(tester, db: db);
      expect(surface(tester), NightPalette.dawn);
      await unmountApp(tester);
    });

    testWidgets('a stored language wins over the system language', (
      tester,
    ) async {
      await tester.runAsync(
        () => storeSetting(db, 'appearance.language', '"es"'),
      );
      await pumpAppWithDatabase(tester, db: db);
      expect(localeOfJournal(tester), const Locale('es'));
      await unmountApp(tester);
    });

    testWidgets('an invalid stored value follows the system', (tester) async {
      await tester.runAsync(() async {
        await storeSetting(db, 'appearance.themeMode', '"sepia"');
        await storeSetting(db, 'appearance.language', '"fr"');
      });
      await pumpAppWithDatabase(
        tester,
        db: db,
        brightness: Brightness.light,
        locale: const Locale('es', 'ES'),
      );
      expect(surface(tester), NightPalette.dawn);
      expect(localeOfJournal(tester), const Locale('es'));
      await unmountApp(tester);
    });

    testWidgets('a read failure follows the system', (tester) async {
      await tester.runAsync(() => db.customStatement('DROP TABLE setting'));
      // A dark, Spanish system: neither is a default the app could fall
      // back to by itself.
      await pumpAppWithDatabase(
        tester,
        db: db,
        locale: const Locale('es', 'ES'),
      );
      expect(surface(tester), NightPalette.night);
      expect(localeOfJournal(tester), const Locale('es'));
      await unmountApp(tester);
    });
  });
}
