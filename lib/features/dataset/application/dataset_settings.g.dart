// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dataset_settings.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The dataset repository the start-up used (ADR 0011, ADR 0046). Like
/// `appDatabaseProvider`, it exists only once the launch is ready, and only
/// on the platform's ports: otherwise reading it throws a [StateError].

@ProviderFor(datasetRepository)
final datasetRepositoryProvider = DatasetRepositoryProvider._();

/// The dataset repository the start-up used (ADR 0011, ADR 0046). Like
/// `appDatabaseProvider`, it exists only once the launch is ready, and only
/// on the platform's ports: otherwise reading it throws a [StateError].

final class DatasetRepositoryProvider
    extends
        $FunctionalProvider<
          DatasetRepository,
          DatasetRepository,
          DatasetRepository
        >
    with $Provider<DatasetRepository> {
  /// The dataset repository the start-up used (ADR 0011, ADR 0046). Like
  /// `appDatabaseProvider`, it exists only once the launch is ready, and only
  /// on the platform's ports: otherwise reading it throws a [StateError].
  DatasetRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'datasetRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$datasetRepositoryHash();

  @$internal
  @override
  $ProviderElement<DatasetRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DatasetRepository create(Ref ref) {
    return datasetRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DatasetRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DatasetRepository>(value),
    );
  }
}

String _$datasetRepositoryHash() => r'e27ac15c72818d83d2a21e5cadaed6200d9edfca';

/// Why this start set a downloaded dataset aside, if it did, as the
/// start-up recorded it. Tests override it.

@ProviderFor(startFallbackReason)
final startFallbackReasonProvider = StartFallbackReasonProvider._();

/// Why this start set a downloaded dataset aside, if it did, as the
/// start-up recorded it. Tests override it.

final class StartFallbackReasonProvider
    extends
        $FunctionalProvider<
          DatasetRejectedException?,
          DatasetRejectedException?,
          DatasetRejectedException?
        >
    with $Provider<DatasetRejectedException?> {
  /// Why this start set a downloaded dataset aside, if it did, as the
  /// start-up recorded it. Tests override it.
  StartFallbackReasonProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'startFallbackReasonProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$startFallbackReasonHash();

  @$internal
  @override
  $ProviderElement<DatasetRejectedException?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DatasetRejectedException? create(Ref ref) {
    return startFallbackReason(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DatasetRejectedException? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DatasetRejectedException?>(value),
    );
  }
}

String _$startFallbackReasonHash() =>
    r'3ac6ea4082bfaa33359df0f592fcab7f931f973d';

/// The "Substance data" section's details, and the restore action
/// (docs/adr/0046-dataset-update-flow.md).

@ProviderFor(DatasetSettings)
final datasetSettingsProvider = DatasetSettingsProvider._();

/// The "Substance data" section's details, and the restore action
/// (docs/adr/0046-dataset-update-flow.md).
final class DatasetSettingsProvider
    extends $AsyncNotifierProvider<DatasetSettings, DatasetDetails> {
  /// The "Substance data" section's details, and the restore action
  /// (docs/adr/0046-dataset-update-flow.md).
  DatasetSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'datasetSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$datasetSettingsHash();

  @$internal
  @override
  DatasetSettings create() => DatasetSettings();
}

String _$datasetSettingsHash() => r'7caf52bccf9062d2f64570a3ef9ad993939228a9';

/// The "Substance data" section's details, and the restore action
/// (docs/adr/0046-dataset-update-flow.md).

abstract class _$DatasetSettings extends $AsyncNotifier<DatasetDetails> {
  FutureOr<DatasetDetails> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<DatasetDetails>, DatasetDetails>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<DatasetDetails>, DatasetDetails>,
              AsyncValue<DatasetDetails>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The fallback reason the section still shows: the start's, until a
/// restore clears it.

@ProviderFor(_FallbackShown)
final _fallbackShownProvider = _FallbackShownProvider._();

/// The fallback reason the section still shows: the start's, until a
/// restore clears it.
final class _FallbackShownProvider
    extends $NotifierProvider<_FallbackShown, DatasetRejectedException?> {
  /// The fallback reason the section still shows: the start's, until a
  /// restore clears it.
  _FallbackShownProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'_fallbackShownProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$_fallbackShownHash();

  @$internal
  @override
  _FallbackShown create() => _FallbackShown();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DatasetRejectedException? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DatasetRejectedException?>(value),
    );
  }
}

String _$_fallbackShownHash() => r'5b242527904df1c3e8a01adc9a832bfbe8f22eec';

/// The fallback reason the section still shows: the start's, until a
/// restore clears it.

abstract class _$FallbackShown extends $Notifier<DatasetRejectedException?> {
  DatasetRejectedException? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<DatasetRejectedException?, DatasetRejectedException?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DatasetRejectedException?, DatasetRejectedException?>,
              DatasetRejectedException?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
