// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'live_display_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps the live display up to date, and is the only one that starts,
/// changes or ends it, apart from the wipe (docs/adr/0062-live-display.md,
/// "The controller"). [liveDisplayPlanFor] decides each step.
///
/// Its state is what the system said last, or null while it has said nothing:
/// the question and the row in Settings exist only where there can be a live
/// display.
///
/// While no journal is open yet, or none any more, it only ends what a wipe
/// may have left. Everything else needs a ready launch, and reads nothing of
/// the journal until the user has asked for a live display and the system has
/// one. Nothing waits for it, and no failure is logged. `ZadryaApp` keeps it
/// for the whole run.

@ProviderFor(LiveDisplayController)
final liveDisplayControllerProvider = LiveDisplayControllerProvider._();

/// Keeps the live display up to date, and is the only one that starts,
/// changes or ends it, apart from the wipe (docs/adr/0062-live-display.md,
/// "The controller"). [liveDisplayPlanFor] decides each step.
///
/// Its state is what the system said last, or null while it has said nothing:
/// the question and the row in Settings exist only where there can be a live
/// display.
///
/// While no journal is open yet, or none any more, it only ends what a wipe
/// may have left. Everything else needs a ready launch, and reads nothing of
/// the journal until the user has asked for a live display and the system has
/// one. Nothing waits for it, and no failure is logged. `ZadryaApp` keeps it
/// for the whole run.
final class LiveDisplayControllerProvider
    extends $NotifierProvider<LiveDisplayController, LiveDisplayState?> {
  /// Keeps the live display up to date, and is the only one that starts,
  /// changes or ends it, apart from the wipe (docs/adr/0062-live-display.md,
  /// "The controller"). [liveDisplayPlanFor] decides each step.
  ///
  /// Its state is what the system said last, or null while it has said nothing:
  /// the question and the row in Settings exist only where there can be a live
  /// display.
  ///
  /// While no journal is open yet, or none any more, it only ends what a wipe
  /// may have left. Everything else needs a ready launch, and reads nothing of
  /// the journal until the user has asked for a live display and the system has
  /// one. Nothing waits for it, and no failure is logged. `ZadryaApp` keeps it
  /// for the whole run.
  LiveDisplayControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveDisplayControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveDisplayControllerHash();

  @$internal
  @override
  LiveDisplayController create() => LiveDisplayController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LiveDisplayState? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LiveDisplayState?>(value),
    );
  }
}

String _$liveDisplayControllerHash() =>
    r'1603e1f81b07b461bdf5f7383aba9a404eefabae';

/// Keeps the live display up to date, and is the only one that starts,
/// changes or ends it, apart from the wipe (docs/adr/0062-live-display.md,
/// "The controller"). [liveDisplayPlanFor] decides each step.
///
/// Its state is what the system said last, or null while it has said nothing:
/// the question and the row in Settings exist only where there can be a live
/// display.
///
/// While no journal is open yet, or none any more, it only ends what a wipe
/// may have left. Everything else needs a ready launch, and reads nothing of
/// the journal until the user has asked for a live display and the system has
/// one. Nothing waits for it, and no failure is logged. `ZadryaApp` keeps it
/// for the whole run.

abstract class _$LiveDisplayController extends $Notifier<LiveDisplayState?> {
  LiveDisplayState? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<LiveDisplayState?, LiveDisplayState?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<LiveDisplayState?, LiveDisplayState?>,
              LiveDisplayState?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
