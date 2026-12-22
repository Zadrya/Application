// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'work_in_flight.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The one [WorkInFlight] of the app.

@ProviderFor(workInFlight)
final workInFlightProvider = WorkInFlightProvider._();

/// The one [WorkInFlight] of the app.

final class WorkInFlightProvider
    extends $FunctionalProvider<WorkInFlight, WorkInFlight, WorkInFlight>
    with $Provider<WorkInFlight> {
  /// The one [WorkInFlight] of the app.
  WorkInFlightProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workInFlightProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workInFlightHash();

  @$internal
  @override
  $ProviderElement<WorkInFlight> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  WorkInFlight create(Ref ref) {
    return workInFlight(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorkInFlight value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorkInFlight>(value),
    );
  }
}

String _$workInFlightHash() => r'7eaefa0aa67edb9304f4ae119fbe0d804cb3bcc7';
