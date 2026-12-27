// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/external_link.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/guides/presentation/guide_screen.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

import '../../../goldens.dart';
import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

/// The licenses and attributions (docs/adr/0068-licenses-and-attributions.md).
void main() {
  final bundled = SubstanceDataset.fromJson(
    jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
        as Map<String, Object?>,
  );
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester, {
    bool isDatasetRead = true,
    List<Uri>? opened,
  }) async {
    setGoldenSurface(tester, height: 3000);
    await pumpAppWithDatabase(
      tester,
      db: db,
      dataset: bundled,
      overrides: [
        externalLinkOpenerProvider.overrideWithValue((uri) async {
          opened!.add(uri);
          return true;
        }),
        if (!isDatasetRead)
          substanceCatalogProvider.overrideWith(
            (ref) => Future.error(StateError('unreadable')),
          ),
      ],
    );
    GoRouter.of(tester.element(find.byType(NavigationBar)))
        .go('/settings/licenses');
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Iterable<String> addresses(WidgetTester tester) => [
    for (final address in tester.widgetList<GuideAddress>(
      find.byType(GuideAddress),
    ))
      '${address.url}',
  ];

  appTest('names the license, the lack of warranty and the source code', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('version 3 or any later'), findsOneWidget);
    expect(find.textContaining('no warranty'), findsOneWidget);
    expect(find.textContaining('it is v0.1.0'), findsOneWidget);
    expect(
      addresses(tester),
      contains('https://github.com/Zadrya/Application'),
    );
  });

  /// The address of the card with [label].
  String addressOf(WidgetTester tester, String label) {
    final card = find.widgetWithText(GuideAddress, label);
    return '${tester.widget<GuideAddress>(card).url}';
  }

  for (final isDatasetRead in [true, false]) {
    appTest('names both licenses of the dataset, '
        '${isDatasetRead ? 'read' : 'unreadable'}', (tester) async {
      await open(tester, isDatasetRead: isDatasetRead);
      expect(
        addressOf(tester, 'License of the dataset: CC BY-SA 4.0'),
        'https://creativecommons.org/licenses/by-sa/4.0/',
      );
      expect(
        addressOf(tester, 'License of the dataset: GPL-3.0-or-later'),
        'https://www.gnu.org/licenses/gpl-3.0.html',
      );
      expect(
        find.textContaining('must meet both'),
        isDatasetRead ? findsOneWidget : findsNothing,
      );
    });
  }

  appTest('opens an address only after the confirmation', (tester) async {
    final opened = <Uri>[];
    await open(tester, opened: opened);
    final button = find.byTooltip('Open Source code of Zadrya in your browser');
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await tap(button);
    expect(find.text('Open in your browser?'), findsOneWidget);
    await tap(find.text('Cancel'));
    expect(opened, isEmpty);

    await tap(button);
    expect(opened, isEmpty);
    await tap(find.text('Open browser'));
    expect(opened, [Uri.parse('https://github.com/Zadrya/Application')]);
  });

  appTest('credits every source of the dataset, with its license, and says '
      'that it was changed', (tester) async {
    await open(tester);
    expect(find.textContaining('and changed them'), findsOneWidget);
    for (final (name, license) in [
      ('PsychonautWiki contributors (text)', 'licenses/by-sa/4.0'),
      ('PsychonautWiki contributors (semantic data)', 'licenses/by/4.0'),
      ('PsychonautWiki Journal v11.11, Isaak Hanimann', 'gpl-3.0'),
    ]) {
      final address = tester.widget<GuideAddress>(
        find.ancestor(of: find.text(name), matching: find.byType(GuideAddress)),
      );
      expect(address.detail, contains(license), reason: name);
    }
  });

  appTest('still credits the data when the dataset cannot be read', (
    tester,
  ) async {
    await open(tester, isDatasetRead: false);
    expect(find.textContaining('Derived from PsychonautWiki'), findsOneWidget);
    expect(
      addresses(tester),
      contains('https://creativecommons.org/licenses/by-sa/4.0/'),
    );
  });

  appTest('opens the texts of every license', (tester) async {
    await open(tester);
    await tester.tap(find.text('All license texts'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
