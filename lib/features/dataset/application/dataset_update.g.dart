// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dataset_update.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The factory of the download client: nothing builds one until a check
/// runs.

@ProviderFor(datasetDownloadClientFactory)
final datasetDownloadClientFactoryProvider =
    DatasetDownloadClientFactoryProvider._();

/// The factory of the download client: nothing builds one until a check
/// runs.

final class DatasetDownloadClientFactoryProvider
    extends
        $FunctionalProvider<
          DownloadClientFactory,
          DownloadClientFactory,
          DownloadClientFactory
        >
    with $Provider<DownloadClientFactory> {
  /// The factory of the download client: nothing builds one until a check
  /// runs.
  DatasetDownloadClientFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'datasetDownloadClientFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$datasetDownloadClientFactoryHash();

  @$internal
  @override
  $ProviderElement<DownloadClientFactory> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DownloadClientFactory create(Ref ref) {
    return datasetDownloadClientFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DownloadClientFactory value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DownloadClientFactory>(value),
    );
  }
}

String _$datasetDownloadClientFactoryHash() =>
    r'c9fd902cc2a75c3fe2e921bf7912fc01559bf97d';

/// Runs "Check now" and the start-up check, one at a time
/// (docs/adr/0046-dataset-update-flow.md).

@ProviderFor(DatasetUpdate)
final datasetUpdateProvider = DatasetUpdateProvider._();

/// Runs "Check now" and the start-up check, one at a time
/// (docs/adr/0046-dataset-update-flow.md).
final class DatasetUpdateProvider
    extends $NotifierProvider<DatasetUpdate, DatasetUpdateState> {
  /// Runs "Check now" and the start-up check, one at a time
  /// (docs/adr/0046-dataset-update-flow.md).
  DatasetUpdateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'datasetUpdateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$datasetUpdateHash();

  @$internal
  @override
  DatasetUpdate create() => DatasetUpdate();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DatasetUpdateState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DatasetUpdateState>(value),
    );
  }
}

String _$datasetUpdateHash() => r'152111b2e90f118bff45d6f49000859b73fa780b';

/// Runs "Check now" and the start-up check, one at a time
/// (docs/adr/0046-dataset-update-flow.md).

abstract class _$DatasetUpdate extends $Notifier<DatasetUpdateState> {
  DatasetUpdateState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DatasetUpdateState, DatasetUpdateState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DatasetUpdateState, DatasetUpdateState>,
              DatasetUpdateState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
