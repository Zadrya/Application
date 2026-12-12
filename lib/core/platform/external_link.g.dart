// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'external_link.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Opens an address in the external browser, never in an in-app web view
/// (docs/adr/0025-catalog-search-and-substance-screens.md). The browser makes
/// the connection; the app sends nothing. The substance page and the guides
/// use it; widget tests override it.

@ProviderFor(externalLinkOpener)
final externalLinkOpenerProvider = ExternalLinkOpenerProvider._();

/// Opens an address in the external browser, never in an in-app web view
/// (docs/adr/0025-catalog-search-and-substance-screens.md). The browser makes
/// the connection; the app sends nothing. The substance page and the guides
/// use it; widget tests override it.

final class ExternalLinkOpenerProvider
    extends
        $FunctionalProvider<
          ExternalLinkOpener,
          ExternalLinkOpener,
          ExternalLinkOpener
        >
    with $Provider<ExternalLinkOpener> {
  /// Opens an address in the external browser, never in an in-app web view
  /// (docs/adr/0025-catalog-search-and-substance-screens.md). The browser makes
  /// the connection; the app sends nothing. The substance page and the guides
  /// use it; widget tests override it.
  ExternalLinkOpenerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'externalLinkOpenerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$externalLinkOpenerHash();

  @$internal
  @override
  $ProviderElement<ExternalLinkOpener> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ExternalLinkOpener create(Ref ref) {
    return externalLinkOpener(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ExternalLinkOpener value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ExternalLinkOpener>(value),
    );
  }
}

String _$externalLinkOpenerHash() =>
    r'1627c13a354e1b4789546912dd732dced2c2181b';
