// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'substance_catalog.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The catalog of the active dataset.

@ProviderFor(substanceCatalog)
final substanceCatalogProvider = SubstanceCatalogProvider._();

/// The catalog of the active dataset.

final class SubstanceCatalogProvider
    extends
        $FunctionalProvider<
          AsyncValue<SubstanceCatalog>,
          SubstanceCatalog,
          FutureOr<SubstanceCatalog>
        >
    with $FutureModifier<SubstanceCatalog>, $FutureProvider<SubstanceCatalog> {
  /// The catalog of the active dataset.
  SubstanceCatalogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'substanceCatalogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$substanceCatalogHash();

  @$internal
  @override
  $FutureProviderElement<SubstanceCatalog> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SubstanceCatalog> create(Ref ref) {
    return substanceCatalog(ref);
  }
}

String _$substanceCatalogHash() => r'644465262abdc4c946be3875a525a39acbdfadb7';
