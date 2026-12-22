// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lost_pick_data.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [LostPickData]; tests override it.

@ProviderFor(lostPickData)
final lostPickDataProvider = LostPickDataProvider._();

/// The app's [LostPickData]; tests override it.

final class LostPickDataProvider
    extends $FunctionalProvider<LostPickData, LostPickData, LostPickData>
    with $Provider<LostPickData> {
  /// The app's [LostPickData]; tests override it.
  LostPickDataProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lostPickDataProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lostPickDataHash();

  @$internal
  @override
  $ProviderElement<LostPickData> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LostPickData create(Ref ref) {
    return lostPickData(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LostPickData value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LostPickData>(value),
    );
  }
}

String _$lostPickDataHash() => r'7e88f9d4750706413ebf78ed01fcd609dccc3805';

/// Deletes what an earlier pick left, once per start. It never fails: the next
/// start and the wipe try again. It completes only once the plugin copies no
/// file of a lost pick any more, which the next pick waits for (ADR 0050).

@ProviderFor(lostPickSweep)
final lostPickSweepProvider = LostPickSweepProvider._();

/// Deletes what an earlier pick left, once per start. It never fails: the next
/// start and the wipe try again. It completes only once the plugin copies no
/// file of a lost pick any more, which the next pick waits for (ADR 0050).

final class LostPickSweepProvider
    extends $FunctionalProvider<AsyncValue<void>, void, FutureOr<void>>
    with $FutureModifier<void>, $FutureProvider<void> {
  /// Deletes what an earlier pick left, once per start. It never fails: the next
  /// start and the wipe try again. It completes only once the plugin copies no
  /// file of a lost pick any more, which the next pick waits for (ADR 0050).
  LostPickSweepProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lostPickSweepProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lostPickSweepHash();

  @$internal
  @override
  $FutureProviderElement<void> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<void> create(Ref ref) {
    return lostPickSweep(ref);
  }
}

String _$lostPickSweepHash() => r'fb32be7c63cb76bf484dd0acae56cdb297412f13';
