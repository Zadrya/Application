// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';

import '../core/platform/fake_local_notifications.dart';
import '../features/onboarding/fake_initialization_ports.dart';
import '../pump_app.dart';

/// From a tapped notification to the place of its link
/// (docs/adr/0055-notification-delivery.md, Taps).
void main() {
  testWidgets('a tap opens its link in a running app, and any other text '
      'nothing', (tester) async {
    final system = FakeLocalNotifications();
    await pumpApp(tester, notifications: system);
    system.onTap!('/settings');
    await tester.pumpAndSettle();
    expect(find.byType(LogIngestionScreen), findsNothing);

    system.onTap!('log-ingestion');
    await tester.pumpAndSettle();
    expect(find.byType(LogIngestionScreen), findsOneWidget);
  });

  testWidgets('a tap that starts the app opens its link', (tester) async {
    await pumpApp(
      tester,
      notifications: FakeLocalNotifications()..launchLink = 'log-ingestion',
    );
    expect(find.byType(LogIngestionScreen), findsOneWidget);
  });

  testWidgets('a tap on one that a wiped journal left opens nothing', (
    tester,
  ) async {
    await pumpApp(
      tester,
      ports: FakeInitializationPorts(FakeDevice()),
      notifications: FakeLocalNotifications()..launchLink = 'log-ingestion',
    );
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(LogIngestionScreen), findsNothing);
  });

  testWidgets('the app starts when the system tells nothing', (tester) async {
    await pumpApp(
      tester,
      notifications: FakeLocalNotifications()..failing.add('listenForTaps'),
    );
    expect(find.byType(LogIngestionScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
