// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/night_palette.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';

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
}
