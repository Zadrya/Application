// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';

import '../fake_export.dart';

/// The back swipe of iOS abandons the export as Back does (ADR 0045). In a
/// file of its own: the app's themes are made once, so they keep the platform
/// of the first test that ran.
void main() {
  final screens = <Type, Future<void> Function(WidgetTester)>{
    ExportScreen: startPlainExport,
    ExportPasswordScreen: startEncryptedExport,
  };

  for (final MapEntry(key: screen, value: start) in screens.entries) {
    testWidgets('$screen: the back swipe abandons the export at once', (
      tester,
    ) async {
      final service = FakeExportService();
      await openExport(tester, service: service, secure: FakeSecureScreen());
      await start(tester);
      final context = tester.element(find.byType(screen));
      expect(Theme.of(context).platform, TargetPlatform.iOS);
      expect(service.cancellations.single.isCancelled, isFalse);

      await tester.flingFrom(const Offset(5, 300), const Offset(400, 0), 2000);
      await tester.pump();
      expect(find.byType(screen), findsOneWidget, reason: 'still leaving');
      expect(service.cancellations.single.isCancelled, isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }
}
