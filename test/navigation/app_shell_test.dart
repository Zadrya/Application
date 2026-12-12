// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/guides/presentation/guides_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/stats/presentation/stats_screen.dart';
import 'package:zadrya/features/substances/presentation/substances_screen.dart';
import 'package:zadrya/navigation/app_shell.dart';
import 'package:zadrya/navigation/router.dart';

import '../features/onboarding/fake_initialization_ports.dart';
import '../pump_app.dart';

/// The tabs in order: English label, Spanish label, path, root screen.
const tabs = [
  ('Journal', 'Diario', '/journal', JournalScreen),
  ('Substances', 'Sustancias', '/substances', SubstancesScreen),
  ('Stats', 'Estadísticas', '/stats', StatsScreen),
  ('Guides', 'Guías', '/guides', GuidesScreen),
  ('Settings', 'Ajustes', '/settings', SettingsScreen),
];

Finder destination(String label) =>
    find.widgetWithText(NavigationDestination, label);

int selectedIndex(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

String location(WidgetTester tester) {
  final router = GoRouter.of(tester.element(find.byType(NavigationBar)));
  return router.routerDelegate.currentConfiguration.uri.path;
}

Future<void> selectTab(WidgetTester tester, String label) async {
  await tester.tap(destination(label));
  await tester.pumpAndSettle();
}

/// Pushes a page on top of the screen of type [screen], in its tab.
Future<void> pushDetail(WidgetTester tester, Type screen, String text) async {
  Navigator.of(tester.element(find.byType(screen))).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(body: Center(child: Text(text))),
    ),
  );
  await tester.pumpAndSettle();
}

/// Runs [body] with semantics enabled, and disposes the handle even when an
/// expectation fails. flutter_test checks for live handles at the end of the
/// test body, before tear-downs run, so addTearDown(handle.dispose) would be
/// too late.
Future<void> withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

