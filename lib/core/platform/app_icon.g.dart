// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_icon.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [AppIconSwitcher]; tests override it.

@ProviderFor(appIconSwitcher)
final appIconSwitcherProvider = AppIconSwitcherProvider._();

/// The app's [AppIconSwitcher]; tests override it.

final class AppIconSwitcherProvider
    extends
        $FunctionalProvider<AppIconSwitcher, AppIconSwitcher, AppIconSwitcher>
    with $Provider<AppIconSwitcher> {
  /// The app's [AppIconSwitcher]; tests override it.
  AppIconSwitcherProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appIconSwitcherProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appIconSwitcherHash();

  @$internal
  @override
  $ProviderElement<AppIconSwitcher> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppIconSwitcher create(Ref ref) {
    return appIconSwitcher(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppIconSwitcher value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppIconSwitcher>(value),
    );
  }
}

String _$appIconSwitcherHash() => r'80aa03434d1104dd079adf4106156906ebd1425e';
