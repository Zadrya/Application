// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/core/theme/figure_styles.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../goldens.dart';

/// A sample of the design tokens: every surface with its text colors, the
/// accents, the type scale, the tabular figures and the buttons.
///
/// The role names are developer labels, kept in English in every locale; the
/// localized parts (plural, number and time formats) come from the app.
class TokenSample extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final figures = FigureStyles.of(context);
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final dose = NumberFormat.decimalPattern(locale).format(12.5);
    final time = DateFormat.Hm(locale)
        .format(DateTime.utc(2026, 11, 28, 21, 7));

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.appTitle, style: text.headlineMedium),
              Text(l10n.ingestionCount(3), style: text.titleMedium),
              const SizedBox(height: 8),
              for (final (name, background) in [
                ('surface', scheme.surface),
                ('surfaceContainer', scheme.surfaceContainer),
                ('surfaceContainerHigh', scheme.surfaceContainerHigh),
              ])
                _Swatch(name: name, background: background),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (name, color, onColor) in [
                    ('primary', scheme.primary, scheme.onPrimary),
                    ('secondary', scheme.secondary, scheme.onSecondary),
                    ('error', scheme.error, scheme.onError),
                    (
                      'container',
                      scheme.primaryContainer,
                      scheme.onPrimaryContainer,
                    ),
                  ])
                    Container(
                      padding: const EdgeInsets.all(8),
                      color: color,
                      child: Text(
                        name,
                        style: text.labelLarge!.copyWith(color: onColor),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text('$dose mg', style: figures.doseLarge),
              Text('$dose mg  ·  1 111 mg', style: figures.dose),
              Text('$time  ·  10:01', style: figures.time),
              Text('Body 1 111 mg (proportional)', style: text.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(onPressed: () {}, child: const Text('Filled')),
                  OutlinedButton(
                    onPressed: () {},
                    child: const Text('Outline'),
                  ),
                  TextButton(onPressed: () {}, child: const Text('Text')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const new({required this.name, required this.background});

  final String name;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 12,
        children: [
          Text(name, style: text.bodyMedium!.copyWith(color: scheme.onSurface)),
          Text(
            'secondary',
            style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant),
          ),
          Text('link', style: text.bodyMedium!.copyWith(color: scheme.primary)),
        ],
      ),
    );
  }
}

void main() {
  for (final brightness in Brightness.values) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final scale in [1.0, 2.0]) {
        final name =
            'token_sample_${brightness.name}_${locale.languageCode}_'
            '${scale == 1 ? '100' : '200'}';
        testWidgets(name, (tester) async {
          setGoldenSurface(tester, height: scale == 1 ? 420 : 800);

          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: brightness == Brightness.dark
                  ? AppTheme.dark
                  : AppTheme.light,
              locale: locale,
              localizationsDelegates: ZadryaApp.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const TokenSample(),
            ),
          );

          await expectLater(
            find.byType(TokenSample),
            matchesGoldenFile('$name.png'),
          );
        });
      }
    }
  }
}
