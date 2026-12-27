// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/external_link.dart';
import 'package:zadrya/features/substances/application/psychonautwiki_article.dart';
import 'package:zadrya/features/substances/presentation/interaction_checker_screen.dart';
import 'package:zadrya/features/substances/presentation/substance_screen.dart';
import 'package:zadrya/features/substances/presentation/substances_screen.dart';

import '../../../pump_app.dart';
import 'screen_dataset.dart';

/// Opens the Substances tab.
Future<void> openTab(WidgetTester tester, {String label = 'Substances'}) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

/// Goes to [location] in the app's router.
Future<void> goTo(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(NavigationBar))).go(location);
  await tester.pumpAndSettle();
}

/// The names in the catalog list, in order.
List<String> listedNames(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(
      of: find.byType(SubstancesScreen),
      matching: find.byType(ListTile),
    ),
  ))
    (tile.title! as Text).data!,
];

/// Pumps the app on a tall surface, so that long pages are built whole.
Future<void> pumpTall(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  tester.view
    ..physicalSize = const Size(800, 4000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(tester, overrides: overrides);
}

/// Pumps the app with no substance of the user's own, on a surface that shows
/// the whole small catalog.
Future<void> pumpCatalog(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
}) async {
  tester.view
    ..physicalSize = const Size(800, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(tester, locale: locale, overrides: [ownSubstances(const [])]);
}

Future<void> scrollTo(WidgetTester tester, Finder finder) =>
    tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );

