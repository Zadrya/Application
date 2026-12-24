// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../pump_app.dart';
import '../fake_initialization_ports.dart';

/// The screen of a storage failure (docs/adr/0061-unreadable-database.md, "The
/// screen"): the retry comes before everything else that can be done, and
/// giving the journal up last, whatever the app believes about the journal.
void main() {
  Future<void> tapVisible(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  const failed = StorageFailed('x');
  final states =
      <
        (
          String,
          FakeInitializationPorts Function(),
          List<String> Function(AppLocalizations),
        )
      >[
        (
          'a start with a journal',
          () => FakeInitializationPorts(
            FakeDevice.onboarded(),
            failures: {PortOp.openDatabase: failed},
          ),
          (l10n) => [l10n.setupStorageUpdate, l10n.setupStorageGiveUp],
        ),
        (
          'a start that cannot tell whether a wipe is pending',
          () => FakeInitializationPorts(
            FakeDevice.onboarded(),
            failures: {PortOp.isWipePending: failed},
          ),
          (l10n) => [l10n.setupStorageUpdate, l10n.setupStorageGiveUp],
        ),
        (
          'a first launch',
          () => FakeInitializationPorts(
            FakeDevice(),
            failures: {PortOp.openDatabase: failed},
          ),
          (l10n) => [l10n.setupStorageUpdate, l10n.setupStorageGiveUp],
        ),
        (
          'an unfinished wipe',
          () => FakeInitializationPorts(
            FakeDevice(
              hasDatabase: true,
              onboardingDone: true,
              wipePending: true,
            ),
            failures: {PortOp.deletePrivateFiles: failed},
          ),
          (l10n) => [l10n.setupStorageUpdate, l10n.setupStorageWipeLeft],
        ),
      ];

  testWidgets('an import that failed after its commit, then one that wrote '
      'nothing: the warning shows', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final device = FakeDevice();
    final ports = FakeInitializationPorts(
      device,
      failuresAfter: {PortOp.commitImport: failed},
    );
    await pumpApp(tester, ports: ports);
    await tapVisible(tester, l10n.ageConfirmation);
    await tapVisible(tester, l10n.welcomeContinue);
    final controller = ProviderScope.containerOf(
      tester.element(find.byType(ChoiceScreen)),
    ).read(launchControllerProvider.notifier);
    await expectLater(
      controller.finishWithImport(ports.importJournal),
      throwsA(isA<StorageFailed>()),
    );
    expect(device.imported, isTrue);
    await controller.finishWithImport((_) async => false);
    ports.failures[PortOp.clearOnboardingPending] = failed;
    await controller.startFresh();
    await tester.pumpAndSettle();

    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.text(l10n.setupStorageGiveUp), findsOneWidget);
  });

  for (final (name, ports, after) in states) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets('$name: the retry, then the rest '
            '(${locale.languageCode}, ${(textScale * 100).round()} %)', (
          tester,
        ) async {
          // Tall enough for everything: what is off screen has no semantics.
          tester.view
            ..physicalSize = const Size(320, 3000)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final handle = tester.ensureSemantics();
          final l10n = await AppLocalizations.delegate.load(locale);
          await pumpApp(
            tester,
            locale: locale,
            textScale: textScale,
            ports: ports(),
          );
          if (name == 'a first launch') {
            await tapVisible(tester, l10n.ageConfirmation);
            await tapVisible(tester, l10n.welcomeContinue);
          }
          expect(find.byType(SetupScreen), findsOneWidget);

          final order = [
            l10n.setupFailureStorage,
            l10n.setupRetry,
            ...after(l10n),
          ];
          for (var i = 1; i < order.length; i++) {
            expect(
              tester.getTopLeft(find.text(order[i])).dy,
              greaterThan(tester.getBottomLeft(find.text(order[i - 1])).dy),
              reason: order[i],
            );
          }
          for (final text in [
            l10n.setupStorageUpdate,
            l10n.setupStorageGiveUp,
            l10n.setupStorageWipeLeft,
          ]) {
            expect(
              find.text(text),
              order.contains(text) ? findsOneWidget : findsNothing,
            );
          }

          final read = [
            for (final node
                in tester.semantics.simulatedAccessibilityTraversal())
              node.label,
          ];
          expect(read.sublist(read.length - order.length), order);
          expect(
            tester.getSemantics(find.text(l10n.setupFailureStorage)),
            isSemantics(isLiveRegion: true),
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          expect(tester.takeException(), isNull);
          handle.dispose();
        });
      }
    }
  }
}
