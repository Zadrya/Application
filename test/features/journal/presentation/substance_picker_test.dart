// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/presentation/substance_picker.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import 'log_test_support.dart';

final CustomSubstance valerian = CustomSubstance(
  id: UuidV7().next(),
  name: 'Valériane',
  units: 'g',
);

/// Opens the picker from a button, and keeps what it gives back.
Future<List<LogSubstance?>> pumpPicker(
  WidgetTester tester, {
  List<LogSubstance> recent = const [],
  List<Substance>? catalog,
  List<CustomSubstance>? custom,
}) async {
  tester.view
    ..physicalSize = const Size(400, 1200)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final picked = <LogSubstance?>[];
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: ZadryaApp.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked.add(
            await Navigator.of(context).push<LogSubstance>(
              MaterialPageRoute(
                builder: (_) => SubstancePickerScreen(
                  catalog: catalog ?? logDataset.substances,
                  custom: custom ?? [valerian],
                  recent: recent,
                ),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return picked;
}

Future<void> search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
}

/// The names listed, in order.
List<String> listed(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
    (tile.title! as Text).data!,
];

void main() {
  testWidgets('finds a substance with a typo', (tester) async {
    final picked = await pumpPicker(tester);
    await search(tester, 'ketamien');

    expect(listed(tester), ['Ketamine']);
    await tester.tap(find.text('Ketamine'));
    await tester.pumpAndSettle();
    expect(picked.single!.ref, 'Ketamine');
  });

  testWidgets('says which alias a substance was found by', (tester) async {
    await pumpPicker(tester);
    await search(tester, 'moly');

    expect(listed(tester), ['MDMA']);
    expect(find.text('Also known as Molly'), findsOneWidget);
  });

  testWidgets("finds one of the user's own without its accent", (tester) async {
    final picked = await pumpPicker(tester);
    await search(tester, 'valeriane');

    expect(listed(tester), ['Valériane']);
    await tester.tap(find.text('Valériane'));
    await tester.pumpAndSettle();
    expect(picked.single!.custom, valerian);
  });

  testWidgets('keeps the recent ones that match, latest first', (tester) async {
    await pumpPicker(
      tester,
      recent: [
        LogSubstance.custom(valerian),
        for (final name in ['Phenelzine', 'MDMA', 'Caffeine'])
          LogSubstance.catalog(
            logDataset.substances.firstWhere((s) => s.name == name),
          ),
      ],
    );
    expect(listed(tester).take(4), [
      'Valériane',
      'Phenelzine',
      'MDMA',
      'Caffeine',
    ]);

    await search(tester, 'ne');
    // The recent ones, then the own one, then the catalog.
    expect(listed(tester), [
      'Valériane',
      'Phenelzine',
      'Caffeine',
      'Valériane',
      'Caffeine',
      'Ketamine',
      'Phenelzine',
    ]);
  });

  testWidgets('a full name is first, above near ones logged lately and near '
      'own ones', (tester) async {
    Substance named(String name) => Substance(
      name: name,
      aliases: const [],
      url: 'https://psychonautwiki.org/wiki/$name',
      categories: const [],
      classes: const SubstanceClasses(psychoactive: [], chemical: []),
      roas: const [],
      crossTolerances: const [],
      interactions: const Interactions(
        dangerous: [],
        unsafe: [],
        uncertain: [],
      ),
      toxicities: const [],
    );
    final near = [
      for (final name in ['MDA', 'MDEA', 'MDAI']) named(name),
    ];
    final own = CustomSubstance(id: UuidV7().next(), name: 'MDNA', units: 'mg');
    final picked = await pumpPicker(
      tester,
      catalog: [...near, named('MDMA')],
      custom: [own],
      recent: [
        for (final substance in near) LogSubstance.catalog(substance),
        LogSubstance.custom(own),
      ],
    );
    await search(tester, 'MDMA');

    expect(listed(tester), ['MDMA', 'MDA', 'MDAI', 'MDEA']);
    expect(find.text('Exact match'), findsOneWidget);
    expect(find.text('Recent'), findsNothing);
    expect(find.text('Your substances'), findsNothing);

    // With nothing better, they are where they always are.
    await search(tester, 'MDXA');
    expect(listed(tester).take(5), ['MDA', 'MDEA', 'MDAI', 'MDNA', 'MDNA']);
    await search(tester, 'MDMA');
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(picked.single!.ref, 'MDMA');
  });

  testWidgets('never corrects what is typed', (tester) async {
    await pumpPicker(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).autocorrect,
      isFalse,
    );
  });

  testWidgets('says when nothing matches', (tester) async {
    await pumpPicker(tester);
    await search(tester, 'zzzz');

    expect(listed(tester), isEmpty);
    expect(find.text('No substance matches your search.'), findsOneWidget);
  });
}
