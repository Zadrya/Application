// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/substances/presentation/interaction_checker_screen.dart';
import 'package:zadrya/features/substances/presentation/substance_screen.dart';
import 'package:zadrya/features/substances/presentation/substances_screen.dart';
import 'package:zadrya/navigation/routes.dart';

import '../pump_app.dart';
import 'app_shell_test.dart'
    show location, pushDetail, selectTab, selectedIndex;

/// What the app told the platform about the system Back button.
class _PlatformBack {
  /// Every `SystemNavigator.setFrameworkHandlesBack` value, in order. On
  /// Android the engine only forwards Back to the app while the last one is
  /// true; otherwise the system closes the activity.
  final List<bool> handlesBack = [];

  /// How many times the app asked the platform to close it.
  int pops = 0;

  bool get frameworkHandlesBack => handlesBack.isNotEmpty && handlesBack.last;
}

/// Starts the app resumed on Android and records its platform back calls.
Future<_PlatformBack> _pumpAndroidApp(WidgetTester tester) async {
  final platform = _PlatformBack();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      switch (call.method) {
        case 'SystemNavigator.setFrameworkHandlesBack':
          platform.handlesBack.add(call.arguments as bool);
        case 'SystemNavigator.pop':
          platform.pops++;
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
  // Without a lifecycle state the app never reports to the engine.
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await pumpApp(tester);
  return platform;
}

/// The non-predictive system Back (a key or the three-button bar).
Future<void> _pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// A predictive back gesture, from its start to its commit, as the Android
/// embedding sends it on API 34 and later.
Future<void> _swipeBack(WidgetTester tester) async {
  const codec = StandardMethodCodec();
  Future<void> send(String method, [Object? arguments]) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.backGesture.name,
      codec.encodeMethodCall(MethodCall(method, arguments)),
      (_) {},
    );
  }

  final event = <String, Object?>{
    'touchOffset': <double>[0, 400],
    'progress': 0.0,
    'swipeEdge': 0,
  };
  await send('startBackGesture', event);
  await tester.pump();
  await send('updateBackGestureProgress', {...event, 'progress': 0.5});
  await tester.pump();
  await send('commitBackGesture');
  await tester.pumpAndSettle();
}

