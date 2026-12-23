// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/navigation/app_shell.dart';
import 'package:zadrya/navigation/routes.dart';

import '../features/journal/data/journal_test_support.dart';
import '../features/settings/settings_test_support.dart';
import 'app_shell_test.dart' show selectedIndex;

/// Addresses the engine takes from an intent or an opened URL
/// (docs/adr/0056-deep-links.md, "One way in").
void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  appTest('an address pushed by the platform goes nowhere', (tester) async {
    await pumpAppWithDatabase(tester, db: db);
    const LogIngestionRoute().go(tester.element(find.byType(AppShell)));
    await tester.pumpAndSettle();

    for (final address in [
      '/settings',
      'zadrya://app/journal',
      'log-ingestion',
    ]) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.navigation.name,
        SystemChannels.navigation.codec.encodeMethodCall(
          MethodCall('pushRouteInformation', {'location': address}),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();

      expect(find.byType(LogIngestionScreen), findsOneWidget, reason: address);
      expect(selectedIndex(tester), 0, reason: address);
    }
  });
}
