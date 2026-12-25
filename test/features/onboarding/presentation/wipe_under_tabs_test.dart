// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/platform/local_notifications.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';
import 'package:zadrya/features/surfaces/data/surface_store.dart';

import '../../../core/platform/fake_local_notifications.dart';
import '../../../core/platform/fake_lost_pick_data.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../../surfaces/data/fake_surface_store.dart';
import '../real_ports.dart';

/// The wipe from Settings over the real database, with the other tabs open
/// underneath: their reads are paused, not closed, until the next frame
/// removes the tabs (docs/adr/0043-wiping-all-data.md, Amendment 2026-12-24).
void main() {
  setUpAll(initializeTimeZoneDatabase);

  for (final frames in [true, false]) {
    testWidgets(
      frames
          ? 'the wipe completes with the tabs open'
          : 'the wipe completes when the app leaves the screen right after it '
                'was confirmed, so that no frame removes the tabs',
      timeout: const Timeout(Duration(minutes: 1)),
      (tester) async {
        final real = RealPorts();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              initializationPortsProvider.overrideWithValue(real.ports),
              lostPickDataProvider.overrideWithValue(FakeLostPickData()),
              localNotificationsProvider.overrideWithValue(
                FakeLocalNotifications(),
              ),
              activeDatasetProvider.overrideWith((ref) async => screenDataset),
              liveDisplayPortProvider.overrideWithValue(const NoLiveDisplay()),
              surfaceStoreProvider.overrideWithValue(
                FakeSurfaceStore()..presence = WidgetPresence.none,
              ),
            ],
            child: const ZadryaApp(),
          ),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ZadryaApp)),
        );

        /// Lets the database and the files work, then shows a frame.
        Future<void> spin([int times = 15]) async {
          for (var n = 0; n < times; n++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 2)),
            );
            await tester.pump(const Duration(milliseconds: 50));
          }
        }

        await spin();
        final launch = container.read(launchControllerProvider.notifier);
        await tester.runAsync(launch.confirmWelcome);
        await tester.runAsync(launch.startFresh);
        await spin();
        final tabs = find.byType(NavigationDestination);
        expect(tabs, findsNWidgets(5));
        for (var n = 1; n < 5; n++) {
          await tester.tap(tabs.at(n));
          await spin();
        }

        WipeOutcome? outcome;
        await tester.runAsync(() async {
          final wipe = launch.wipeAllData().then((o) => outcome = o);
          if (!frames) await wipe;
        });
        for (var n = 0; n < 100 && outcome == null; n++) {
          await spin(1);
        }
        expect(outcome, const WipeCompleted());
        expect(real.store.storedKey, isNull);
        expect(real.dirs.databaseFile.existsSync(), isFalse);

        await spin();
        expect(container.read(launchControllerProvider), isA<LaunchWelcome>());
        await tester.pumpWidget(const SizedBox());
        await spin(3);
        await tester.runAsync(real.dispose);
      },
    );
  }
}
