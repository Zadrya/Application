// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/presentation/interaction_warning_screen.dart';
import 'package:zadrya/features/substances/domain/interactions/interaction_index.dart';
import 'package:zadrya/features/substances/domain/interactions/logging_check.dart';

final DateTime loggedAt = DateTime.utc(2026, 12, 2, 12);

/// Pethidine logged at [loggedAt], checked against Alcohol taken [later].
LoggingCheck check(Duration later) => LoggingCheck.run(
  index: InteractionIndex(
    SubstanceDataset.fromJson(
      jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
          as Map<String, Object?>,
    ),
  ),
  substanceRef: 'Pethidine',
  at: loggedAt,
  ingestions: [
    Ingestion(
      id: '019ad2a0-0000-7000-8000-000000000001',
      experienceId: '019ad2a0-0000-7000-8000-0000000000e1',
      substanceRef: 'Alcohol',
      route: IngestionRoute.parse('oral'),
      units: 'g',
      startAt: loggedAt.add(later),
      zoneId: 'Europe/Madrid',
    ),
  ],
);

void main() {
  const within = {
    'en': 'Taken within 24 hours.',
    'es': 'Tomada en un margen de 24 horas.',
  };
  const later = {
    'en':
        'Taken more than 24 hours later, when the effects of the dose being '
        'logged may still be active.',
    'es':
        'Tomada más de 24 horas después, cuando los efectos de la toma que se '
        'registra pueden seguir activos.',
  };

  for (final language in ['en', 'es']) {
    for (final (after, shown, hidden) in [
      (const Duration(hours: 33, minutes: 50), later, within),
      (const Duration(hours: 24), within, later),
    ]) {
      testWidgets('$language: ${after.inMinutes} minutes after a backdated '
          'dose, read out and at 200 %', (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: ZadryaApp.localizationsDelegates,
            supportedLocales: const [Locale('en'), Locale('es')],
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: InteractionWarningScreen(
                check: check(after),
                nameOf: (ref) => ref,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(shown[language]!), 100);
        // The card is read out as a whole, so its label contains the text.
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(shown[language]!))),
          findsOneWidget,
        );
        expect(find.text(hidden[language]!), findsNothing);
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }
}
