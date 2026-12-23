// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/onboarding_import_on_tabs.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';

import '../../journal/data/journal_test_support.dart';
import '../../onboarding/fake_initialization_ports.dart';
import '../../settings/settings_test_support.dart';
import '../fake_export.dart';
import '../fake_import_file_picker.dart';
import '../fake_import_flow.dart';
import '../merge_cases.dart';
import '../real_import.dart';

/// UC-01 with an import, from the welcome screen to the journal, over the real
/// flow, reader, cipher and writer (ADR 0051). The launch runs over fake ports;
/// application/onboarding_import_test.dart has the real ones.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  late AppDatabase db;
  late Directory scratch;
  late FakeImportFilePicker picker;
  late FakeSecureScreen secure;
  late FakeDevice device;

  setUp(() {
    db = openTestDatabase();
    scratch = Directory.systemTemp.createTempSync('onboarding_import_test');
    picker = FakeImportFilePicker(scratch);
    secure = FakeSecureScreen();
    device = FakeDevice();
  });
  tearDown(() async {
    await db.close();
    scratch.deleteSync(recursive: true);
  });

  /// Goes through the first launch up to the picked file.
  Future<void> pick(WidgetTester tester) async {
    await pumpAppWithDatabase(
      tester,
      db: db,
      ports: FakeInitializationPorts(device),
      overrides: realImportOverrides(
        db: db,
        picker: picker,
        scratch: scratch,
        secure: secure,
      ),
    );
    for (final label in [
      'I am 18 or older',
      'Continue',
      'Import a journal',
      'Choose a file',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      if (label != 'Choose a file') await tester.pumpAndSettle();
    }
  }

  Future<int> experiences(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.experiences).get()))!.length;

  Future<void> expectSummaryOnce(WidgetTester tester) async {
    await pumpUntil(tester, find.byType(OnboardingImportSummaryScreen));
    expect(find.text('The file is in your journal'), findsOneWidget);
    expect(
      find.textContaining('Settings are not imported', skipOffstage: false),
      findsOneWidget,
    );
    expect(device.onboardingDone, isTrue);
    final done = find.text('Done');
    await tester.ensureVisible(done);
    await tester.pumpAndSettle();
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingImportSummaryScreen), findsNothing);
    expect(find.byType(JournalScreen), findsOneWidget);
  }

  appTest('an encrypted file of Zadrya', (tester) async {
    const password = 'correct horse battery';
    picker.file = await tester.runAsync(
      () => ZadryaContainer(run: runHere).seal(
        Uint8List.fromList(exportDocumentBytes(mergeDocument(fileJournal))),
        password,
      ),
    );
    await pick(tester);
    await pumpUntil(tester, find.byType(ImportPasswordScreen));
    expect(secure.users, 1);
    expect(picker.copies, isEmpty, reason: 'read, so deleted');
    await tester.enterText(find.byType(TextField), password);
    await tester.pump();
    await tester.tap(find.text('Open the file'));
    await tester.pump();
    expect(secure.users, 1, reason: 'also while the password is tried');
    await pumpUntil(tester, find.text('What the import would do'));
    expect(secure.users, 0);
    expect(await experiences(tester), 0, reason: 'only a preview');
    expect(device.onboardingDone, isFalse);

    await tapBelow(tester, find.text('Import now'));
    await expectSummaryOnce(tester);
    expect(await experiences(tester), 2);
  });

  appTest('a file of PsychonautWiki Journal', (tester) async {
    picker.file = File('test/fixtures/backup/pwj/custom-units.json')
        .readAsBytesSync();
    await pick(tester);
    await pumpUntil(tester, find.text('What the import would do'));
    await tapBelow(tester, find.text('Import now'));
    await expectSummaryOnce(tester);
    expect(await experiences(tester), greaterThan(0));
  });
}
