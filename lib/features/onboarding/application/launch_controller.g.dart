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
    r'09bec6398aca7bd3a7df99992650eb1daee3c8e7';

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013).

@ProviderFor(LaunchController)
final launchControllerProvider = LaunchControllerProvider._();

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013).
final class LaunchControllerProvider
    extends $NotifierProvider<LaunchController, LaunchState> {
  /// Drives the app from its start to the five tabs.
  ///
  /// At start: when no database exists this is a first launch (or an iOS
  /// reinstall) and the welcome screen comes first, before any key is created;
  /// otherwise the whole initialization runs again, as a check, and a completed
  /// onboarding goes straight to the tabs. After the welcome screen the
  /// initialization runs, then the choice screen, whose "Start fresh"
  /// records the onboarding (ADR 0013).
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

String _$launchControllerHash() => r'a45283804cddb957a7663afb6021209717f95e4a';

/// Drives the app from its start to the five tabs.
///
/// At start: when no database exists this is a first launch (or an iOS
/// reinstall) and the welcome screen comes first, before any key is created;
/// otherwise the whole initialization runs again, as a check, and a completed
/// onboarding goes straight to the tabs. After the welcome screen the
/// initialization runs, then the choice screen, whose "Start fresh"
/// records the onboarding (ADR 0013).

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
