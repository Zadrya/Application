// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the app starts on the Journal tab', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ZadryaApp()));
    await tester.pumpAndSettle();

    expect(find.byType(JournalScreen), findsOneWidget);
  });
}
