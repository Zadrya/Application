// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/guides/presentation/guide_screen.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';

import '../../../goldens.dart';
import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

/// The licenses and attributions (docs/adr/0067-licenses-and-attributions.md).
void main() {
  final bundled = SubstanceDataset.fromJson(
    jsonDecode(File('assets/dataset/substances.json').readAsStringSync())
        as Map<String, Object?>,
  );
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, {bool isDatasetRead = true}) async {
    setGoldenSurface(tester, height: 3000);
    await pumpAppWithDatabase(
      tester,
      db: db,
      dataset: bundled,
      overrides: [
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
    expect(find.textContaining('tag v0.1.0'), findsOneWidget);
    expect(
      addresses(tester),
      contains('https://github.com/Zadrya/Application'),
    );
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
