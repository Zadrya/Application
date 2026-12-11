// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'active_dataset.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The substance catalog the screens show: the active dataset.
///
/// Until UC-13 wires the download, the bundled dataset is the only one that
/// can be active, so this reads it from the assets, strictly and against the
/// vendored schema, as `DatasetRepository.bundled` does
/// (docs/adr/0025-catalog-search-and-substance-screens.md). UC-13 must
/// switch it to the dataset `DatasetRepository.loadActive` chose, so that a
/// downloaded dataset reaches the screens. Widget tests override it.

@ProviderFor(activeDataset)
final activeDatasetProvider = ActiveDatasetProvider._();

/// The substance catalog the screens show: the active dataset.
///
/// Until UC-13 wires the download, the bundled dataset is the only one that
/// can be active, so this reads it from the assets, strictly and against the
/// vendored schema, as `DatasetRepository.bundled` does
/// (docs/adr/0025-catalog-search-and-substance-screens.md). UC-13 must
/// switch it to the dataset `DatasetRepository.loadActive` chose, so that a
/// downloaded dataset reaches the screens. Widget tests override it.

final class ActiveDatasetProvider
    extends
        $FunctionalProvider<
          AsyncValue<SubstanceDataset>,
          SubstanceDataset,
          FutureOr<SubstanceDataset>
        >
    with $FutureModifier<SubstanceDataset>, $FutureProvider<SubstanceDataset> {
  /// The substance catalog the screens show: the active dataset.
  ///
  /// Until UC-13 wires the download, the bundled dataset is the only one that
  /// can be active, so this reads it from the assets, strictly and against the
  /// vendored schema, as `DatasetRepository.bundled` does
  /// (docs/adr/0025-catalog-search-and-substance-screens.md). UC-13 must
  /// switch it to the dataset `DatasetRepository.loadActive` chose, so that a
  /// downloaded dataset reaches the screens. Widget tests override it.
  ActiveDatasetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeDatasetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeDatasetHash();

  @$internal
  @override
  $FutureProviderElement<SubstanceDataset> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SubstanceDataset> create(Ref ref) {
    return activeDataset(ref);
  }
}

String _$activeDatasetHash() => r'd5f6ec4e66748339fb42ada87f8ac72dbf4df5d6';
