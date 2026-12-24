// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'secure_screen.g.dart';

/// Why the platform could not turn the protection on or off.
enum SecureScreenFailure {
  /// The platform channel is missing (an unsupported platform, or a test
  /// without a mock) or answered something unexpected.
  unavailable,

  /// The platform reported an error.
  platformError,
}

/// The platform could not turn the screen protection on or off.
///
/// It carries only the failure type and the method, never a message from
/// the platform, so it can be logged or reported without exposing anything.
class SecureScreenException implements Exception {
  /// Creates the error for [method] (`enable` or `disable`).
  const new(this.failure, this.method);

  /// What went wrong.
  final SecureScreenFailure failure;

  /// The channel method that failed.
  final String method;

  @override
  String toString() => 'SecureScreenException(${failure.name}, $method)';
}

/// Hides the app from screenshots and the app switcher while a secret is on
/// screen: only the export and import password screens use it (docs/SPEC.md,
/// Non-functional requirements; docs/adr/0039-export-kdf-and-cipher.md,
/// "Protecting the password screens").
///
/// Android sets `FLAG_SECURE` on the window (no screenshots or recordings, a
/// blank Recents thumbnail). iOS covers the window with an opaque view while
/// the app is inactive, so the app switcher snapshot shows nothing; iOS has
/// no way to block a screenshot.
///
/// Calls are counted: the protection goes on at the first [enable] and off
/// at the [disable] that balances the last one, so nested users keep it on
/// until the last one leaves. A failure throws a [SecureScreenException],
/// and the count still changes, so every [enable] must be balanced by one
/// [disable] whatever either returned.
abstract interface class SecureScreen {
  /// Turns the protection on, or keeps it on for one more user.
  Future<void> enable();

  /// Releases one [enable]; the protection goes off with the last one.
  Future<void> disable();
}

/// The implementation over the `io.github.zadrya.app/secure_screen` channel,
/// answered in `PlatformChannels.kt` and `ios/Runner/SecureScreen.swift`.
class MethodChannelSecureScreen implements SecureScreen {
  /// Creates the implementation over [channel] (the app's channel by default).
  new([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(channelName);

  /// The name of the platform channel, shared with the native handlers.
  static const channelName = 'io.github.zadrya.app/secure_screen';

  final MethodChannel _channel;
  int _users = 0;

  /// How many [enable] calls are not balanced by a [disable] yet.
  @visibleForTesting
  int get users => _users;

  /// Turns the protection off whatever the count, and sets the count to
  /// zero. Only for a new port (see [secureScreenProvider]); screens use
  /// [disable].
  Future<void> reset() async {
    _users = 0;
    await _call('disable');
  }

  @override
  Future<void> enable() async {
    _users++;
    // Only the first user reaches the platform. The count changes before
    // the call, so a disable that follows at once is ordered after it on
    // the channel.
    if (_users == 1) await _call('enable');
  }

  @override
  Future<void> disable() async {
    if (_users == 0) return;
    _users--;
    if (_users == 0) await _call('disable');
  }

  Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      throw SecureScreenException(SecureScreenFailure.unavailable, method);
    } on PlatformException {
      throw SecureScreenException(SecureScreenFailure.platformError, method);
    }
  }
}

/// The app's [SecureScreen]. It is kept alive: the count of users must
/// outlive every screen that uses it.
///
/// A new port starts at zero users, but the native side may still be
/// protecting the screen: a hot restart in debug, while the password screen
/// was shown, keeps the native state and drops the Dart one. So the port
/// first sends one [MethodChannelSecureScreen.reset], best effort: its
/// failure is reported and ignored. It goes out before any `enable`, since
/// the port does not exist before, and the channel keeps the order.
@Riverpod(keepAlive: true)
SecureScreen secureScreen(Ref ref) {
  final port = MethodChannelSecureScreen();
  unawaited(port.reset().catchError(_reportSecureScreenError));
  return port;
}

void _reportSecureScreenError(Object error, StackTrace stack) {
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'secure screen',
    ),
  );
}

/// Keeps [SecureScreen] on while this widget is in the tree.
///
/// It calls [SecureScreen.enable] when it is inserted, before its first
/// frame is drawn, and [SecureScreen.disable] when it is removed, whether
/// the route is popped, replaced or disposed. Rebuilds call neither. Nested
/// scopes keep the protection on until the last one leaves.
///
/// A failure never blocks the [child]: it goes to [onError] (an enable that
/// failed, while the scope is shown) or to [FlutterError.reportError] (a
/// disable that failed after the scope left, or an enable without
/// [onError]). Both screens go on without the protection, because their
/// password fields are obscured anyway (ADR 0039).
class SecureScreenScope extends ConsumerStatefulWidget {
  /// Protects the screen while [child] is shown.
  const new({required this.child, this.onError, super.key});

  /// The protected content.
  final Widget child;

  /// Told when the protection could not be turned on.
  final void Function(SecureScreenException error)? onError;

  @override
  ConsumerState<SecureScreenScope> createState() => _SecureScreenScopeState();
}

class _SecureScreenScopeState extends ConsumerState<SecureScreenScope> {
  // Read once: the same port must receive the balancing disable, and `ref`
  // cannot be used in dispose.
  late final SecureScreen _port;

  @override
  void initState() {
    super.initState();
    _port = ref.read(secureScreenProvider);
    unawaited(
      _port.enable().catchError((Object error, StackTrace stack) {
        final onError = widget.onError;
        if (mounted && onError != null && error is SecureScreenException) {
          onError(error);
        } else {
          _reportSecureScreenError(error, stack);
        }
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_port.disable().catchError(_reportSecureScreenError));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
