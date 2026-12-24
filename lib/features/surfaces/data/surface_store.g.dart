// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'surface_store.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [SurfaceStore]; tests override it.

@ProviderFor(surfaceStore)
final surfaceStoreProvider = SurfaceStoreProvider._();

/// The app's [SurfaceStore]; tests override it.

final class SurfaceStoreProvider
    extends $FunctionalProvider<SurfaceStore, SurfaceStore, SurfaceStore>
    with $Provider<SurfaceStore> {
  /// The app's [SurfaceStore]; tests override it.
  SurfaceStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'surfaceStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$surfaceStoreHash();

  @$internal
  @override
  $ProviderElement<SurfaceStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SurfaceStore create(Ref ref) {
    return surfaceStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SurfaceStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SurfaceStore>(value),
    );
  }
}

String _$surfaceStoreHash() => r'ce9ff35f3ea2439eb779d8ad13fd62425cb4210c';
