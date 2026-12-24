// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/substances/presentation/duration_section.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Kratom, oral: 40 + 120 + 360 = 520 minutes of known phases, past its
/// total, and no come-up; with [total] as its longest total.
Roa kratom(int total) => Roa(
  route: AdministrationRoute.oral,
  duration: PhaseDurations(
    onset: const DurationRange(min: 20, max: 40),
    peak: const DurationRange(min: 60, max: 120),
    offset: const DurationRange(min: 180, max: 360),
    total: DurationRange(min: 120, max: total),
  ),
);

Future<void> pump(WidgetTester tester, Roa roa, String language) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: Locale(language),
      localizationsDelegates: ZadryaApp.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: DurationSection(substanceName: 'Kratom', roa: roa),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const texts = {
    'en': (
      'Effect curve: effects can last at least 8.7 h. When they end is not '
          'known.',
      'Effects can last at least 8.7 h (arrow); when they end is not known.',
      'Effect curve: effects last up to 8.7 h.',
    ),
    'es': (
      'Curva de efectos: los efectos pueden durar al menos 8,7 h. No se sabe '
          'cuándo terminan.',
      'Los efectos pueden durar al menos 8,7 h (flecha); no se sabe cuándo '
          'terminan.',
      'Curva de efectos: los efectos duran hasta 8,7 h.',
    ),
  };
  for (final MapEntry(key: language, value: (label, note, known))
      in texts.entries) {
    testWidgets('$language: a total its phases disprove is no end, at 200 %', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, kratom(240), language);
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expect(find.textContaining(note), findsOneWidget);
      expect(find.bySemanticsLabel(known), findsNothing);
      semantics.dispose();
    });

    testWidgets('$language: a total as long as the phases is the end', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, kratom(520), language);
      expect(find.bySemanticsLabel(known), findsOneWidget);
      expect(find.textContaining(note), findsNothing);
      semantics.dispose();
    });
  }
}
