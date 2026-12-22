// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';

import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import '../fake_export.dart';
import '../fake_import_flow.dart';

/// The back swipe of iOS cancels the import as Back does (ADR 0050, "The
/// screens"). In a file of its own: the app's themes are made once, so they
/// keep the platform of the first test that ran.
void main() {
  late AppDatabase db;
  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  for (final (screen, state) in <(Type, ImportFlowState)>[
    (ImportScreen, const ImportFlowReading()),
    (ImportPasswordScreen, const ImportFlowPassword(attemptsLeft: 3)),
  ]) {
    testWidgets('$screen: the back swipe cancels the import at once', (
      tester,
    ) async {
      final flow = FakeImportFlow();
      await openImport(tester, db: db, flow: flow, secure: FakeSecureScreen());
      flow.show(state);
      await passTransition(tester);
      expect(
        Theme.of(tester.element(find.byType(screen))).platform,
        TargetPlatform.iOS,
      );
      expect(flow.cancels, 0);

      await tester.flingFrom(const Offset(5, 300), const Offset(400, 0), 2000);
      await tester.pump();
      expect(find.byType(screen), findsOneWidget, reason: 'still leaving');
      expect(flow.cancels, 1);
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsNothing);
      expect(flow.cancels, 1);
      await unmountApp(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }
}
