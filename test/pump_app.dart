// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/platform/app_icon.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

import 'core/platform/fake_app_icon_switcher.dart';
import 'core/platform/fake_local_notifications.dart';
import 'core/platform/fake_lost_pick_data.dart';
import 'features/onboarding/fake_initialization_ports.dart';
import 'features/substances/presentation/screen_dataset.dart';
import 'features/surfaces/data/fake_surface_store.dart';

/// Pumps the whole app in a fresh ProviderScope, with the system language,
/// brightness and text scale given, and restores the defaults after the test.
///
/// The app starts on [ports] (a [FakeInitializationPorts]), by default over a
/// device whose onboarding is complete, so it opens on the tabs. Pass a
/// fresh [FakeDevice] to go through the first launch.
///
/// The picker keeps [lostPick] about a lost pick, nothing by default, and the
/// system keeps [notifications], and shows [appIcon], by default the main one.
/// No widget is installed, and [liveDisplay] is by default none at all, so
/// that no test reaches the real one.
///
/// The substance screens read [dataset], by default the small
/// [screenDataset], so that tests never wait on the bundled asset, or what
/// [readDataset] returns at each read, for a test that replaces it;
/// [overrides] are added after these, and [observers] watch the providers.
Future<void> pumpApp(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  FakeInitializationPorts? ports,
  FakeLostPickData? lostPick,
  FakeLocalNotifications? notifications,
  FakeAppIconSwitcher? appIcon,
  LiveDisplayPort liveDisplay = const NoLiveDisplay(),
  bool settle = true,
  SubstanceDataset? dataset,
  SubstanceDataset Function()? readDataset,
  List<Override> overrides = const [],
  List<ProviderObserver> observers = const [],
}) async {
  final dispatcher = tester.platformDispatcher
    ..localesTestValue = [locale]
    ..platformBrightnessTestValue = brightness
    ..textScaleFactorTestValue = textScale;
  addTearDown(dispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      observers: observers,
      overrides: [
        initializationPortsProvider.overrideWithValue(
          ports ?? FakeInitializationPorts(FakeDevice.onboarded()),
        ),
        lostPickDataProvider.overrideWithValue(lostPick ?? FakeLostPickData()),
        localNotificationsProvider.overrideWithValue(
          notifications ?? FakeLocalNotifications(),
        ),
        surfaceStoreProvider.overrideWithValue(
          FakeSurfaceStore()..presence = WidgetPresence.none,
        ),
        liveDisplayPortProvider.overrideWithValue(liveDisplay),
        appIconSwitcherProvider.overrideWithValue(
          appIcon ?? FakeAppIconSwitcher(),
        ),
        activeDatasetProvider.overrideWith(
          (ref) async => readDataset?.call() ?? dataset ?? screenDataset,
        ),
        ...overrides,
      ],
      child: const ZadryaApp(),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}
