// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/app_icon.dart';

import '../../../core/platform/fake_app_icon_switcher.dart';
import '../../journal/data/journal_test_support.dart';
import '../settings_test_support.dart';

/// The app icon entry of Settings (docs/adr/0059-app-icons.md, "Choosing an
/// icon").
void main() {
  late AppDatabase db;
  late FakeAppIconSwitcher switcher;

  setUp(() {
    db = openTestDatabase();
    switcher = FakeAppIconSwitcher();
  });
  tearDown(() => db.close());

  Finder tile(String title) => find.widgetWithText(ListTile, title);
  Finder inDialog(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: tile(text));
  Finder picture(AppIcon icon, {required Finder of}) =>
      find.descendant(of: of, matching: find.image(AssetImage(icon.picture)));

  Future<void> openSettings(WidgetTester tester) async {
    await pumpAppWithDatabase(tester, db: db, appIcon: switcher);
    GoRouter.of(tester.element(find.byType(NavigationBar))).go('/settings');
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.ensureVisible(tile('App icon'));
    await tester.tap(tile('App icon'));
    await tester.pumpAndSettle();
  }

  appTest('shows the icon the system reports, and changes it', (tester) async {
    switcher.icon = AppIcon.blue;
    await openSettings(tester);
    expect(
      find.descendant(of: tile('App icon'), matching: find.text('Blue')),
      findsOneWidget,
    );
    expect(picture(AppIcon.blue, of: tile('App icon')), findsOneWidget);

    await openDialog(tester);
    for (final (icon, name) in [
      (AppIcon.main, 'Main'),
      (AppIcon.light, 'Light'),
      (AppIcon.blue, 'Blue'),
      (AppIcon.gold, 'Gold'),
    ]) {
      expect(picture(icon, of: inDialog(name)), findsOneWidget);
    }
    await tester.tap(inDialog('Gold'));
    await tester.pumpAndSettle();

    expect(switcher.chosen, [AppIcon.gold]);
    expect(picture(AppIcon.gold, of: tile('App icon')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  appTest('announces the icon in use by its name, and the picture not at '
      'all', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSettings(tester);
    expect(tester.getSemantics(tile('App icon')).label, 'App icon\nMain');

    await openDialog(tester);
    for (final (name, checked) in [('Main', true), ('Gold', false)]) {
      expect(
        tester.getSemantics(inDialog(name)),
        isSemantics(
          label: name,
          hasCheckedState: true,
          isChecked: checked,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
    }
    semantics.dispose();
  });

  appTest('the icon in use is not asked for again', (tester) async {
    await openSettings(tester);
    await openDialog(tester);
    await tester.tap(inDialog('Main'));
    await tester.pumpAndSettle();
    expect(switcher.chosen, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  appTest('says when the system refuses, and keeps what it reports', (
    tester,
  ) async {
    switcher.refuses = true;
    await openSettings(tester);
    await openDialog(tester);
    await tester.tap(inDialog('Gold'));
    await tester.pumpAndSettle();
    expect(find.text('The system did not change the icon.'), findsOneWidget);
    expect(picture(AppIcon.main, of: tile('App icon')), findsOneWidget);
  });

  appTest('says when the system answers but did not change it', (tester) async {
    switcher.ignores = true;
    await openSettings(tester);
    await openDialog(tester);
    await tester.tap(inDialog('Gold'));
    await tester.pumpAndSettle();
    expect(find.text('The system did not change the icon.'), findsOneWidget);
    expect(picture(AppIcon.main, of: tile('App icon')), findsOneWidget);
  });

  appTest('leaving Settings while the system answers is no error', (
    tester,
  ) async {
    switcher.choosing = Completer();
    await openSettings(tester);
    await openDialog(tester);
    await tester.tap(inDialog('Gold'));
    await tester.pumpAndSettle();
    await unmountApp(tester);
    switcher.choosing!.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(switcher.icon, AppIcon.gold);
  });

  appTest('shows nothing where the system has no other icons', (tester) async {
    switcher.icon = null;
    await openSettings(tester);
    expect(find.text('App icon'), findsNothing);
    expect(tile('Theme'), findsOneWidget);
  });

  appTest('cannot be changed when the icon in use is not known', (
    tester,
  ) async {
    switcher.readFails = true;
    await openSettings(tester);
    expect(tester.widget<ListTile>(tile('App icon')).enabled, isFalse);
    expect(
      find.text(
        'The system did not say which icon is in use, so it cannot be '
        'changed now.',
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile('App icon'), matching: find.byType(Image)),
      findsNothing,
    );
  });

  for (final (platform, told) in [
    (TargetPlatform.android, findsOneWidget),
    (TargetPlatform.iOS, findsNothing),
  ]) {
    appTest('what Android does after a change is told on ${platform.name}: '
        '${told == findsOneWidget}', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await openSettings(tester);
        await openDialog(tester);
        expect(find.textContaining('Android usually closes Zadrya'), told);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
