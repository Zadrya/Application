// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'router.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's router: the typed routes of [AppShellRoute] and the first-launch
/// routes, starting on the Journal tab once the launch is ready. Kept alive
/// for the whole app, disposed with its container.
///
/// Until [launchControllerProvider] is [LaunchReady], every location is
/// redirected to the screen of the launch state, so no tab can be reached
/// before the key, the database and the onboarding are done (ADR 0013). The
/// router is built once; the state reaches it through `refreshListenable`.
///
/// Addresses the platform pushes never reach it: `AppLinkInbox` is the only
/// way in from outside (docs/adr/0056-deep-links.md, "One way in").

@ProviderFor(router)
final routerProvider = RouterProvider._();

/// The app's router: the typed routes of [AppShellRoute] and the first-launch
/// routes, starting on the Journal tab once the launch is ready. Kept alive
/// for the whole app, disposed with its container.
///
/// Until [launchControllerProvider] is [LaunchReady], every location is
/// redirected to the screen of the launch state, so no tab can be reached
/// before the key, the database and the onboarding are done (ADR 0013). The
/// router is built once; the state reaches it through `refreshListenable`.
///
/// Addresses the platform pushes never reach it: `AppLinkInbox` is the only
/// way in from outside (docs/adr/0056-deep-links.md, "One way in").

final class RouterProvider
    extends $FunctionalProvider<GoRouter, GoRouter, GoRouter>
    with $Provider<GoRouter> {
  /// The app's router: the typed routes of [AppShellRoute] and the first-launch
  /// routes, starting on the Journal tab once the launch is ready. Kept alive
  /// for the whole app, disposed with its container.
  ///
  /// Until [launchControllerProvider] is [LaunchReady], every location is
  /// redirected to the screen of the launch state, so no tab can be reached
  /// before the key, the database and the onboarding are done (ADR 0013). The
  /// router is built once; the state reaches it through `refreshListenable`.
  ///
  /// Addresses the platform pushes never reach it: `AppLinkInbox` is the only
  /// way in from outside (docs/adr/0056-deep-links.md, "One way in").
  RouterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'routerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$routerHash();

  @$internal
  @override
  $ProviderElement<GoRouter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GoRouter create(Ref ref) {
    return router(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GoRouter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GoRouter>(value),
    );
  }
}

String _$routerHash() => r'45fafb63511bf1eb5a5c4147a50f5938d2667ae2';
