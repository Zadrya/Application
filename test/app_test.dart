// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';

void main() {
  testWidgets('shows the app name in English by default', (tester) async {
    await tester.pumpWidget(const ZadryaApp());

    expect(find.text('Zadrya'), findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(find.text('Zadrya'))),
      const Locale('en'),
    );
  });

  testWidgets('follows the system language when it is Spanish', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('es', 'ES')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const ZadryaApp());

    expect(
      Localizations.localeOf(tester.element(find.text('Zadrya'))),
      const Locale('es'),
    );
  });

  testWidgets('falls back to English for an unsupported language', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const ZadryaApp());

    expect(
      Localizations.localeOf(tester.element(find.text('Zadrya'))),
      const Locale('en'),
    );
  });
}
