// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_run.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';

import '../fake_export.dart';

/// Settings > Export: the choice of file and the warning before a plain one
/// (UC-11, ADR 0045).
void main() {
  late FakeExportService service;
  late FakeSecureScreen secure;

  setUp(() {
    service = FakeExportService();
    secure = FakeSecureScreen();
  });

  Future<void> open(WidgetTester tester) =>
      openExport(tester, service: service, secure: secure);

  final understand = find.text('I understand that anyone can read this file');
  final confirm = find.widgetWithText(TextButton, 'Export unencrypted');

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openWarning(WidgetTester tester) =>
      tap(tester, find.text('Export without encryption'));

  /// Starts a plain export through the warning, without settling on the
  /// progress indicator.
  Future<void> startPlain(WidgetTester tester) async {
    await openWarning(tester);
    await tap(tester, understand);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the encrypted export is the main one', (tester) async {
    await open(tester);
    expect(
      find.widgetWithText(FilledButton, 'Export encrypted'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Export without encryption'),
      findsOneWidget,
    );
    expect(secure.users, 0);

    await openExportPassword(tester);
    expect(service.requests, isEmpty);
  });

  testWidgets('the plain export needs the box, checked every time', (
    tester,
  ) async {
    await open(tester);
    for (var i = 0; i < 2; i++) {
      await openWarning(tester);
      expect(find.textContaining('can read your whole journal:'), findsOne);
      expect(tester.widget<TextButton>(confirm).onPressed, isNull);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      await tap(tester, understand);
      expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pump();
      expect(service.requests, hasLength(i + 1));
      expect(service.requests.last, isA<PlainExport>());
      service.finish(const ExportShared());
      await tester.pumpAndSettle();
      expect(find.textContaining('Check that it arrived'), findsOneWidget);
    }
  });

  testWidgets('"Encrypt instead" goes to the password screen', (tester) async {
    await open(tester);
    await openWarning(tester);
    await tap(tester, find.widgetWithText(FilledButton, 'Encrypt instead'));
    expect(find.byType(ExportPasswordScreen), findsOneWidget);
    expect(service.requests, isEmpty);
  });

  testWidgets('leaving the warning exports nothing', (tester) async {
    await open(tester);
    await openWarning(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(ExportScreen), findsOneWidget);
    expect(service.requests, isEmpty);
  });

  testWidgets('Cancel abandons the export and returns to the choice', (
    tester,
  ) async {
    await open(tester);
    await startPlain(tester);
    expect(find.text('Reading your journal…'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(service.cancellations.single.isCancelled, isTrue);
    expect(find.text('Export cancelled. No file was shared.'), findsOneWidget);
    expect(find.text('Encrypted file'), findsOneWidget);

    // The abandoned export says nothing when it ends.
    service.finish(ExportFailed(ExportProblem.unexpected));
    await tester.pumpAndSettle();
    expect(find.byType(ExportFailureView), findsNothing);
  });

  testWidgets('Back abandons the export and leaves', (tester) async {
    await open(tester);
    await startPlain(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ExportScreen), findsNothing);
    expect(service.cancellations.single.isCancelled, isTrue);
    service.finish(const ExportCancelled());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Cancel pressed as the share sheet opens does nothing', (
    tester,
  ) async {
    await open(tester);
    await startPlain(tester);
    // The button is still on screen: no frame came in between.
    service.onStage!(ExportStage.sharing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pump();
    expect(service.cancellations.single.isCancelled, isFalse);
    expect(find.textContaining('No file was shared'), findsNothing);
    expect(find.text('Choose where to send the file.'), findsOneWidget);

    service.finish(const ExportShared());
    await tester.pumpAndSettle();
    expect(find.textContaining('Check that it arrived'), findsOneWidget);
  });

  testWidgets('no Cancel once the share sheet is open', (tester) async {
    await open(tester);
    await startPlain(tester);
    service.onStage!(ExportStage.sharing);
    await tester.pump();
    expect(find.text('Choose where to send the file.'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    service.finish(const ExportNotShared());
    await tester.pumpAndSettle();
    expect(find.textContaining('was not shared'), findsOneWidget);
  });

  for (final (problem, text) in [
    (ExportProblem.invalidDocument, 'do not fit together'),
    (ExportProblem.journalUnavailable, 'journal could not be read'),
    (ExportProblem.tooLarge, 'An encrypted export is compressed'),
    (ExportProblem.diskFull, 'not enough free space'),
    (ExportProblem.fileFailed, 'temporary file could not be written'),
    (ExportProblem.shareFailed, 'share sheet could not be opened'),
    (ExportProblem.unexpected, 'Something went wrong'),
  ]) {
    testWidgets('a failure is said in words: ${problem.name}', (tester) async {
      await open(tester);
      await startPlain(tester);
      service.finish(ExportFailed(problem));
      await tester.pumpAndSettle();
      expect(find.text('The export was not made'), findsOneWidget);
      expect(find.textContaining(text), findsOneWidget);
      expect(find.text('Encrypted file'), findsOneWidget);
    });
  }

  testWidgets('rows that cannot be read are counted by table', (tester) async {
    await open(tester);
    await startPlain(tester);
    service.finish(
      ExportFailed(
        ExportProblem.unreadableRows,
        unreadableRows: const {
          'experience': 1,
          'ingestion': 2,
          'shulgin_rating': 3,
          'timed_note': 4,
          'custom_substance': 5,
          'custom_unit': 6,
          'substance_color': 7,
          'reminder': 8,
          'another': 9,
        },
      ),
    );
    await tester.pumpAndSettle();
    for (final line in [
      '1 experience',
      '2 ingestions',
      '3 ratings',
      '4 timed notes',
      '5 custom substances',
      '6 custom units',
      '7 substance colors',
      '8 reminders',
      '9 other rows',
    ]) {
      expect(find.text(line), findsOneWidget);
    }
    // Never a partial export (ADR 0040, "No partial export").
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });
}
