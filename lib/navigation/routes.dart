// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/guides/presentation/guides_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/stats/presentation/stats_screen.dart';
import 'package:zadrya/features/substances/presentation/substances_screen.dart';
import 'package:zadrya/navigation/app_shell.dart';

part 'routes.g.dart';

/// The start-up check, the initialization and their failures (UC-01). The
/// router shows it until the launch state says otherwise (ADR 0013).
@TypedGoRoute<SetupRoute>(path: '/setup')
class SetupRoute extends GoRouteData with $SetupRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const SetupScreen();
  }
}

/// The welcome screen of the first launch.
@TypedGoRoute<WelcomeRoute>(path: '/welcome')
class WelcomeRoute extends GoRouteData with $WelcomeRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const WelcomeScreen();
  }
}

/// The choice between importing and starting fresh.
@TypedGoRoute<ChoiceRoute>(path: '/start')
class ChoiceRoute extends GoRouteData with $ChoiceRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const ChoiceScreen();
  }
}

/// The five tabs (docs/SPEC.md, "MVP functional scope"), each a branch with
/// its own navigator, so every tab keeps its stack and state while another
/// one is shown.
@TypedStatefulShellRoute<AppShellRoute>(
  branches: [
    TypedStatefulShellBranch<JournalBranch>(
      routes: [TypedGoRoute<JournalRoute>(path: '/journal')],
    ),
    TypedStatefulShellBranch<SubstancesBranch>(
      routes: [TypedGoRoute<SubstancesRoute>(path: '/substances')],
    ),
    TypedStatefulShellBranch<StatsBranch>(
      routes: [TypedGoRoute<StatsRoute>(path: '/stats')],
    ),
    TypedStatefulShellBranch<GuidesBranch>(
      routes: [TypedGoRoute<GuidesRoute>(path: '/guides')],
    ),
    TypedStatefulShellBranch<SettingsBranch>(
      routes: [TypedGoRoute<SettingsRoute>(path: '/settings')],
    ),
  ],
)
class AppShellRoute extends StatefulShellRouteData {
  /// Creates the shell route.
  const new();

  @override
  Widget builder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) {
    return AppShell(navigationShell: navigationShell);
  }
}

/// The Journal branch.
class JournalBranch extends StatefulShellBranchData {
  /// Creates the branch.
  const new();
}

/// The Substances branch.
class SubstancesBranch extends StatefulShellBranchData {
  /// Creates the branch.
  const new();
}

/// The Stats branch.
class StatsBranch extends StatefulShellBranchData {
  /// Creates the branch.
  const new();
}

/// The Guides branch.
class GuidesBranch extends StatefulShellBranchData {
  /// Creates the branch.
  const new();
}

/// The Settings branch.
class SettingsBranch extends StatefulShellBranchData {
  /// Creates the branch.
  const new();
}

/// The root of the Journal tab, where the app starts.
class JournalRoute extends GoRouteData with $JournalRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const JournalScreen();
  }
}

/// The root of the Substances tab.
class SubstancesRoute extends GoRouteData with $SubstancesRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const SubstancesScreen();
  }
}

/// The root of the Stats tab.
class StatsRoute extends GoRouteData with $StatsRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const StatsScreen();
  }
}

/// The root of the Guides tab.
class GuidesRoute extends GoRouteData with $GuidesRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const GuidesScreen();
  }
}

/// The root of the Settings tab.
class SettingsRoute extends GoRouteData with $SettingsRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const SettingsScreen();
  }
}
