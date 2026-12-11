// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'guide_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The bundled guides (docs/adr/0028-guides.md). Widget tests override it.

@ProviderFor(guideRepository)
final guideRepositoryProvider = GuideRepositoryProvider._();

/// The bundled guides (docs/adr/0028-guides.md). Widget tests override it.

final class GuideRepositoryProvider
    extends
        $FunctionalProvider<GuideRepository, GuideRepository, GuideRepository>
    with $Provider<GuideRepository> {
  /// The bundled guides (docs/adr/0028-guides.md). Widget tests override it.
  GuideRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'guideRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$guideRepositoryHash();

  @$internal
  @override
  $ProviderElement<GuideRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GuideRepository create(Ref ref) {
    return guideRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GuideRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GuideRepository>(value),
    );
  }
}

String _$guideRepositoryHash() => r'5293ee78d4737ce2060bae927aad2bdb505d7fbb';

/// The guides for the app language [languageCode], read once and kept for
/// the life of the app.

@ProviderFor(guideCatalog)
final guideCatalogProvider = GuideCatalogFamily._();

/// The guides for the app language [languageCode], read once and kept for
/// the life of the app.

final class GuideCatalogProvider
    extends
        $FunctionalProvider<
          AsyncValue<GuideCatalog>,
          GuideCatalog,
          FutureOr<GuideCatalog>
        >
    with $FutureModifier<GuideCatalog>, $FutureProvider<GuideCatalog> {
  /// The guides for the app language [languageCode], read once and kept for
  /// the life of the app.
  GuideCatalogProvider._({
    required GuideCatalogFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'guideCatalogProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$guideCatalogHash();

  @override
  String toString() {
    return r'guideCatalogProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<GuideCatalog> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<GuideCatalog> create(Ref ref) {
    final argument = this.argument as String;
    return guideCatalog(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is GuideCatalogProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$guideCatalogHash() => r'7f7942fce6a8d2cc54663db865c928fd0cb13a7d';

/// The guides for the app language [languageCode], read once and kept for
/// the life of the app.

final class GuideCatalogFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<GuideCatalog>, String> {
  GuideCatalogFamily._()
    : super(
        retry: null,
        name: r'guideCatalogProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// The guides for the app language [languageCode], read once and kept for
  /// the life of the app.

  GuideCatalogProvider call(String languageCode) =>
      GuideCatalogProvider._(argument: languageCode, from: this);

  @override
  String toString() => r'guideCatalogProvider';
}