Future<void> _openSubstance(WidgetTester tester) async {
  await selectTab(tester, 'Substances');
  final mdma = find.widgetWithText(ListTile, 'MDMA');
  await tester.scrollUntilVisible(
    mdma,
    100,
    scrollable: find
        .descendant(
          of: find.byType(SubstancesScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tester.tap(mdma);
  await tester.pumpAndSettle();
  expect(find.byType(SubstanceScreen), findsOneWidget);
}

Future<void> _openChecker(WidgetTester tester) async {
  await selectTab(tester, 'Substances');
  await tester.tap(find.byTooltip('Check interactions'));
  await tester.pumpAndSettle();
  expect(find.byType(InteractionCheckerScreen), findsOneWidget);
}

/// The substance whose page is shown (pages below it are offstage).
String _shownSubstance(WidgetTester tester) =>
    tester.widget<SubstanceScreen>(find.byType(SubstanceScreen)).name;

void _expectCatalog(WidgetTester tester, _PlatformBack platform) {
  expect(find.byType(SubstancesScreen), findsOneWidget);
  expect(find.byType(SubstanceScreen), findsNothing);
  expect(find.byType(InteractionCheckerScreen), findsNothing);
  expect(location(tester), '/substances');
  expect(selectedIndex(tester), 1);
  expect(platform.pops, 0, reason: 'the app did not close');
}

void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  group('system Back', () {
    testWidgets('from a substance page returns to the catalog', (tester) async {
      final platform = await _pumpAndroidApp(tester);
      await _openSubstance(tester);

      expect(
        platform.frameworkHandlesBack,
        isTrue,
        reason: 'Android must forward Back to the app, not close it',
      );

      await _pressBack(tester);

      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('from a substance page by predictive back gesture', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await _openSubstance(tester);

      await _swipeBack(tester);

      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('from a substance opened from another one goes back one page', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await _openSubstance(tester);
      // What a substance link on the page does (SubstanceRoute.build).
      unawaited(
        const SubstanceRoute(name: 'Ayahuasca')
            .push<void>(tester.element(find.byType(SubstanceScreen))),
      );
      await tester.pumpAndSettle();
      expect(_shownSubstance(tester), 'Ayahuasca');

      await _pressBack(tester);

      expect(_shownSubstance(tester), 'MDMA');
      expect(platform.frameworkHandlesBack, isTrue);

      await _pressBack(tester);

      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('from the interaction checker returns to the catalog', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await _openChecker(tester);

      expect(platform.frameworkHandlesBack, isTrue);

      await _pressBack(tester);

      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('from the checker by predictive back gesture', (tester) async {
      final platform = await _pumpAndroidApp(tester);
      await _openChecker(tester);

      await _swipeBack(tester);

      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('after switching tabs still reaches the shown tab', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await _openSubstance(tester);
      await selectTab(tester, 'Journal');
      await selectTab(tester, 'Substances');

      expect(find.byType(SubstanceScreen), findsOneWidget);
      expect(platform.frameworkHandlesBack, isTrue);

      await _pressBack(tester);

      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('on the root of another tab goes to Journal first', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await selectTab(tester, 'Substances');

      expect(
        platform.frameworkHandlesBack,
        isTrue,
        reason: 'Android must forward Back to the app, not close it',
      );

      await _pressBack(tester);

      expect(selectedIndex(tester), 0);
      expect(find.byType(JournalScreen), findsOneWidget);
      expect(platform.pops, 0, reason: 'the app did not close');
      expect(platform.frameworkHandlesBack, isFalse);

      await _pressBack(tester);

      expect(platform.pops, 1, reason: 'Back on Journal leaves the app');
    }, variant: android);

    testWidgets('on the root of another tab by predictive back gesture', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await selectTab(tester, 'Settings');

      await _swipeBack(tester);

      expect(selectedIndex(tester), 0);
      expect(find.byType(JournalScreen), findsOneWidget);
      expect(platform.pops, 0, reason: 'the app did not close');
    }, variant: android);

    testWidgets('keeps the stack of the tab it leaves for Journal', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await _openSubstance(tester);

      await _pressBack(tester);
      _expectCatalog(tester, platform);
      await _pressBack(tester);

      expect(selectedIndex(tester), 0);
      expect(platform.pops, 0);

      await _openSubstance(tester);
      await selectTab(tester, 'Stats');
      await _pressBack(tester);

      expect(selectedIndex(tester), 0);
      await selectTab(tester, 'Substances');
      expect(
        find.byType(SubstanceScreen),
        findsOneWidget,
        reason: 'Back from Stats did not clear the Substances tab',
      );
    }, variant: android);

    testWidgets('closes a dialog over a tab root and stays on that tab', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await selectTab(tester, 'Substances');
      showDialog<void>(
        context: tester.element(find.byType(SubstancesScreen)),
        builder: (_) => const AlertDialog(content: Text('a dialog')),
      );
      await tester.pumpAndSettle();
      expect(find.text('a dialog'), findsOneWidget);
      expect(platform.frameworkHandlesBack, isTrue);

      await _pressBack(tester);

      expect(find.text('a dialog'), findsNothing);
      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('closes a bottom sheet over a tab root by predictive back', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      await selectTab(tester, 'Substances');
      showModalBottomSheet<void>(
        context: tester.element(find.byType(SubstancesScreen)),
        builder: (_) => const SizedBox(height: 200, child: Text('a sheet')),
      );
      await tester.pumpAndSettle();
      expect(find.text('a sheet'), findsOneWidget);
      expect(platform.frameworkHandlesBack, isTrue);

      await _swipeBack(tester);

      expect(find.text('a sheet'), findsNothing);
      _expectCatalog(tester, platform);
    }, variant: android);

    testWidgets('from a page inside Journal by predictive back gesture', (
      tester,
    ) async {
      final platform = await _pumpAndroidApp(tester);
      expect(platform.frameworkHandlesBack, isFalse);

      await pushDetail(tester, JournalScreen, 'journal detail');

      expect(
        platform.frameworkHandlesBack,
        isTrue,
        reason: 'Android must forward Back to the app, not close it',
      );

      await _swipeBack(tester);

      expect(find.text('journal detail'), findsNothing);
      expect(find.byType(JournalScreen), findsOneWidget);
      expect(selectedIndex(tester), 0);
      expect(platform.pops, 0, reason: 'the app did not close');
      expect(platform.frameworkHandlesBack, isFalse);
    }, variant: android);

    testWidgets('on the Journal root leaves the app', (tester) async {
      final platform = await _pumpAndroidApp(tester);

      expect(find.byType(JournalScreen), findsOneWidget);
      expect(platform.handlesBack, isNotEmpty);
      expect(platform.frameworkHandlesBack, isFalse);

      await _pressBack(tester);

      expect(platform.pops, 1);
    }, variant: android);
  });
}
