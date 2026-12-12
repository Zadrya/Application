// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'secure_screen.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [SecureScreen]. It is kept alive: the count of users must
/// outlive every screen that uses it.
///
/// A new port starts at zero users, but the native side may still be
/// protecting the screen: a hot restart in debug, while the password screen
/// was shown, keeps the native state and drops the Dart one. So the port
/// first sends one [MethodChannelSecureScreen.reset], best effort: its
/// failure is reported and ignored. It goes out before any `enable`, since
/// the port does not exist before, and the channel keeps the order.

@ProviderFor(secureScreen)
final secureScreenProvider = SecureScreenProvider._();

/// The app's [SecureScreen]. It is kept alive: the count of users must
/// outlive every screen that uses it.
///
/// A new port starts at zero users, but the native side may still be
/// protecting the screen: a hot restart in debug, while the password screen
/// was shown, keeps the native state and drops the Dart one. So the port
/// first sends one [MethodChannelSecureScreen.reset], best effort: its
/// failure is reported and ignored. It goes out before any `enable`, since
/// the port does not exist before, and the channel keeps the order.

final class SecureScreenProvider
    extends $FunctionalProvider<SecureScreen, SecureScreen, SecureScreen>
    with $Provider<SecureScreen> {
  /// The app's [SecureScreen]. It is kept alive: the count of users must
  /// outlive every screen that uses it.
  ///
  /// A new port starts at zero users, but the native side may still be
  /// protecting the screen: a hot restart in debug, while the password screen
  /// was shown, keeps the native state and drops the Dart one. So the port
  /// first sends one [MethodChannelSecureScreen.reset], best effort: its
  /// failure is reported and ignored. It goes out before any `enable`, since
  /// the port does not exist before, and the channel keeps the order.
  SecureScreenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'secureScreenProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$secureScreenHash();

  @$internal
  @override
  $ProviderElement<SecureScreen> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SecureScreen create(Ref ref) {
    return secureScreen(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SecureScreen value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SecureScreen>(value),
    );
  }
}

String _$secureScreenHash() => r'1042a00683a16002f5f7478f2dde545beeefa30c';
