// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'platform_locales.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The device's locales, in order of preference, updated when the user
/// changes them. Reading `PlatformDispatcher.locales` in `build` creates no
/// dependency, and the app's own locale may stay the same (en-US to en-GB
/// both resolve to English), so a widget that depends on the region (the
/// calendar's week start) watches this instead.

@ProviderFor(PlatformLocales)
final platformLocalesProvider = PlatformLocalesProvider._();

/// The device's locales, in order of preference, updated when the user
/// changes them. Reading `PlatformDispatcher.locales` in `build` creates no
/// dependency, and the app's own locale may stay the same (en-US to en-GB
/// both resolve to English), so a widget that depends on the region (the
/// calendar's week start) watches this instead.
final class PlatformLocalesProvider
    extends $NotifierProvider<PlatformLocales, List<Locale>> {
  /// The device's locales, in order of preference, updated when the user
  /// changes them. Reading `PlatformDispatcher.locales` in `build` creates no
  /// dependency, and the app's own locale may stay the same (en-US to en-GB
  /// both resolve to English), so a widget that depends on the region (the
  /// calendar's week start) watches this instead.
  PlatformLocalesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'platformLocalesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$platformLocalesHash();

  @$internal
  @override
  PlatformLocales create() => PlatformLocales();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<Locale> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<Locale>>(value),
    );
  }
}

String _$platformLocalesHash() => r'd8a5229b131e86de4d2f62dfa1b99e4d1b4be3a2';

/// The device's locales, in order of preference, updated when the user
/// changes them. Reading `PlatformDispatcher.locales` in `build` creates no
/// dependency, and the app's own locale may stay the same (en-US to en-GB
/// both resolve to English), so a widget that depends on the region (the
/// calendar's week start) watches this instead.

abstract class _$PlatformLocales extends $Notifier<List<Locale>> {
  List<Locale> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<Locale>, List<Locale>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<Locale>, List<Locale>>,
              List<Locale>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
