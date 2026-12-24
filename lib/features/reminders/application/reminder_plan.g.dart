// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reminder_plan.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's [PlanRunner]: another isolate, since a plan over a long journal
/// takes many frames (docs/adr/0054-reminder-model-and-planner.md,
/// Scheduling); tests override it.

@ProviderFor(planRunner)
final planRunnerProvider = PlanRunnerProvider._();

/// The app's [PlanRunner]: another isolate, since a plan over a long journal
/// takes many frames (docs/adr/0054-reminder-model-and-planner.md,
/// Scheduling); tests override it.

final class PlanRunnerProvider
    extends $FunctionalProvider<PlanRunner, PlanRunner, PlanRunner>
    with $Provider<PlanRunner> {
  /// The app's [PlanRunner]: another isolate, since a plan over a long journal
  /// takes many frames (docs/adr/0054-reminder-model-and-planner.md,
  /// Scheduling); tests override it.
  PlanRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'planRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$planRunnerHash();

  @$internal
  @override
  $ProviderElement<PlanRunner> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PlanRunner create(Ref ref) {
    return planRunner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PlanRunner value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PlanRunner>(value),
    );
  }
}

String _$planRunnerHash() => r'ec7d930f282a3a3b361c5bbe1e587bf1c34ce4f1';