void main() {
  testWidgets('shows the five tabs and starts on Journal', (tester) async {
    await pumpApp(tester);

    for (final (label, _, _, _) in tabs) {
      expect(destination(label), findsOneWidget);
    }
    expect(selectedIndex(tester), 0);
    expect(
      AppShell.journalBranchIndex,
      selectedIndex(tester),
      reason: 'the start branch is the one AppShell sends Back to',
    );
    expect(location(tester), '/journal');
    expect(find.widgetWithText(AppBar, 'Journal'), findsOneWidget);
  });

  testWidgets('switches to every tab and back', (tester) async {
    await pumpApp(tester);

    for (final (index, (label, _, path, screen)) in tabs.indexed) {
      await selectTab(tester, label);

      expect(selectedIndex(tester), index);
      expect(location(tester), path);
      expect(find.byType(screen), findsOneWidget);
      expect(find.widgetWithText(AppBar, label), findsOneWidget);
    }
    await selectTab(tester, 'Journal');
    expect(location(tester), '/journal');
  });

  testWidgets('opens a tab from its typed route', (tester) async {
    await pumpApp(tester);

    GoRouter.of(tester.element(find.byType(NavigationBar))).go('/guides');
    await tester.pumpAndSettle();

    expect(selectedIndex(tester), 3);
    expect(find.byType(GuidesScreen), findsOneWidget);
  });

  testWidgets('keeps the state of each tab while another is shown', (
    tester,
  ) async {
    await pumpApp(tester);
    final journal = tester.element(find.byType(JournalScreen));
    await pushDetail(tester, JournalScreen, 'journal detail');
    await selectTab(tester, 'Stats');
    await pushDetail(tester, StatsScreen, 'stats detail');

    await selectTab(tester, 'Journal');

    expect(find.text('journal detail'), findsOneWidget);
    expect(find.text('stats detail'), findsNothing);
    expect(
      tester.element(find.byType(JournalScreen, skipOffstage: false)),
      same(journal),
      reason: 'the Journal screen was kept, not built again',
    );

    await selectTab(tester, 'Stats');

    expect(find.text('stats detail'), findsOneWidget);
    expect(find.text('journal detail'), findsNothing);
  });

  testWidgets('labels the tabs in Spanish', (tester) async {
    await pumpApp(tester, locale: const Locale('es', 'ES'));

    for (final (_, label, _, screen) in tabs) {
      await selectTab(tester, label);

      expect(find.byType(screen), findsOneWidget);
      expect(find.widgetWithText(AppBar, label), findsOneWidget);
    }
  });

  testWidgets('exposes every tab to screen readers, with its state', (
    tester,
  ) async {
    await withSemantics(tester, () async {
      await pumpApp(tester);

      expect(
        tester.getSemantics(destination('Journal')),
        matchesSemantics(
          label: 'Journal\nTab 1 of 5',
          isSelected: true,
          hasSelectedState: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      expect(
        tester.getSemantics(destination('Stats')),
        matchesSemantics(
          label: 'Stats\nTab 3 of 5',
          hasSelectedState: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      expect(find.bySemanticsLabel('Main sections'), findsOneWidget);
      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Journal'),
          ),
        ),
        isSemantics(label: 'Journal', isHeader: true),
      );
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('meets the touch target, label and contrast guidelines '
        '(${brightness.name})', (tester) async {
      await withSemantics(tester, () async {
        await pumpApp(tester, brightness: brightness);

        for (final (label, _, _, _) in tabs) {
          await selectTab(tester, label);

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      });
    });
  }

  for (final locale in [const Locale('en', 'US'), const Locale('es', 'ES')]) {
    testWidgets('lays out every tab with text at 200 % on a small phone '
        '(${locale.languageCode})', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, locale: locale, textScale: 2);

      for (final (en, es, _, screen) in tabs) {
        await selectTab(tester, locale.languageCode == 'es' ? es : en);

        expect(find.byType(screen), findsOneWidget);
        expect(
          MediaQuery.textScalerOf(tester.element(find.byType(screen)))
              .scale(14),
          28,
          reason: 'the text scale of 200 % reaches the screen',
        );
        expect(tester.takeException(), isNull);
      }
    });
  }

  // The labels stay on one line at 200 %; one too wide for its destination
  // ends in an ellipsis, and screen readers still read the whole label.
  for (final locale in [const Locale('en', 'US'), const Locale('es', 'ES')]) {
    for (final width in [320.0, 412.0]) {
      testWidgets('keeps every tab label on one line with text at 200 % '
          '(${locale.languageCode}, $width dp)', (tester) async {
        tester.view
          ..physicalSize = Size(width, 800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await withSemantics(tester, () async {
          await pumpApp(tester, locale: locale, textScale: 2);

          final spanish = locale.languageCode == 'es';
          final labels = [
            for (final (en, es, _, _) in tabs)
              if (spanish) es else en,
          ];
          final paragraphs = {
            for (final label in labels)
              label: tester.renderObject<RenderParagraph>(
                find.descendant(
                  of: find.byType(NavigationBar),
                  matching: find.text(label),
                ),
              ),
          };
          final oneLine = paragraphs.values.first.getFullHeightForCaret(
            const TextPosition(offset: 0),
          );
          for (final label in labels) {
            expect(
              paragraphs[label]!.size.height,
              lessThan(oneLine * 1.5),
              reason: '$label is on one line',
            );
            expect(
              tester.getSemantics(destination(label)).label,
              startsWith('$label\n'),
              reason: 'screen readers read the whole label',
            );
          }
          expect(tester.takeException(), isNull);
        });
      });
    }
  }

  test('the router is disposed with its ProviderScope', () {
    final container = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(
          FakeInitializationPorts(FakeDevice.onboarded()),
        ),
      ],
    );
    final router = container.read(routerProvider);

    container.dispose();

    expect(() => router.routerDelegate.addListener(() {}), throwsFlutterError);
  });
}
