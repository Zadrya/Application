// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'active_dataset.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The dataset in use: the one `DatasetRepository.loadActive` chose at this
/// start, until the user confirms a new download or restores the bundled
/// dataset (docs/adr/0046-dataset-update-flow.md). Null before the launch is
/// ready and on ports that load no dataset (tests).

@ProviderFor(ChosenDataset)
final chosenDatasetProvider = ChosenDatasetProvider._();

/// The dataset in use: the one `DatasetRepository.loadActive` chose at this
/// start, until the user confirms a new download or restores the bundled
/// dataset (docs/adr/0046-dataset-update-flow.md). Null before the launch is
/// ready and on ports that load no dataset (tests).
final class ChosenDatasetProvider
    extends $NotifierProvider<ChosenDataset, ActiveDataset?> {
  /// The dataset in use: the one `DatasetRepository.loadActive` chose at this
  /// start, until the user confirms a new download or restores the bundled
  /// dataset (docs/adr/0046-dataset-update-flow.md). Null before the launch is
  /// ready and on ports that load no dataset (tests).
  ChosenDatasetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chosenDatasetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chosenDatasetHash();

  @$internal
  @override
  ChosenDataset create() => ChosenDataset();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActiveDataset? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActiveDataset?>(value),
    );
  }
}

String _$chosenDatasetHash() => r'd50e84b5d59a658eda1df17d8a72ff8070832a19';

/// The dataset in use: the one `DatasetRepository.loadActive` chose at this
/// start, until the user confirms a new download or restores the bundled
/// dataset (docs/adr/0046-dataset-update-flow.md). Null before the launch is
/// ready and on ports that load no dataset (tests).

abstract class _$ChosenDataset extends $Notifier<ActiveDataset?> {
  ActiveDataset? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ActiveDataset?, ActiveDataset?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ActiveDataset?, ActiveDataset?>,
              ActiveDataset?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Whether the launch is ready; it changes only when readiness does.

@ProviderFor(_launchReady)
final _launchReadyProvider = _LaunchReadyProvider._();

/// Whether the launch is ready; it changes only when readiness does.

final class _LaunchReadyProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the launch is ready; it changes only when readiness does.
  _LaunchReadyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'_launchReadyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$_launchReadyHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return _launchReady(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$_launchReadyHash() => r'0414a2aa03b6cb659c4dac15d2cc50213b497422';

/// The substance catalog the screens show: the active dataset.
///
/// It is the dataset of [chosenDatasetProvider], so a verified download
/// reaches the screens (docs/adr/0046-dataset-update-flow.md). Without one
/// (before the launch is ready) it reads the bundled dataset from the
/// assets, strictly and against the vendored schema, as
/// `DatasetRepository.bundled` does
/// (docs/adr/0025-catalog-search-and-substance-screens.md). Widget tests
/// override it.

@ProviderFor(activeDataset)
final activeDatasetProvider = ActiveDatasetProvider._();

/// The substance catalog the screens show: the active dataset.
///
/// It is the dataset of [chosenDatasetProvider], so a verified download
/// reaches the screens (docs/adr/0046-dataset-update-flow.md). Without one
/// (before the launch is ready) it reads the bundled dataset from the
/// assets, strictly and against the vendored schema, as
/// `DatasetRepository.bundled` does
/// (docs/adr/0025-catalog-search-and-substance-screens.md). Widget tests
/// override it.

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
  /// It is the dataset of [chosenDatasetProvider], so a verified download
  /// reaches the screens (docs/adr/0046-dataset-update-flow.md). Without one
  /// (before the launch is ready) it reads the bundled dataset from the
  /// assets, strictly and against the vendored schema, as
  /// `DatasetRepository.bundled` does
  /// (docs/adr/0025-catalog-search-and-substance-screens.md). Widget tests
  /// override it.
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

String _$activeDatasetHash() => r'd04d12751ebafcb235a528e2c8d8e44d65718e35';
