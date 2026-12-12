// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/features/guides/application/guide_providers.dart';
import 'package:zadrya/features/guides/data/guide_repository.dart';
import 'package:zadrya/features/guides/presentation/guide_screen.dart';
import 'package:zadrya/features/guides/presentation/guides_screen.dart';
import 'package:zadrya/features/substances/application/external_link.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../goldens.dart';
import '../../../pump_app.dart';

/// A repository whose catalog never arrives, or fails.
final class FakeGuideRepository implements GuideRepository {
  new(this.result);

  final Future<GuideCatalog> Function() result;

  @override
  Future<GuideCatalog> load(String languageCode) => result();
}

Future<void> goTo(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(NavigationBar))).go(location);
  await tester.pumpAndSettle();
}

/// Pumps [child] alone, over [repository], in English.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget child,
  GuideRepository repository, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [guideRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: ZadryaApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the six guides under the harm reduction notice', (
    tester,
  ) async {
    setGoldenSurface(tester, height: 1600);
    await pumpApp(tester);
    await goTo(tester, '/guides');

    expect(find.text('Not medical advice'), findsOneWidget);
    for (final title in [
      'Researching a substance',
      'Drug checking and reagents',
      'Volumetric dosing',
      'Routes of administration',
      'Set and setting',
      'Emergency signs and when to seek help',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
  });

  testWidgets('shows the Spanish guides when the app is in Spanish', (
    tester,
  ) async {
    await pumpApp(tester, locale: const Locale('es', 'ES'));
    await goTo(tester, '/guides');

    expect(find.text('Informarse sobre una sustancia'), findsOneWidget);
    expect(find.text('No es consejo médico'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Guías'), findsOneWidget);
  });

  testWidgets('opens a guide from the list and goes back to it', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTo(tester, '/guides');

    await tester.tap(find.text('Volumetric dosing'));
    await tester.pumpAndSettle();

    expect(find.byType(GuideScreen), findsOneWidget);
    expect(
      find.textContaining('many substances do not dissolve in water'),
      findsOneWidget,
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(GuidesScreen), findsOneWidget);
    expect(find.byType(GuideScreen), findsNothing);
  });

  testWidgets('shows headings, numbered steps, links and sources', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    setGoldenSurface(tester, height: 6000);
    await pumpApp(tester);
    await goTo(tester, '/guides/emergency');

    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Emergency signs and when to seek help'),
        ),
      ),
      isSemantics(isHeader: true),
    );
    expect(
      tester.getSemantics(find.text('What to do')),
      isSemantics(isHeader: true),
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Emergency signs and when to seek help'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.textContaining('Links open in your browser')).dy,
      lessThan(tester.getTopLeft(find.text('Sources and licenses')).dy),
    );
    expect(find.text('1.'), findsNWidgets(2));
    expect(find.text('8.'), findsOneWidget);
    expect(find.text('Call emergency services.'), findsOneWidget);
    // Bullet markers are decoration, not read by screen readers.
    expect(find.bySemanticsLabel('•'), findsNothing);

    expect(
      find.text(
        'By PsychonautWiki contributors. License: CC-BY-SA-4.0 '
        '(https://creativecommons.org/licenses/by-sa/4.0/)',
      ),
      findsNWidgets(2),
    );
    expect(
      find.text(
        'By Isaak Hanimann. License: GPL-3.0-or-later '
        '(https://www.gnu.org/licenses/gpl-3.0.html)',
      ),
      findsOneWidget,
    );
    expect(
      find.text('https://psychonautwiki.org/wiki/Substance_overdose'),
      findsNWidgets(2),
    );
    handle.dispose();
  });

  testWidgets('copies a link address only when the user asks, and says so', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add(
            (call.arguments as Map<Object?, Object?>)['text']! as String,
          );
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpApp(tester);
    await goTo(tester, '/guides/volumetric-dosing');
    expect(copied, isEmpty);

    final button = find.byTooltip(
      'Copy the address of PsychonautWiki: Volumetric liquid dosing',
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(copied, [
      'https://psychonautwiki.org/wiki/Volumetric_liquid_dosing',
    ]);
    expect(find.text('Address copied'), findsOneWidget);
  });

  testWidgets('opens a link in the browser only after the notice', (
    tester,
  ) async {
    final opened = <Uri>[];
    await pumpApp(
      tester,
      overrides: [
        externalLinkOpenerProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return true;
        }),
      ],
    );
    await goTo(tester, '/guides/volumetric-dosing');
    final button = find.byTooltip(
      'Open PsychonautWiki: Volumetric liquid dosing in your browser',
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Open in your browser?'), findsOneWidget);
    expect(
      find.textContaining(
        'https://psychonautwiki.org/wiki/Volumetric_liquid_dosing',
      ),
      findsWidgets,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open browser'));
    await tester.pumpAndSettle();
    expect(opened, [
      Uri.parse('https://psychonautwiki.org/wiki/Volumetric_liquid_dosing'),
    ]);
    expect(find.text('The browser could not be opened.'), findsNothing);
  });

  for (final (name, opener) in <(String, ExternalLinkOpener)>[
    ('returns false', (_) async => false),
    ('throws', (_) async => throw Exception('no browser')),
    ('throws an Error', (_) async => throw StateError('no browser')),
  ]) {
    testWidgets('says so when the browser opener $name', (tester) async {
      await pumpApp(
        tester,
        overrides: [externalLinkOpenerProvider.overrideWithValue(opener)],
      );
      await goTo(tester, '/guides/volumetric-dosing');
      final button = find.byTooltip(
        'Open PsychonautWiki: Volumetric liquid dosing in your browser',
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open browser'));
      await tester.pumpAndSettle();

      expect(find.text('The browser could not be opened.'), findsOneWidget);
    });
  }

  testWidgets('shows the Spanish notice before opening a link', (tester) async {
    await pumpApp(
      tester,
      locale: const Locale('es', 'ES'),
      overrides: [
        externalLinkOpenerProvider.overrideWithValue((_) async => true),
      ],
    );
    await goTo(tester, '/guides/volumetric-dosing');
    final button = find.byTooltip(
      'Abrir PsychonautWiki: Dosificación volumétrica (en inglés) en tu '
      'navegador',
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('¿Abrir en el navegador?'), findsOneWidget);
    expect(find.textContaining('Zadrya no envía nada'), findsOneWidget);
  });

  testWidgets('credits the Spanish sources with "Autoría"', (tester) async {
    setGoldenSurface(tester, height: 6000);
    await pumpApp(tester, locale: const Locale('es', 'ES'));
    await goTo(tester, '/guides/emergency');

    expect(
      find.text(
        'Autoría: Colaboradores de PsychonautWiki. Licencia: CC-BY-SA-4.0 '
        '(https://creativecommons.org/licenses/by-sa/4.0/)',
      ),
      findsNWidgets(2),
    );
    expect(find.textContaining('De Colaboradores'), findsNothing);
  });

  testWidgets('credits a source whose license address is unknown without '
      'it', (tester) async {
    setGoldenSurface(tester, height: 3000);
    final repository = FakeGuideRepository(
      () async => GuideCatalog(
        language: 'en',
        guides: [
          Guide(
            id: 'emergency',
            title: 'T',
            summary: 'S',
            blocks: const [GuideParagraph('P')],
            sources: [
              GuideSource(
                name: 'Source',
                creator: 'Someone',
                url: Uri.parse('https://example.org/s'),
                license: 'MIT',
              ),
            ],
          ),
        ],
      ),
    );
    await pumpScreen(
      tester,
      const GuideScreen(guideId: 'emergency'),
      repository,
    );
    expect(find.text('By Someone. License: MIT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says so when a guide does not exist', (tester) async {
    await pumpApp(tester);
    await goTo(tester, '/guides/no-such-guide');

    expect(find.text('This guide does not exist.'), findsOneWidget);
  });

  testWidgets('shows an error, never part of a list, when the guides fail', (
    tester,
  ) async {
    final repository = FakeGuideRepository(
      () async => throw const GuideFormatException('broken'),
    );
    await pumpScreen(tester, GuidesScreen(onOpen: (_) {}), repository);
    expect(find.text('The guides could not be loaded.'), findsOneWidget);

    await pumpScreen(
      tester,
      const GuideScreen(guideId: 'emergency'),
      repository,
    );
    expect(find.text('The guides could not be loaded.'), findsOneWidget);
  });

  testWidgets('announces the loading guides', (tester) async {
    final pending = Completer<GuideCatalog>();
    await pumpScreen(
      tester,
      GuidesScreen(onOpen: (_) {}),
      FakeGuideRepository(() => pending.future),
      settle: false,
    );
    expect(find.bySemanticsLabel('Loading the guides'), findsOneWidget);

    await pumpScreen(
      tester,
      const GuideScreen(guideId: 'emergency'),
      FakeGuideRepository(() => pending.future),
      settle: false,
    );
    expect(find.bySemanticsLabel('Loading the guides'), findsOneWidget);
  });

  for (final location in ['/guides', '/guides/emergency']) {
    testWidgets('$location meets the tap target, label and contrast '
        'guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await goTo(tester, location);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('$location fits text at 200 % in ${locale.languageCode}, '
          'down to its last item', (tester) async {
        await pumpApp(tester, locale: locale, textScale: 2);
        await goTo(tester, location);
        final (screen, last) = location == '/guides'
            ? (
                find.byType(GuidesScreen),
                find.text(
                  locale.languageCode == 'es'
                      ? 'Señales de emergencia y cuándo pedir ayuda'
                      : 'Emergency signs and when to seek help',
                ),
              )
            : (
                find.byType(GuideScreen),
                find.text(
                  'https://github.com/isaakhanimann/'
                  'psychonautwiki-journal-android/blob/'
                  '73f013752cea2f05558c1ed091cdccd3dfcde62b/app/src/main/java/'
                  'com/isaakhanimann/journal/ui/tabs/safer/SaferUseScreen.kt',
                ),
              );
        // The screen's own list, not the Scrollable inside a SelectableText.
        final list = find
            .descendant(of: screen, matching: find.byType(Scrollable))
            .first;
        expect(
          tester.widget<Scrollable>(list).axisDirection,
          AxisDirection.down,
        );
        await tester.scrollUntilVisible(
          last,
          300,
          scrollable: list,
          maxScrolls: 200,
        );
        await tester.pumpAndSettle();

        expect(last, findsOneWidget);
        final viewport = tester.getRect(list);
        final rect = tester.getRect(last);
        expect(rect.top, greaterThanOrEqualTo(viewport.top));
        expect(rect.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
