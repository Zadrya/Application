// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/secure_screen.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/presentation/export_password_screen.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';

import '../fake_export.dart';

/// The export password screen (UC-11; ADR 0039, 0045 and 0047).
void main() {
  const password = 'aaaaaaaaaa'; // The minimum, and weak: it still exports.
  late FakeExportService service;
  late FakeSecureScreen secure;

  setUp(() {
    service = FakeExportService();
    secure = FakeSecureScreen();
  });

  Future<void> open(WidgetTester tester) async {
    await openExport(tester, service: service, secure: secure);
    await openExportPassword(tester);
  }

  final fields = find.byType(TextField);
  TextField field(WidgetTester tester, int index) =>
      tester.widget<TextField>(fields.at(index));

  Future<void> type(
    WidgetTester tester,
    String password,
    String confirmation,
  ) async {
    await tester.enterText(fields.at(0), password);
    await tester.enterText(fields.at(1), confirmation);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester) async {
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

  testWidgets('exports with the password typed, then closes', (tester) async {
    await open(tester);
    await type(tester, password, password);
    await press(tester);

    expect((service.requests.single as EncryptedExport).password, password);
    service.onStage!(ExportStage.encrypting);
    await tester.pump();
    expect(find.textContaining('Encrypting the file'), findsOneWidget);
    expect(secure.users, 1, reason: 'protected while it runs');

    service.finish(const ExportShared());
    await tester.pumpAndSettle();
    expect(find.byType(ExportPasswordScreen), findsNothing);
    expect(find.byType(ExportScreen), findsOneWidget);
    expect(find.textContaining('Check that it arrived'), findsOneWidget);
    expect(secure.users, 0);
  });

  testWidgets('a short password blocks, counted in characters', (tester) async {
    await open(tester);
    await type(tester, 'aaaaaaaaa', 'aaaaaaaaa');
    expect(find.text('Strength: too short'), findsOneWidget);
    expect(find.text('Use at least 10 characters.'), findsNothing);
    await press(tester);
    expect(find.text('Use at least 10 characters.'), findsOneWidget);
    expect(service.requests, isEmpty);
  });

  testWidgets('a confirmation that differs blocks', (tester) async {
    const mismatch = 'The two passwords are not the same.';
    await open(tester);
    await type(tester, password, 'aaa');
    expect(find.text(mismatch), findsNothing, reason: 'still typing');
    await type(tester, password, 'aab');
    expect(find.text(mismatch), findsOneWidget);
    await type(tester, password, 'aaa');
    await press(tester);
    expect(find.text(mismatch), findsOneWidget);
    await type(tester, password, 'Aaaaaaaaaa');
    await press(tester);
    expect(service.requests, isEmpty);

    await type(tester, password, password);
    expect(find.text(mismatch), findsNothing);
  });

  testWidgets('the strength is said in words and announced', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.textContaining('Strength:'), findsNothing);
    for (final (text, level) in [
      ('short', 'too short'),
      ('password12', 'weak'),
      ('741852963Ab!', 'fair'),
      (r'kT4$vN8!pL', 'strong'),
      (r'kT4$vN8!pL2@rB6^', 'very strong'),
    ]) {
      await tester.enterText(fields.at(0), text);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Strength: $level')),
        matchesSemantics(label: 'Strength: $level', isLiveRegion: true),
      );
    }
    semantics.dispose();
  });

  testWidgets('says that the password cannot be recovered', (tester) async {
    await open(tester);
    expect(find.textContaining('cannot be recovered'), findsOneWidget);
    expect(find.textContaining('exactly the same way'), findsOneWidget);
  });

  testWidgets('hidden by default, shown on request, never learned', (
    tester,
  ) async {
    await open(tester);
    for (final visible in [false, true]) {
      for (final i in [0, 1]) {
        final f = field(tester, i);
        expect(f.obscureText, !visible);
        expect(f.autocorrect, isFalse);
        expect(f.enableSuggestions, isFalse);
        expect(f.enableIMEPersonalizedLearning, isFalse);
        expect(f.smartDashesType, SmartDashesType.disabled);
        expect(f.smartQuotesType, SmartQuotesType.disabled);
        expect(f.autofillHints, isNull);
      }
      final toggle = find.text('Show password');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a failure keeps the password for another try', (tester) async {
    await open(tester);
    await type(tester, password, password);
    await press(tester);
    service.finish(ExportFailed(ExportProblem.tooLarge));
    await tester.pumpAndSettle();
    expect(find.text('The export was not made'), findsOneWidget);
    expect(find.textContaining('An encrypted export'), findsNothing);
    expect(field(tester, 0).controller!.text, password);

    await press(tester);
    expect(service.requests, hasLength(2));
    service.finish(const ExportUnconfirmed());
    await tester.pumpAndSettle();
    expect(find.textContaining('does not say'), findsOneWidget);
    expect(find.byType(ExportPasswordScreen), findsOneWidget);
  });

  testWidgets('Back while the share sheet is open drops the password', (
    tester,
  ) async {
    await open(tester);
    await type(tester, password, password);
    final controllers = [
      for (final i in [0, 1]) field(tester, i).controller!,
    ];
    await press(tester);
    service.onStage!(ExportStage.sharing);
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ExportPasswordScreen), findsNothing);
    // The sheet has not answered, and may never do.
    expect([for (final c in controllers) c.text], ['', '']);
  });

  testWidgets('a share clears both fields before the screen has closed', (
    tester,
  ) async {
    await open(tester);
    await type(tester, password, password);
    final controllers = [
      for (final i in [0, 1]) field(tester, i).controller!,
    ];
    await press(tester);
    service.finish(const ExportShared());
    await tester.pump();
    expect(find.byType(ExportPasswordScreen), findsOneWidget);
    expect([for (final c in controllers) c.text], ['', '']);
    await tester.pumpAndSettle();
  });

  testWidgets('two taps at once start one export', (tester) async {
    await open(tester);
    await type(tester, password, password);
    final button = find.descendant(
      of: find.byType(ExportPasswordScreen),
      matching: find.byType(FilledButton),
    );
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(service.requests, hasLength(1));
    service.finish(const ExportNotShared());
    await tester.pumpAndSettle();
  });

  testWidgets('Cancel keeps the form, and a new export can start', (
    tester,
  ) async {
    await open(tester);
    await type(tester, password, password);
    await press(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.cancellations.single.isCancelled, isTrue);
    expect(field(tester, 0).controller!.text, password);

    await press(tester);
    expect(service.requests, hasLength(2));
    expect(service.cancellations.last.isCancelled, isFalse);
  });

  group('the screenshot protection', () {
    testWidgets('covers the password screen only', (tester) async {
      await openExport(tester, service: service, secure: secure);
      expect(secure.users, 0);
      await openExportPassword(tester);
      expect(secure.users, 1);
      // Over the tabs: none can be opened with this screen behind it.
      expect(find.byType(NavigationBar).hitTestable(), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(secure.users, 0);
    });

    testWidgets('is released by Back during an export', (tester) async {
      await open(tester);
      await type(tester, password, password);
      await press(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(secure.users, 0);
      expect(service.cancellations.single.isCancelled, isTrue);
      service.finish(const ExportCancelled());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('is released when the app goes elsewhere', (tester) async {
      await open(tester);
      final context = tester.element(find.byType(ExportPasswordScreen));
      final router = GoRouter.of(context);
      Navigator.of(context).popUntil((route) => route.isFirst);
      router.go('/journal');
      await tester.pumpAndSettle();
      expect(find.byType(ExportPasswordScreen), findsNothing);
      expect(secure.users, 0);
    });

    testWidgets('that cannot be turned on is said in words', (tester) async {
      secure.failure = const SecureScreenException(
        SecureScreenFailure.platformError,
        'enable',
      );
      await open(tester);
      expect(
        find.textContaining('Screenshots of this screen could not be blocked'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(secure.users, 0);
    });
  });
}
