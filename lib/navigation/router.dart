// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/navigation/routes.dart';

part 'router.g.dart';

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
@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  final launch = ValueNotifier<LaunchState>(ref.read(launchControllerProvider));
  ref.listen(launchControllerProvider, (_, next) => launch.value = next);
  final router = GoRouter(
    initialLocation: const JournalRoute().location,
    routes: $appRoutes,
    refreshListenable: launch,
    redirect: (context, state) => launchRedirect(launch.value, state.uri.path),
  );
  // Before the router observes the platform, which it does once it is shown:
  // the first observer that handles an address keeps it from the others.
  final platformRoutes = _RefusePlatformRoutes();
  WidgetsBinding.instance.addObserver(platformRoutes);
  ref
    ..onDispose(() => WidgetsBinding.instance.removeObserver(platformRoutes))
    ..onDispose(router.dispose)
    ..onDispose(launch.dispose);
  return router;
}

/// Takes every address the platform pushes, and does nothing with it.
class _RefusePlatformRoutes with WidgetsBindingObserver {
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) =>
      Future.syncValue(true);
}

/// Where [path] must go in the launch state [launch], or null to stay.
String? launchRedirect(LaunchState launch, String path) {
  final target = switch (launch) {
    LaunchChecking() ||
    LaunchInitializing() ||
    LaunchFailed() => const SetupRoute().location,
    LaunchWelcome() => const WelcomeRoute().location,
    // The import above the choice stays until it ends the onboarding.
    LaunchChoice() when path == const OnboardingImportRoute().location => path,
    LaunchChoice() => const ChoiceRoute().location,
    LaunchReady() =>
      _onboardingPaths.contains(path) ? const JournalRoute().location : null,
  };
  return target == path ? null : target;
}

final Set<String> _onboardingPaths = {
  const SetupRoute().location,
  const WelcomeRoute().location,
  const ChoiceRoute().location,
  const OnboardingImportRoute().location,
};
