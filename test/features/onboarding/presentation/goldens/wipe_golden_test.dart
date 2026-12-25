// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/notification_history.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/features/onboarding/presentation/wipe_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../../goldens.dart';
import '../../../../pump_app.dart';
import '../../fake_initialization_ports.dart';

/// The wipe of all data (UC-14): the screen as it opens from Settings, also on
/// Android 11, the
/// typed confirmation as it opens from a lost key, the failure screens that
/// offer it (a lost key, and a database that cannot be read, ADR 0061, before
/// and after a wipe that the last check stopped), and the one of a wipe that
/// did not finish, in English and Spanish, dark and light, at 100 % and 200 %
/// text. Each surface is tall enough for the whole screen.
void main() {
  setUp(() => EditableText.debugDeterministicCursor = true);
  tearDown(() => EditableText.debugDeterministicCursor = false);

  const screens = [
    // name, height at 100 %, height at 200 %
    ('wipe', 1140.0, 3120.0),
    ('wipe_android11', 1300.0, 3760.0),
    ('wipe_typed', 1270.0, 3510.0),
    ('wipe_key_lost', 750.0, 1980.0),
    ('wipe_unreadable', 780.0, 2080.0),
    ('wipe_not_confirmed', 1200.0, 3300.0),
    ('wipe_unfinished', 690.0, 1780.0),
  ];

  for (final (screen, height100, height200) in screens) {
    for (final brightness in Brightness.values) {
      for (final locale in AppLocalizations.supportedLocales) {
        for (final scale in [1.0, 2.0]) {
          final name =
              '${screen}_${brightness.name}_${locale.languageCode}_'
              '${scale == 1 ? '100' : '200'}';
          testWidgets(name, (tester) async {
            setGoldenSurface(
              tester,
              height: scale == 1 ? height100 : height200,
            );
            final l10n = await AppLocalizations.delegate.load(locale);
            final unreadable =
                screen == 'wipe_unreadable' || screen == 'wipe_not_confirmed';
            await pumpApp(
              tester,
              locale: locale,
              brightness: brightness,
              textScale: scale,
              overrides: [
                notificationHistoryStaysProvider.overrideWith(
                  (ref) async => screen == 'wipe_android11',
                ),
              ],
              ports: FakeInitializationPorts(
                FakeDevice(
                  hasKey: unreadable,
                  hasDatabase: true,
                  databaseUnreadable: unreadable,
                  unreadableConfirmed: false,
                  onboardingDone: true,
                  wipePending: screen == 'wipe_unfinished',
                ),
                failures: {
                  PortOp.deletePrivateFiles: const StorageFailed('busy'),
                },
              ),
            );
            final setup = find.byType(SetupScreen);
            final opensWipe = const {
              'wipe',
              'wipe_android11',
              'wipe_typed',
            }.contains(screen);
            if (opensWipe) {
              unawaited(
                openWipeScreen(
                  tester.element(setup),
                  onExport: screen == 'wipe_typed' ? null : () {},
                ),
              );
              await tester.pumpAndSettle();
            }
            if (screen == 'wipe_not_confirmed') {
              await ProviderScope.containerOf(tester.element(setup))
                  .read(launchControllerProvider.notifier)
                  .wipeAllData();
              await tester.pumpAndSettle();
            }
            if (screen == 'wipe_typed') {
              await tester.longPress(find.text(l10n.wipeHoldAction));
              await tester.pumpAndSettle();
              await tester.enterText(
                find.byType(TextField),
                l10n.wipeConfirmationWord,
              );
              await tester.pumpAndSettle();
            }

            expect(tester.takeException(), isNull);
            for (final position
                in tester
                    .stateList<ScrollableState>(find.byType(Scrollable))
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            await expectLater(
              opensWipe ? find.byType(WipeScreen) : setup,
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