void main() {
  group('catalog', () {
    testWidgets('lists the whole catalog by name', (tester) async {
      await pumpCatalog(tester);
      await openTab(tester);

      expect(listedNames(tester), [
        'Ayahuasca',
        'Caffeine',
        'Ketamine',
        'MDMA',
        'Tramadol',
      ]);
      expect(find.text('5 substances'), findsOneWidget);
    });

    testWidgets('searches by alias, without accents, and says which alias', (
      tester,
    ) async {
      await pumpCatalog(tester);
      await openTab(tester);

      await tester.enterText(find.byType(TextField), 'yage');
      await tester.pumpAndSettle();

      expect(listedNames(tester), ['Ayahuasca']);
      expect(find.text('Also known as Yagé'), findsOneWidget);
      expect(find.text('1 substance'), findsOneWidget);
    });

    testWidgets('finds a name with a typo', (tester) async {
      await pumpCatalog(tester);
      await openTab(tester);

      await tester.enterText(find.byType(TextField), 'ketamien');
      await tester.pumpAndSettle();

      expect(listedNames(tester), ['Ketamine']);
    });

    testWidgets('says when nothing matches, and clears the search', (
      tester,
    ) async {
      await pumpCatalog(tester);
      await openTab(tester);

      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();

      expect(listedNames(tester), isEmpty);
      expect(find.textContaining('No substance matches'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear the search'));
      await tester.pumpAndSettle();

      expect(listedNames(tester), hasLength(5));
    });

    testWidgets('filters by class, and back to all classes', (tester) async {
      await pumpCatalog(tester);
      await openTab(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Stimulant'));
      await tester.pumpAndSettle();

      expect(listedNames(tester), ['Caffeine', 'MDMA']);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Stimulant'))
            .selected,
        isTrue,
      );

      await tester.enterText(find.byType(TextField), 'caf');
      await tester.pumpAndSettle();
      expect(listedNames(tester), ['Caffeine']);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All classes'));
      await tester.pumpAndSettle();
      expect(listedNames(tester), ['Caffeine']);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(listedNames(tester), hasLength(5));
    });

    testWidgets('names the classes in Spanish', (tester) async {
      await pumpCatalog(tester, locale: const Locale('es', 'ES'));
      await openTab(tester, label: 'Sustancias');

      expect(find.widgetWithText(ChoiceChip, 'Todas las clases'), findsOne);
      expect(find.widgetWithText(ChoiceChip, 'Estimulante'), findsOne);
      expect(find.text('5 sustancias'), findsOneWidget);
    });

    testWidgets('opens a substance page and comes back', (tester) async {
      await pumpCatalog(tester);
      await openTab(tester);

      await tester.tap(find.widgetWithText(ListTile, 'MDMA'));
      await tester.pumpAndSettle();

      expect(find.byType(SubstanceScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'MDMA'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SubstancesScreen), findsOneWidget);
    });

    testWidgets('opens the checker', (tester) async {
      await pumpCatalog(tester);
      await openTab(tester);

      await tester.tap(find.byTooltip('Check interactions'));
      await tester.pumpAndSettle();

      expect(find.byType(InteractionCheckerScreen), findsOneWidget);
    });
  });

  group('substance page', () {
    testWidgets('shows the dose classes of a route in tabular figures', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');

      for (final (name, range) in [
        ('Threshold', '20–40 mg'),
        ('Light', '40–75 mg'),
        ('Common', '75–140 mg'),
        ('Strong', '140–180 mg'),
        ('Heavy', '180 mg or more'),
      ]) {
        expect(find.text(name), findsOneWidget);
        final text = tester.widget<Text>(find.text(range));
        expect(
          text.style!.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      }
    });

    testWidgets('switches route, and shows missing data as such', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');

      await tester.tap(find.widgetWithText(ChoiceChip, 'Insufflated'));
      await tester.pumpAndSettle();

      // thresholdMin 10 and commonMin 30.5 only: the classes a missing
      // boundary cannot separate share a row, and the open top reaches heavy
      // rather than stopping at common (ADR 0016, doseTable).
      expect(find.text('Threshold to light'), findsOneWidget);
      expect(find.text('10–30.5 mg'), findsOneWidget);
      expect(find.text('Common to heavy'), findsOneWidget);
      expect(find.text('30.5 mg or more'), findsOneWidget);
      for (final name in ['Threshold', 'Light', 'Common', 'Strong', 'Heavy']) {
        expect(find.text(name), findsNothing);
      }
      expect(
        find.textContaining('no durations for this route'),
        findsOneWidget,
      );
    });

    testWidgets('draws the curve, or says it is approximate', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');
      expect(find.bySemanticsLabel(RegExp('Effect curve')), findsOneWidget);
      expect(find.text('Onset'), findsOneWidget);
      expect(find.text('20–60 min'), findsOneWidget);
      expect(find.text('3–6 h'), findsOneWidget);

      await goTo(tester, '/substances/substance/Ayahuasca');
      expect(find.textContaining('Approximate curve'), findsOneWidget);
    });

    testWidgets('groups interactions by severity, and names who lists them', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/Ayahuasca');

      await scrollTo(tester, find.text('Interactions'));
      // Ayahuasca lists nothing itself, yet MDMA lists a group it belongs
      // to: the note speaks of its own page only, and the entry still shows.
      expect(
        find.text(
          "This substance's own page lists no interactions. This does not "
          'mean any combination is safe.',
        ),
        findsOneWidget,
      );
      expect(find.text('Dangerous'), findsOneWidget);
      expect(
        find.text('MDMA lists the group MAOIs, which includes Ayahuasca'),
        findsOneWidget,
      );
      expect(find.textContaining('not known to be safe'), findsOneWidget);
      expect(find.textContaining('safe.'), findsWidgets);
      expect(find.text('Safe'), findsNothing);
    });

    testWidgets('cuts a long member list of a group, and expands it', (
      tester,
    ) async {
      final members = [for (var i = 1; i <= 80; i++) 'Member substance $i'];
      tester.view
        ..physicalSize = const Size(800, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, dataset: screenDatasetWith(maoiMembers: members));
      await goTo(tester, '/substances/substance/MDMA');

      final list = find.textContaining('80 substances: Member substance 1,');
      expect(tester.widget<Text>(list).maxLines, 4);
      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(list).maxLines, isNull);
      expect(find.text('Show less'), findsOneWidget);
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(list).maxLines, 4);
    });

    testWidgets('a short member list has nothing to expand', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');
      expect(find.text('1 substance: Ayahuasca'), findsOneWidget);
      expect(find.text('Show all'), findsNothing);
    });

    testWidgets('opens another substance from an interaction', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');

      final tramadol = find.widgetWithText(ListTile, 'Tramadol');
      await scrollTo(tester, tramadol);
      await tester.tap(tramadol);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Tramadol'), findsOneWidget);
    });

    testWidgets('shows tolerance, cross-tolerance, tips and attribution', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');

      for (final text in [
        'with prolonged and repeated use',
        '1 month',
        'Serotonergic',
        'Drink water in moderation.',
      ]) {
        await scrollTo(tester, find.text(text));
      }
      await scrollTo(tester, find.textContaining('CC-BY-SA-4.0'));
      expect(find.textContaining('version 1.2.0'), findsOneWidget);
    });

    testWidgets('opens the article only after the notice', (tester) async {
      final opened = <Uri>[];
      await pumpTall(
        tester,
        overrides: [
          externalLinkOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
      );
      await goTo(tester, '/substances/substance/MDMA');
      final button = find.text('Read the article on PsychonautWiki');
      await scrollTo(tester, button);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Open in your browser?'), findsOneWidget);
      expect(
        find.textContaining('https://psychonautwiki.org/wiki/MDMA'),
        findsWidgets,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open browser'));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://psychonautwiki.org/wiki/MDMA')]);
    });

    for (final (name, opener) in <(String, ExternalLinkOpener)>[
      ('returns false', (_) async => false),
      ('throws an Exception', (_) async => throw Exception('no browser')),
      ('throws an Error', (_) async => throw StateError('no browser')),
    ]) {
      testWidgets('says when the browser could not be opened: the opener '
          '$name', (tester) async {
        await pumpTall(
          tester,
          overrides: [externalLinkOpenerProvider.overrideWithValue(opener)],
        );
        await goTo(tester, '/substances/substance/MDMA');
        final button = find.text('Read the article on PsychonautWiki');
        await scrollTo(tester, button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open browser'));
        await tester.pumpAndSettle();

        expect(find.text('The browser could not be opened.'), findsOneWidget);
      });
    }

    testWidgets('says next to every summary that nothing is known to be '
        'safe (ADR 0037)', (tester) async {
      const notice =
          'Not medical advice. No substance, dose or combination is known to '
          "be safe. The summary is PsychonautWiki's text, shown as written "
          'there.';
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/MDMA');
      expect(find.text(notice), findsOneWidget);
      // Read as one sentence, the icon left out.
      expect(find.bySemanticsLabel(notice), findsOneWidget);

      // A page without a summary still says it.
      await goTo(tester, '/substances/substance/Ketamine');
      expect(
        find.text('The dataset has no summary for this substance.'),
        findsOne,
      );
      expect(find.text(notice), findsOneWidget);
    });

    testWidgets('says it in Spanish', (tester) async {
      tester.view
        ..physicalSize = const Size(800, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, locale: const Locale('es'));
      await goTo(tester, '/substances/substance/MDMA');
      expect(
        find.textContaining(
          'No se sabe de ninguna sustancia, dosis ni '
          'combinación que sea segura.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a substance without routes says so', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/Ketamine');

      expect(find.textContaining('no route of administration'), findsOne);
    });

    testWidgets('a name the catalog does not have says so', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/substance/Nothing');

      expect(
        find.text('This substance is not in the current catalog.'),
        findsOne,
      );
    });
  });

  group('checker', () {
    Future<void> add(WidgetTester tester, String text, {String? pick}) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, pick ?? text).first);
      await tester.pumpAndSettle();
    }

    testWidgets('asks for two substances, then shows the matrix', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker');

      expect(find.textContaining('at least two'), findsOneWidget);
      await add(tester, 'mdma', pick: 'MDMA');
      expect(find.textContaining('at least two'), findsOneWidget);
      await add(tester, 'tram', pick: 'Tramadol');

      expect(find.text('Highest: Dangerous'), findsOneWidget);
      expect(find.text('MDMA and Tramadol'), findsOneWidget);
      expect(find.text('MDMA lists Tramadol: Dangerous.'), findsOneWidget);
      expect(
        find.bySemanticsLabel('MDMA and Tramadol: Dangerous'),
        findsWidgets,
      );
    });

    for (final (width, grid) in [(800.0, true), (400.0, false)]) {
      testWidgets('shows three picks as a ${grid ? 'grid' : 'list of pairs'} '
          'when $width wide, with every pair labelled', (tester) async {
        tester.view
          ..physicalSize = Size(width, 4000)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final handle = tester.ensureSemantics();
        try {
          await pumpApp(tester);
          await goTo(tester, '/substances/checker?substance=MDMA');
          await add(tester, 'Caffeine', pick: 'Caffeine');
          await add(tester, 'Ayahuasca', pick: 'Ayahuasca');

          expect(find.byType(Table), grid ? findsOneWidget : findsNothing);
          // Every pair stays on screen: nothing scrolls sideways.
          final sideways = find.byWidgetPredicate(
            (w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal,
          );
          if (grid) {
            final position = tester
                .state<ScrollableState>(
                  find.descendant(
                    of: sideways,
                    matching: find.byType(Scrollable),
                  ),
                )
                .position;
            expect(position.maxScrollExtent, 0);
          } else {
            expect(sideways, findsNothing);
          }
          for (final label in [
            'MDMA and Caffeine: Uncertain',
            'MDMA and Ayahuasca: Dangerous',
            'Caffeine and Ayahuasca: No data',
          ]) {
            expect(find.bySemanticsLabel(label), findsWidgets, reason: label);
          }
        } finally {
          handle.dispose();
        }
      });
    }

    testWidgets('shows missing data for every pair that has it', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=Ayahuasca');

      await add(tester, 'ketamine', pick: 'Ketamine');

      expect(find.text('Highest: No data'), findsOneWidget);
      expect(
        find.textContaining('No interaction data for Ayahuasca'),
        findsOneWidget,
      );
      expect(
        find.textContaining('No interaction data for Ketamine'),
        findsOneWidget,
      );
      expect(
        find.textContaining('does not mean the combination is safe'),
        findsOne,
      );
    });

    testWidgets('a dangerous pair does not hide a pair without data', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=MDMA');
      await add(tester, 'ayahuasca', pick: 'Ayahuasca');
      await add(tester, 'caffeine', pick: 'Caffeine');

      expect(find.text('Highest: Dangerous'), findsOneWidget);
      final card = find.ancestor(
        of: find.text('Ayahuasca and Caffeine'),
        matching: find.byType(Card),
      );
      await scrollTo(tester, find.text('Ayahuasca and Caffeine'));
      expect(
        find.descendant(of: card, matching: find.text('No data')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('No interaction data for Ayahuasca'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a typed name outside the catalog has no data', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=Caffeine');

      await add(
        tester,
        'My blend',
        pick: 'Add My blend as a name outside the catalog',
      );

      expect(find.text('My blend (outside the catalog)'), findsOneWidget);
      expect(find.text('Highest: No data'), findsOneWidget);
    });

    testWidgets('a name from the address that the catalog lacks is picked as '
        'a name outside the catalog', (tester) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=Unknownium');

      expect(find.text('Unknownium (outside the catalog)'), findsOneWidget);

      await add(tester, 'Caffeine', pick: 'Caffeine');
      expect(find.text('Highest: No data'), findsOneWidget);
      expect(
        find.textContaining('No interaction data for Unknownium'),
        findsOneWidget,
      );
    });

    testWidgets('a catalog name from the address is picked as that substance', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=Tramadol');

      expect(find.text('Tramadol'), findsOneWidget);
      expect(find.textContaining('outside the catalog'), findsNothing);
      await add(tester, 'MDMA', pick: 'MDMA');
      expect(find.text('Highest: Dangerous'), findsOneWidget);
    });

    testWidgets('a typed alias of a picked substance is merged and explained', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=MDMA');

      await add(
        tester,
        'molly',
        pick: 'Add molly as a name outside the catalog',
      );

      expect(
        find.text(
          'molly is the same substance as MDMA, so it is not paired with it.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Only one substance is left'), findsOneWidget);
    });

    testWidgets('a picked substance is marked and can be removed', (
      tester,
    ) async {
      await pumpTall(tester);
      await goTo(tester, '/substances/checker?substance=MDMA');

      await tester.enterText(find.byType(TextField), 'mdma');
      await tester.pumpAndSettle();
      expect(find.text('already picked'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove MDMA'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
    });
  });

  group('accessibility', () {
    const screens = [
      '/substances',
      '/substances/substance/MDMA',
      '/substances/substance/Ayahuasca',
      '/substances/checker?substance=MDMA',
    ];

    for (final brightness in Brightness.values) {
      testWidgets('meets the touch target, label and contrast guidelines '
          '(${brightness.name})', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          tester.view
            ..physicalSize = const Size(800, 4000)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await pumpApp(tester, brightness: brightness);
          for (final location in screens) {
            await goTo(tester, location);
            if (location.contains('checker')) {
              await tester.enterText(find.byType(TextField), 'Caffeine');
              await tester.pumpAndSettle();
              await tester.tap(find.widgetWithText(ListTile, 'Caffeine'));
              await tester.pumpAndSettle();
            }
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          handle.dispose();
        }
      });
    }

    for (final locale in [const Locale('en', 'US'), const Locale('es', 'ES')]) {
      testWidgets('lays out every screen with text at 200 % on a small phone '
          '(${locale.languageCode})', (tester) async {
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpApp(tester, locale: locale, textScale: 2);
        for (final location in screens) {
          await goTo(tester, location);
          final list = find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first;
          // Scroll through the whole screen, so every part is laid out.
          for (var i = 0; i < 60; i++) {
            await tester.drag(list, const Offset(0, -400));
            await tester.pump();
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: location);
        }
      });
    }

    testWidgets('announces the interaction levels with words, not colors', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpTall(tester);
        await goTo(tester, '/substances/checker?substance=MDMA');
        await tester.enterText(find.byType(TextField), 'Ayahuasca');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Ayahuasca'));
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('MDMA and Ayahuasca: Dangerous'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('^Highest: Dangerous')),
          findsOneWidget,
        );
        expect(find.byTooltip('Remove MDMA'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });
  });

  test('only https PsychonautWiki addresses are opened', () {
    expect(
      psychonautWikiArticle('https://psychonautwiki.org/wiki/MDMA'),
      Uri.parse('https://psychonautwiki.org/wiki/MDMA'),
    );
    for (final url in [
      'http://psychonautwiki.org/wiki/MDMA',
      'https://psychonautwiki.org.example.com/wiki/MDMA',
      'https://example.org/wiki/MDMA',
      'https://user@psychonautwiki.org/wiki/MDMA',
      'https://psychonautwiki.org:8443/wiki/MDMA',
      'javascript:alert(1)',
      '',
    ]) {
      expect(psychonautWikiArticle(url), isNull, reason: url);
    }
  });
}
