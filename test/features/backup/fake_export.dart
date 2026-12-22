// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';

import '../../pump_app.dart';

/// An export service that records each request and ends when the test says.
final class FakeExportService implements ExportService {
  /// The requests so far.
  final List<ExportRequest> requests = [];

  /// The cancellation of each request.
  final List<ExportCancellation> cancellations = [];

  /// The stage callback of the last request.
  void Function(ExportStage stage)? onStage;

  final List<Completer<ExportResult>> _pending = [];

  /// Ends the last request with [result].
  void finish(ExportResult result) => _pending.last.complete(result);

  @override
  Future<ExportResult> export(
    ExportRequest request, {
    required ExportCancellation cancellation,
    void Function(ExportStage stage)? onStage,
  }) {
    requests.add(request);
    cancellations.add(cancellation);
    this.onStage = onStage;
    _pending.add(Completer());
    return _pending.last.future;
  }

  /// Cancels every request. The test still ends each one with [finish].
  @override
  Future<void> stop() async {
    for (final cancellation in cancellations) {
      cancellation.cancel();
    }
  }
}

/// Counts who protects the screen; [failure] makes turning it on fail.
final class FakeSecureScreen implements SecureScreen {
  /// How many scopes hold the protection.
  int users = 0;

  /// Thrown by [enable], if set.
  SecureScreenException? failure;

  @override
  Future<void> enable() async {
    users++;
    if (failure case final failure?) throw failure;
  }

  @override
  Future<void> disable() async => users--;
}

/// The overrides of the export screens over the fakes.
List<Override> exportOverrides(
  ExportService service,
  FakeSecureScreen secure,
) => [
  exportServiceProvider.overrideWithValue(service),
  secureScreenProvider.overrideWithValue(secure),
];

/// Opens Settings > Export in the app.
Future<void> openExport(
  WidgetTester tester, {
  required ExportService service,
  required FakeSecureScreen secure,
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) async {
  await pumpApp(
    tester,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    overrides: exportOverrides(service, secure),
  );
  GoRouter.of(tester.element(find.byType(NavigationBar)))
      .go('/settings/export');
  await tester.pumpAndSettle();
  expect(find.byType(ExportScreen), findsOneWidget);
}

/// From [openExport], opens the password screen.
Future<void> openExportPassword(WidgetTester tester) async {
  final button = find.descendant(
    of: find.byType(ExportScreen),
    matching: find.byType(FilledButton),
  );
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.byType(ExportPasswordScreen), findsOneWidget);
}

/// From [openExport], starts a plain export through its warning and lets the
/// dialog close, without settling on the progress indicator.
Future<void> startPlainExport(WidgetTester tester) async {
  await tester.tap(find.byType(OutlinedButton));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(CheckboxListTile));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'Export unencrypted'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// From [openExport], starts an encrypted export, without settling on the
/// progress indicator.
Future<void> startEncryptedExport(WidgetTester tester) async {
  const password = 'aaaaaaaaaa';
  await openExportPassword(tester);
  await tester.enterText(find.byType(TextField).first, password);
  await tester.enterText(find.byType(TextField).last, password);
  await tester.pumpAndSettle();
  final button = find.descendant(
    of: find.byType(ExportPasswordScreen),
    matching: find.byType(FilledButton),
  );
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}
