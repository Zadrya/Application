// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';
import 'package:zadrya/features/backup/data/import_writer.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';

import 'fake_export.dart';
import 'fake_import_file_picker.dart';

/// Runs [work] in this isolate, where a widget test can wait for it.
Future<R> runHere<R>(FutureOr<R> Function() work) async => await work();

/// The real flow, reader, cipher and writer over [db], without isolates; only
/// the system's [picker] is replaced. [scratch] is the temporary directory.
List<Override> realImportOverrides({
  required AppDatabase db,
  required FakeImportFilePicker picker,
  required Directory scratch,
  FakeSecureScreen? secure,
}) => [
  importFilePickerProvider.overrideWithValue(picker),
  secureScreenProvider.overrideWithValue(secure ?? FakeSecureScreen()),
  exportStagingProvider.overrideWithValue(
    ExportStaging(roots: () async => [scratch]),
  ),
  importReaderFactoryProvider.overrideWithValue(
    () async => ImportReader(
      schema: JsonSchema.fromJson(
        parseStrictJson(
          File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
        ),
      ),
      container: ZadryaContainer(run: runHere),
      run: runHere,
    ),
  ),
  importWriterFactoryProvider.overrideWithValue(
    () => ImportWriter(db, run: runHere),
  ),
  onboardingImportWriterFactoryProvider.overrideWithValue(
    () => ImportWriter(db, run: runHere),
  ),
];

/// Lets real work go on until [finder] finds something.
Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 600 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
  await tester.pumpAndSettle();
}

/// Scrolls the import down to [finder] and taps it.
Future<void> tapBelow(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ImportScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
}
