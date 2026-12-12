// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'secure_screen.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [SecureScreen]. It is kept alive: the count of users must
/// outlive every screen that uses it.

@ProviderFor(secureScreen)
final secureScreenProvider = SecureScreenProvider._();

/// The app's [SecureScreen]. It is kept alive: the count of users must
/// outlive every screen that uses it.

final class SecureScreenProvider
    extends $FunctionalProvider<SecureScreen, SecureScreen, SecureScreen>
    with $Provider<SecureScreen> {
  /// The app's [SecureScreen]. It is kept alive: the count of users must
  /// outlive every screen that uses it.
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

String _$secureScreenHash() => r'2e20db007e04dc1c3cfd13781db59f793689a322';
