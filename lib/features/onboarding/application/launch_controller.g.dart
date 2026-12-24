// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'launch_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The operations the initialization runs on: the platform's in the app,
/// overridden in tests.

@ProviderFor(initializationPorts)
final initializationPortsProvider = InitializationPortsProvider._();

/// The operations the initialization runs on: the platform's in the app,
/// overridden in tests.

final class InitializationPortsProvider
    extends
        $FunctionalProvider<
          InitializationPorts,
          InitializationPorts,
          InitializationPorts
        >
    with $Provider<InitializationPorts> {
  /// The operations the initialization runs on: the platform's in the app,
  /// overridden in tests.
  InitializationPortsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'initializationPortsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$initializationPortsHash();

  @$internal
  @override
  $ProviderElement<InitializationPorts> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  InitializationPorts create(Ref ref) {
    return initializationPorts(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(InitializationPorts value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<InitializationPorts>(value),
    );
  }
}

String _$initializationPortsHash() =>
    r'6ddff4d6e398df1423b392df3e0efce5e4155e0f';

/// The outcome of the last wipe, until the user has been told
/// (docs/adr/0043-wiping-all-data.md, "The screen"); null when there is
/// nothing to tell. The screen that asked for the wipe is gone by then, so
/// the screens where the start can end show it.

@ProviderFor(LastWipe)
final lastWipeProvider = LastWipeProvider._();

/// The outcome of the last wipe, until the user has been told
/// (docs/adr/0043-wiping-all-data.md, "The screen"); null when there is
/// nothing to tell. The screen that asked for the wipe is gone by then, so
/// the screens where the start can end show it.
final class LastWipeProvider extends $NotifierProvider<LastWipe, WipeOutcome?> {
  /// The outcome of the last wipe, until the user has been told
  /// (docs/adr/0043-wiping-all-data.md, "The screen"); null when there is
  /// nothing to tell. The screen that asked for the wipe is gone by then, so
  /// the screens where the start can end show it.
  LastWipeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lastWipeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lastWipeHash();

  @$internal
  @override
  LastWipe create() => LastWipe();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WipeOutcome? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WipeOutcome?>(value),
    );
  }
}

String _$lastWipeHash() => r'8f8c1fc5c6f1b14512dfe688e98874fcd3873b35';

/// The outcome of the last wipe, until the user has been told
/// (docs/adr/0043-wiping-all-data.md, "The screen"); null when there is
/// nothing to tell. The screen that asked for the wipe is gone by then, so
/// the screens where the start can end show it.

abstract class _$LastWipe extends $Notifier<WipeOutcome?> {
  WipeOutcome? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<WipeOutcome?, WipeOutcome?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<WipeOutcome?, WipeOutcome?>,
              WipeOutcome?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013), as an import does (ADR 0051).

@ProviderFor(LaunchController)
final launchControllerProvider = LaunchControllerProvider._();

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013), as an import does (ADR 0051).
final class LaunchControllerProvider
    extends $NotifierProvider<LaunchController, LaunchState> {
  /// Drives the app from its start to the five tabs.
  ///
  /// At start: when no database exists this is a first launch (or an iOS
  /// reinstall) and the welcome screen comes first, before any key is created;
  /// otherwise the whole initialization runs again, as a check, and a completed
  /// onboarding goes straight to the tabs. After the welcome screen the
  /// initialization runs, then the choice screen, whose "Start fresh"
  /// records the onboarding (ADR 0013), as an import does (ADR 0051).
  LaunchControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'launchControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$launchControllerHash();

  @$internal
  @override
  LaunchController create() => LaunchController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LaunchState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LaunchState>(value),
    );
  }
}

String _$launchControllerHash() => r'24ee6e3516309fc635dabc6d356a9eeb135c66e5';

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013), as an import does (ADR 0051).

abstract class _$LaunchController extends $Notifier<LaunchState> {
  LaunchState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<LaunchState, LaunchState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<LaunchState, LaunchState>,
              LaunchState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
