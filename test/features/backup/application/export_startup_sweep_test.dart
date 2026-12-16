// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';

import '../../../pump_app.dart';

/// The sweep of every start (ADR 0044) never delays or fails it.
void main() {
  testWidgets('the app opens while the sweep is still running', (tester) async {
    var sweeps = 0;
    final never = Completer<List<Directory>>();
    await pumpApp(
      tester,
      overrides: [
        exportStagingProvider.overrideWithValue(
          ExportStaging(
            roots: () {
              sweeps++;
              return never.future;
            },
          ),
        ),
      ],
    );
    expect(sweeps, 1);
    expect(find.byType(JournalScreen), findsOneWidget);
  });

  testWidgets('the app opens when the sweep fails', (tester) async {
    await pumpApp(
      tester,
      overrides: [
        exportStagingProvider.overrideWithValue(
          ExportStaging(roots: () async => throw StateError('no directory')),
        ),
      ],
    );
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
