// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';

import '../fake_export.dart';
import '../fake_share_sheet.dart';

/// Leaving an export screen abandons its export at once, not when the exit
/// animation ends (ADR 0045, "While the export runs"). So no test here
/// settles the animation before it looks. The back swipe of iOS is in
/// export_leave_ios_test.dart.
void main() {
  final ways = <String, Future<void> Function(WidgetTester, Type)>{
    'Back': (tester, _) => tester.binding.handlePopRoute(),
    'a pop by the router': (tester, screen) async =>
        GoRouter.of(tester.element(find.byType(screen))).pop(),
  };
  final screens = <Type, Future<void> Function(WidgetTester)>{
    ExportScreen: startPlainExport,
    ExportPasswordScreen: startEncryptedExport,
  };

  for (final MapEntry(key: screen, value: start) in screens.entries) {
    for (final MapEntry(key: way, value: leave) in ways.entries) {
      testWidgets('$screen: $way abandons the export at once', (tester) async {
        final service = FakeExportService();
        await openExport(tester, service: service, secure: FakeSecureScreen());
        await start(tester);
        expect(service.cancellations.single.isCancelled, isFalse);

        await leave(tester, screen);
        await tester.pump();
        expect(find.byType(screen), findsOneWidget, reason: 'still leaving');
        expect(service.cancellations.single.isCancelled, isTrue);
        await tester.pumpAndSettle();
        expect(find.byType(screen), findsNothing);
      });
    }

    // A wipe closes the tabs with every route in them: no route is popped.
    testWidgets('$screen: the end of the whole tree abandons the export', (
      tester,
    ) async {
      final service = FakeExportService();
      await openExport(tester, service: service, secure: FakeSecureScreen());
      await start(tester);
      expect(service.cancellations.single.isCancelled, isFalse);

      await tester.pumpWidget(const SizedBox());
      expect(find.byType(screen), findsNothing);
      expect(service.cancellations.single.isCancelled, isTrue);
    });

    testWidgets('$screen: a share that ends while leaving pops nothing else', (
      tester,
    ) async {
      final service = FakeExportService();
      await openExport(tester, service: service, secure: FakeSecureScreen());
      await start(tester);
      service.onStage!(ExportStage.sharing);
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pump();
      service.finish(const ExportShared());
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(screen), findsOneWidget, reason: 'still leaving');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(screen), findsNothing);
      // One page back from each: Settings, or the choice of file.
      expect(
        find.byType(screen == ExportScreen ? NavigationBar : ExportScreen),
        findsOneWidget,
      );
    });
  }

  group('with the real service', () {
    late Directory root;
    late FakeShareSheet sheet;
    late _Recording service;

    setUp(() {
      root = Directory.systemTemp.createTempSync('export_leave_test');
      sheet = FakeShareSheet();
      final schema = File('docs/export/zadrya-export-v1.schema.json')
          .readAsBytesSync();
      service = _Recording(
        ExportService(
          journal: () async => ExportDocument(
            exportedAt: DateTime.utc(2026, 12, 16),
            appVersion: '0.1.0',
            datasetVersion: '1.2.3',
          ),
          schema: () async => schema,
          staging: ExportStaging(roots: () async => [root]),
          share: sheet,
          clock: FixedClock(DateTime(2026, 12, 16)),
          work: WorkInFlight(),
        ),
      );
    });
    tearDown(() => root.deleteSync(recursive: true));

    /// Lets the export end without moving the animations on: files and
    /// isolates need real time, and what follows them a pump.
    Future<void> end(WidgetTester tester) async {
      for (var i = 0; i < 500 && service.result == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
    }

    for (final MapEntry(key: screen, value: start) in screens.entries) {
      testWidgets('$screen: shares when nobody leaves', (tester) async {
        await openExport(tester, service: service, secure: FakeSecureScreen());
        await start(tester);
        await end(tester);
        expect(service.result, isA<ExportShared>());
        expect(sheet.shared, hasLength(1));
        await tester.pumpAndSettle();
      });

      testWidgets('$screen: Back opens no share sheet', (tester) async {
        await openExport(tester, service: service, secure: FakeSecureScreen());
        await start(tester);
        await tester.binding.handlePopRoute();
        await tester.pump();
        await end(tester);
        expect(find.byType(screen), findsOneWidget, reason: 'still leaving');
        expect(service.result, isA<ExportCancelled>());
        expect(sheet.shared, isEmpty);
        await tester.pumpAndSettle();
      });
    }
  });
}

/// The real service, with how its export ended.
final class _Recording implements ExportService {
  new(this._service);

  final ExportService _service;

  /// How the last export ended, once it did.
  ExportResult? result;

  @override
  Future<ExportResult> export(
    ExportRequest request, {
    required ExportCancellation cancellation,
    void Function(ExportStage stage)? onStage,
  }) async => result = await _service.export(
    request,
    cancellation: cancellation,
    onStage: onStage,
  );

  @override
  Future<void> stop() => _service.stop();
}
