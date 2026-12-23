// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';

import '../../journal/data/journal_test_support.dart';
import '../../settings/settings_test_support.dart';
import '../fake_import_file_picker.dart';
import '../fake_import_flow.dart';
import '../merge_cases.dart';
import '../real_import.dart';

/// The import screens over the real flow, reader, cipher and writer: an
/// encrypted file, a wrong password, the right one, the preview and the
/// summary (UC-12). Only the system's picker and the isolates are replaced.
void main() {
  setUpAll(initializeTimeZoneDatabase);

  late AppDatabase db;
  late Directory scratch;
  late FakeImportFilePicker picker;

  setUp(() {
    db = openTestDatabase();
    scratch = Directory.systemTemp.createTempSync('import_journey_test');
    picker = FakeImportFilePicker(scratch);
  });
  tearDown(() async {
    await db.close();
    scratch.deleteSync(recursive: true);
  });

  /// Opens Settings > Import and picks the picker's file.
  Future<void> pick(WidgetTester tester) async {
    await pumpAppWithDatabase(
      tester,
      db: db,
      overrides: realImportOverrides(db: db, picker: picker, scratch: scratch),
    );
    GoRouter.of(tester.element(find.byType(NavigationBar)))
        .go('/settings/import');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a file'));
  }

  appTest('an encrypted file, from the picker to the journal', (tester) async {
    const password = 'correct horse battery';
    picker.file = await tester.runAsync(
      () => ZadryaContainer(run: runHere).seal(
        Uint8List.fromList(exportDocumentBytes(mergeDocument(fileJournal))),
        password,
      ),
    );
    Future<int> experiences() async =>
        (await tester.runAsync(() => db.select(db.experiences).get()))!.length;

    await pick(tester);
    await pumpUntil(tester, find.byType(ImportPasswordScreen));
    expect(picker.copies, isEmpty, reason: 'read, so deleted');

    Future<void> submit(String password) async {
      await tester.enterText(find.byType(TextField), password);
      await tester.pump();
      await tester.tap(find.text('Open the file'));
      await tester.pump();
    }

    await submit('correct horse');
    await pumpUntil(tester, find.textContaining('cannot tell which'));
    expect(await experiences(), 0);
    await submit(password);
    await pumpUntil(tester, find.text('What the import would do'));
    expect(find.byType(ImportPasswordScreen), findsNothing);
    expect(await experiences(), 0, reason: 'only a preview');

    await tapBelow(tester, find.text('Import now'));
    await pumpUntil(tester, find.text('The file is in your journal'));
    expect(await experiences(), 2);
    final done = find.text('Done');
    await tester.ensureVisible(done);
    await tester.pumpAndSettle();
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(find.byType(ImportScreen), findsNothing);
  });

  // Such rows can be read, so none of them is counted, but an export refuses
  // them all the same (ADR 0040).
  appTest('a journal whose records do not fit together is replaced without '
      'offering an export that cannot be made', (tester) async {
    final journal = mergeDocument(const {
      'experiences': [
        {
          'id': 'e9',
          'ingestions': [
            {'id': 'i9', 'substance': 's1'},
          ],
        },
      ],
    });
    await tester.runAsync(
      () => db.write(() async {
        final record = journal.experiences.single;
        await db
            .into(db.experiences)
            .insert(experienceToRow(record.experience));
        await db
            .into(db.ingestions)
            .insert(ingestionToRow(record.ingestions.single));
      }),
    );
    picker.file = exportDocumentBytes(mergeDocument(fileJournal));
    await pick(tester);
    await pumpUntil(tester, find.text('Your journal has damaged records'));
    expect(find.text('Records with a problem:'), findsNothing);
    await tester.tap(find.text('See what replacing would do'));
    await pumpUntil(tester, find.text('What the import would do'));

    final word = find.byType(TextField);
    await tester.scrollUntilVisible(
      word,
      100,
      scrollable: find
          .descendant(
            of: find.byType(ImportScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Export first', skipOffstage: false), findsNothing);
    expect(
      find.textContaining(
        'your journal cannot be exported first',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
  });
}
