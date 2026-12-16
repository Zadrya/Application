// SPDX-License-Identifier: GPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

import '../../../../goldens.dart';
import '../../fake_export.dart';

/// The export screens (UC-11, ADR 0045) in English and Spanish, dark and
/// light, at 100 % and 200 % text: the choice of file, the warning before a
/// plain one, the password screen empty and with a weak password whose
/// confirmation differs, and a refusal with its counts. Each surface is tall
/// enough for the whole screen.
void main() {
  const screens = [
    // name, height at 100 %, height at 200 %
    ('export', 760.0, 1500.0),
    ('export_warning', 900.0, 1900.0),
    ('export_password', 800.0, 1600.0),
    ('export_password_errors', 900.0, 1800.0),
    ('export_rows', 900.0, 2100.0),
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
            // The image holds the root navigator, under the debug banner.
            WidgetsApp.debugAllowBannerOverride = false;
            addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
            final service = FakeExportService();
            await openExport(
              tester,
              service: service,
              secure: FakeSecureScreen(),
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            final l10n = lookupAppLocalizations(locale);
            if (screen == 'export_warning' || screen == 'export_rows') {
              await tester.tap(find.byType(OutlinedButton));
              await tester.pumpAndSettle();
            }
            if (screen == 'export_rows') {
              await tester.tap(find.byType(CheckboxListTile));
              await tester.pumpAndSettle();
              await tester.tap(find.byType(TextButton));
              await tester.pump();
              service.finish(
                ExportFailed(
                  ExportProblem.unreadableRows,
                  unreadableRows: const {'ingestion': 2, 'timed_note': 1},
                ),
              );
              await tester.pumpAndSettle();
            }
            if (screen.startsWith('export_password')) {
              await openExportPassword(tester);
            }
            if (screen == 'export_password_errors') {
              await tester.enterText(
                find.byType(TextField).first,
                'password12',
              );
              await tester.enterText(find.byType(TextField).last, 'password13');
              await tester.tap(
                find.descendant(
                  of: find.byType(ExportPasswordScreen),
                  matching: find.byType(FilledButton),
                ),
              );
              // No blinking cursor in the image.
              FocusManager.instance.primaryFocus?.unfocus();
              await tester.pumpAndSettle();
              expect(find.text(l10n.exportPasswordMismatch), findsOneWidget);
            }

            expect(tester.takeException(), isNull);
            for (final position
                in tester
                    .stateList<ScrollableState>(
                      find.byType(Scrollable).hitTestable(),
                    )
                    .map((s) => s.position)
                    .where((p) => p.axis == Axis.vertical)) {
              expect(
                position.maxScrollExtent,
                0,
                reason: 'the surface shows the whole screen',
              );
            }
            // The dialog and the password screen are over the tabs.
            await expectLater(
              find.byType(Navigator).first,
              matchesGoldenFile('$name.png'),
            );
          });
        }
      }
    }
  }
}
