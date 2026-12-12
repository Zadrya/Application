// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/platform/secure_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MethodChannelSecureScreen.channelName);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Answers every call with [answer] (which may throw) and records the
  /// method names.
  List<String> mock([Object? Function(MethodCall call)? answer]) {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return answer?.call(call);
    });
    return calls;
  }

  Matcher failsWith(SecureScreenFailure failure, String method) => throwsA(
    isA<SecureScreenException>()
        .having((e) => e.failure, 'failure', failure)
        .having((e) => e.method, 'method', method),
  );

  group('MethodChannelSecureScreen', () {
    test('uses the channel the native handlers listen on', () {
      expect(
        MethodChannelSecureScreen.channelName,
        'io.github.zadrya.app/secure_screen',
      );
    });

    test(
      'calls the platform only for the first enable and last disable',
      () async {
        final calls = mock();
        final port = MethodChannelSecureScreen();

        await port.enable();
        await port.enable();
        await port.disable();
        expect(calls, ['enable']);
        expect(port.users, 1);

        await port.disable();
        expect(calls, ['enable', 'disable']);
        expect(port.users, 0);
      },
    );

    test('ignores a disable without an enable', () async {
      final calls = mock();
      final port = MethodChannelSecureScreen();

      await port.disable();

      expect(calls, isEmpty);
      expect(port.users, 0);
    });

    test('a platform error carries only its type and still counts', () async {
      final calls = mock(
        (_) => throw PlatformException(code: 'x', message: 'detail'),
      );
      final port = MethodChannelSecureScreen();

      await expectLater(
        port.enable(),
        failsWith(SecureScreenFailure.platformError, 'enable'),
      );
      expect(port.users, 1);
      await expectLater(
        port.disable(),
        failsWith(SecureScreenFailure.platformError, 'disable'),
      );
      expect(port.users, 0);
      expect(calls, ['enable', 'disable']);
      expect(
        const SecureScreenException(
          SecureScreenFailure.platformError,
          'enable',
        ).toString(),
        'SecureScreenException(platformError, enable)',
      );
    });

    test('a missing channel is unavailable', () async {
      final port = MethodChannelSecureScreen();

      await expectLater(
        port.enable(),
        failsWith(SecureScreenFailure.unavailable, 'enable'),
      );
    });
  });

  group('secureScreenProvider', () {
    testWidgets('a new port first turns any leftover protection off', (
      tester,
    ) async {
      // A hot restart while the password screen was shown leaves the native
      // flag on and the Dart count at zero.
      final calls = mock();
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final port = container.read(secureScreenProvider);
      await tester.pump();
      expect(calls, ['disable']);

      await port.enable();
      await port.disable();
      expect(calls, ['disable', 'enable', 'disable']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed reset is reported and the port still works', (
      tester,
    ) async {
      final calls = mock(
        (call) => call.method == 'disable'
            ? throw PlatformException(code: 'x')
            : null,
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final port = container.read(secureScreenProvider);
      await tester.pump();
      expect(
        tester.takeException(),
        isA<SecureScreenException>().having(
          (e) => e.method,
          'method',
          'disable',
        ),
      );

      await port.enable();
      expect(calls, ['disable', 'enable']);
      expect((port as MethodChannelSecureScreen).users, 1);
    });
  });

  group('SecureScreenScope', () {
    late List<String> calls;

    setUp(() => calls = mock());

    /// Pumps [child] in a fresh port, so counts never leak between tests.
    Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureScreenProvider.overrideWith((_) => MethodChannelSecureScreen()),
        ],
        child: Directionality(textDirection: TextDirection.ltr, child: child),
      ),
    );

    testWidgets('enables when shown and disables when it leaves', (
      tester,
    ) async {
      await pump(tester, const SecureScreenScope(child: Text('password')));
      expect(calls, ['enable']);
      expect(find.text('password'), findsOneWidget);

      await pump(tester, const SizedBox());
      expect(calls, ['enable', 'disable']);
    });

    testWidgets('a rebuild calls neither', (tester) async {
      await pump(tester, const SecureScreenScope(child: Text('a')));
      await pump(tester, const SecureScreenScope(child: Text('b')));
      await tester.pump();

      expect(find.text('b'), findsOneWidget);
      expect(calls, ['enable']);
    });

    testWidgets('disables when its route is popped', (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await pump(
        tester,
        Navigator(
          key: navigator,
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const Text('home'),
          ),
        ),
      );
      navigator.currentState!.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) =>
              const SecureScreenScope(child: Text('password')),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, ['enable']);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(calls, ['enable', 'disable']);
    });

    testWidgets('nested scopes keep it on until the last one leaves', (
      tester,
    ) async {
      Widget tree({required bool outer, required bool inner}) => Column(
        children: [
          if (outer)
            SecureScreenScope(
              key: const ValueKey('outer'),
              child: inner
                  ? const SecureScreenScope(child: Text('inner'))
                  : const SizedBox(),
            ),
        ],
      );

      await pump(tester, tree(outer: true, inner: true));
      expect(calls, ['enable']);

      await pump(tester, tree(outer: true, inner: false));
      expect(calls, ['enable']);

      await pump(tester, tree(outer: false, inner: false));
      expect(calls, ['enable', 'disable']);
    });

    testWidgets('a channel error goes to onError and the child stays', (
      tester,
    ) async {
      calls = mock((_) => throw PlatformException(code: 'x'));
      final errors = <SecureScreenException>[];

      await pump(
        tester,
        SecureScreenScope(onError: errors.add, child: const Text('password')),
      );
      await tester.pump();

      expect(find.text('password'), findsOneWidget);
      expect(errors.map((e) => (e.failure, e.method)), [
        (SecureScreenFailure.platformError, 'enable'),
      ]);
      expect(tester.takeException(), isNull);

      // The balancing disable is still sent, and its failure is reported.
      await pump(tester, const SizedBox());
      await tester.pump();
      expect(calls, ['enable', 'disable']);
      expect(
        tester.takeException(),
        isA<SecureScreenException>().having(
          (e) => e.method,
          'method',
          'disable',
        ),
      );
    });

    testWidgets('an enable that fails after the scope left is reported', (
      tester,
    ) async {
      final enableAnswered = Completer<void>();
      calls = mock((call) async {
        if (call.method == 'enable') {
          await enableAnswered.future;
          throw PlatformException(code: 'x');
        }
        return null;
      });
      final errors = <SecureScreenException>[];

      await pump(
        tester,
        SecureScreenScope(onError: errors.add, child: const Text('password')),
      );
      await pump(tester, const SizedBox());
      expect(calls, ['enable', 'disable']);

      enableAnswered.complete();
      await tester.pump();

      expect(errors, isEmpty);
      expect(
        tester.takeException(),
        isA<SecureScreenException>().having(
          (e) => e.method,
          'method',
          'enable',
        ),
      );
    });

    testWidgets('without onError the failure is reported', (tester) async {
      mock((_) => throw MissingPluginException());

      await pump(tester, const SecureScreenScope(child: Text('password')));
      await tester.pump();

      expect(find.text('password'), findsOneWidget);
      expect(
        tester.takeException(),
        isA<SecureScreenException>().having(
          (e) => e.failure,
          'failure',
          SecureScreenFailure.unavailable,
        ),
      );

      await pump(tester, const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isA<SecureScreenException>());
    });
  });
}
