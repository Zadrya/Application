// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/features/backup/presentation/export_screen.dart';
import 'package:zadrya/features/backup/presentation/import_screen.dart';
import 'package:zadrya/features/guides/presentation/guide_screen.dart';
import 'package:zadrya/features/guides/presentation/guides_screen.dart';
import 'package:zadrya/features/journal/presentation/calendar_screen.dart';
import 'package:zadrya/features/journal/presentation/experience_screen.dart';
import 'package:zadrya/features/journal/presentation/journal_screen.dart';
import 'package:zadrya/features/journal/presentation/log_ingestion_screen.dart';
import 'package:zadrya/features/journal/presentation/own_substance_form.dart';
import 'package:zadrya/features/journal/presentation/own_substance_screen.dart';
import 'package:zadrya/features/journal/presentation/substance_color_tile.dart';
import 'package:zadrya/features/onboarding/presentation/choice_screen.dart';
import 'package:zadrya/features/onboarding/presentation/setup_screen.dart';
import 'package:zadrya/features/onboarding/presentation/welcome_screen.dart';
import 'package:zadrya/features/reminders/presentation/reminders_screen.dart';
import 'package:zadrya/features/settings/presentation/custom_units_screen.dart';
import 'package:zadrya/features/settings/presentation/licenses_screen.dart';
import 'package:zadrya/features/settings/presentation/new_custom_unit_screen.dart';
import 'package:zadrya/features/settings/presentation/settings_screen.dart';
import 'package:zadrya/features/stats/presentation/stats_screen.dart';
import 'package:zadrya/features/stats/presentation/stats_substance_screen.dart';
import 'package:zadrya/features/stats/presentation/tolerance_class_screen.dart';
import 'package:zadrya/features/substances/presentation/interaction_checker_screen.dart';
import 'package:zadrya/features/substances/presentation/substance_screen.dart';
import 'package:zadrya/features/substances/presentation/substances_screen.dart';
import 'package:zadrya/features/surfaces/presentation/live_display_question_card.dart';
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
@TypedGoRoute<ChoiceRoute>(
  path: '/start',
  routes: [TypedGoRoute<OnboardingImportRoute>(path: 'import')],
)
class ChoiceRoute extends GoRouteData with $ChoiceRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return ChoiceScreen(
      onImport: () => const OnboardingImportRoute().go(context),
    );
  }
}

/// The import of the first launch (docs/adr/0051-onboarding-import.md), above
/// the choice.
class OnboardingImportRoute extends GoRouteData with $OnboardingImportRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const ImportScreen.onboarding();
  }
}

/// The five tabs (docs/SPEC.md, "MVP functional scope"), each a branch with
/// its own navigator, so every tab keeps its stack and state while another
/// one is shown.
@TypedStatefulShellRoute<AppShellRoute>(
  branches: [
    TypedStatefulShellBranch<JournalBranch>(
      routes: [
        TypedGoRoute<JournalRoute>(
          path: '/journal',
          routes: [
            TypedGoRoute<LogIngestionRoute>(path: 'log'),
            TypedGoRoute<CalendarRoute>(path: 'calendar'),
            TypedGoRoute<ExperienceRoute>(path: 'experience/:id'),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<SubstancesBranch>(
      routes: [
        TypedGoRoute<SubstancesRoute>(
          path: '/substances',
          routes: [
            TypedGoRoute<SubstanceRoute>(path: 'substance/:name'),
            TypedGoRoute<OwnSubstanceRoute>(path: 'own/:id'),
            TypedGoRoute<InteractionCheckerRoute>(path: 'checker'),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<StatsBranch>(
      routes: [
        TypedGoRoute<StatsRoute>(
          path: '/stats',
          routes: [
            TypedGoRoute<StatsSubstanceRoute>(path: 'substance/:substanceRef'),
            TypedGoRoute<ToleranceClassRoute>(path: 'class/:groupId'),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<GuidesBranch>(
      routes: [
        TypedGoRoute<GuidesRoute>(
          path: '/guides',
          routes: [TypedGoRoute<GuideRoute>(path: ':guideId')],
        ),
      ],
    ),
    TypedStatefulShellBranch<SettingsBranch>(
      routes: [
        TypedGoRoute<SettingsRoute>(
          path: '/settings',
          routes: [
            TypedGoRoute<CustomUnitsRoute>(
              path: 'custom-units',
              routes: [TypedGoRoute<NewCustomUnitRoute>(path: 'new')],
            ),
            TypedGoRoute<RemindersRoute>(path: 'reminders'),
            TypedGoRoute<ExportRoute>(path: 'export'),
            TypedGoRoute<ImportRoute>(path: 'import'),
            TypedGoRoute<LicensesRoute>(path: 'licenses'),
          ],
        ),
      ],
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
    return JournalScreen(
      onLog: () => const LogIngestionRoute().go(context),
      onOpenCalendar: () => const CalendarRoute().go(context),
      // Pushed, so that leaving the experience pops back to the list where
      // it was opened.
      onOpenExperience: (id) =>
          unawaited(ExperienceRoute(id: id).push<void>(context)),
      notice: const LiveDisplayQuestionCard(),
    );
  }
}

/// One experience (UC-03), above the Journal tab, so the journal list and
/// the calendar can open it.
class ExperienceRoute extends GoRouteData with $ExperienceRoute {
  /// Creates the route of the experience [id].
  const new({required this.id});

  /// The experience's identifier.
  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return ExperienceScreen(experienceId: id);
  }
}

/// The form that logs an ingestion (UC-02), above the Journal tab.
class LogIngestionRoute extends GoRouteData with $LogIngestionRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const LogIngestionScreen();
  }
}

/// The calendar (UC-07), above the Journal tab.
class CalendarRoute extends GoRouteData with $CalendarRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return CalendarScreen(
      // Pushed, so that leaving either returns to the calendar.
      onLog: () => unawaited(const LogIngestionRoute().push<void>(context)),
      onOpenExperience: (id) =>
          unawaited(ExperienceRoute(id: id).push<void>(context)),
    );
  }
}

/// The root of the Substances tab.
class SubstancesRoute extends GoRouteData with $SubstancesRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return SubstancesScreen(
      onOpenSubstance: (name) =>
          unawaited(SubstanceRoute(name: name).push<void>(context)),
      onOpenOwn: (id) =>
          unawaited(OwnSubstanceRoute(id: id).push<void>(context)),
      onAddOwn: (name) => unawaited(_addOwn(context, name)),
      onOpenChecker: () =>
          unawaited(const InteractionCheckerRoute().push<void>(context)),
    );
  }
}

/// Opens the form for a substance of the user's own called [name], and then
/// the page of the one it gives, which can be the catalog's.
Future<void> _addOwn(BuildContext context, String name) async {
  final added = await addOwnSubstance(context, name);
  if (added == null || !context.mounted) return;
  if (added.custom == null) {
    await SubstanceRoute(name: added.name).push<void>(context);
  } else {
    await OwnSubstanceRoute(id: added.ref).push<void>(context);
  }
}

/// The page of a substance of the user's own, by its id
/// (docs/adr/0067-own-substances.md).
class OwnSubstanceRoute extends GoRouteData with $OwnSubstanceRoute {
  /// Creates the route.
  const new({required this.id});

  /// The id of the custom substance.
  final String id;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return OwnSubstanceScreen(
      id: id,
      onOpenCatalog: (name) =>
          unawaited(SubstanceRoute(name: name).push<void>(context)),
    );
  }
}

/// The page of one substance, by its canonical name (UC-05).
class SubstanceRoute extends GoRouteData with $SubstanceRoute {
  /// Creates the route.
  const new({required this.name});

  /// The canonical name.
  final String name;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return SubstanceScreen(
      name: name,
      onOpenSubstance: (other) =>
          unawaited(SubstanceRoute(name: other).push<void>(context)),
      onOpenChecker: (substance) => unawaited(
        InteractionCheckerRoute(substance: substance).push<void>(context),
      ),
      color: SubstanceColorTile(substanceRef: name),
    );
  }
}

/// The manual interaction checker (UC-06), with [substance] already picked
/// when it is given.
class InteractionCheckerRoute extends GoRouteData
    with $InteractionCheckerRoute {
  /// Creates the route.
  const new({this.substance});

  /// A catalog substance to pick first.
  final String? substance;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return InteractionCheckerScreen(initialSubstances: [?substance]);
  }
}

/// The root of the Stats tab.
class StatsRoute extends GoRouteData with $StatsRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return StatsScreen(
      onOpenSubstance: (substanceRef, consumer) => unawaited(
        StatsSubstanceRoute(
          substanceRef: substanceRef,
          consumer: consumer,
        ).push<void>(context),
      ),
    );
  }
}

/// The history and estimated tolerance of one substance for one consumer
/// (UC-08); [consumer] is null for the user.
class StatsSubstanceRoute extends GoRouteData with $StatsSubstanceRoute {
  /// Creates the route.
  const new({required this.substanceRef, this.consumer});

  /// A canonical name or a custom substance id.
  final String substanceRef;

  /// The companion, or null for the user.
  final String? consumer;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return StatsSubstanceScreen(
      substanceRef: substanceRef,
      consumer: consumer,
      onOpenClass: (groupId, consumer) => unawaited(
        ToleranceClassRoute(
          groupId: groupId,
          consumer: consumer,
        ).push<void>(context),
      ),
    );
  }
}

/// The estimated tolerance of one cross-tolerance class for one consumer
/// (UC-08); [consumer] is null for the user.
class ToleranceClassRoute extends GoRouteData with $ToleranceClassRoute {
  /// Creates the route.
  const new({required this.groupId, this.consumer});

  /// The group's id in the dataset.
  final String groupId;

  /// The companion, or null for the user.
  final String? consumer;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return ToleranceClassScreen(groupId: groupId, consumer: consumer);
  }
}

/// The root of the Guides tab.
class GuidesRoute extends GoRouteData with $GuidesRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return GuidesScreen(onOpen: (id) => GuideRoute(guideId: id).go(context));
  }
}

/// One guide, above the list in the Guides tab (docs/adr/0028-guides.md).
class GuideRoute extends GoRouteData with $GuideRoute {
  /// Creates the route of the guide [guideId].
  const new({required this.guideId});

  /// The id of the guide.
  final String guideId;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return GuideScreen(guideId: guideId);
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

/// The custom units, under Settings (docs/adr/0029-settings-screen.md).
class CustomUnitsRoute extends GoRouteData with $CustomUnitsRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const CustomUnitsScreen();
  }
}

/// The form for a new custom unit.
class NewCustomUnitRoute extends GoRouteData with $NewCustomUnitRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const NewCustomUnitScreen();
  }
}

/// The reminders and alerts (UC-09), under Settings
/// (docs/adr/0063-reminder-screens.md).
class RemindersRoute extends GoRouteData with $RemindersRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const RemindersScreen();
  }
}

/// The export (UC-11), under Settings. Its password screen has no route:
/// docs/adr/0045-export-flow-and-plain-json-warning.md, "The password
/// screen".
class ExportRoute extends GoRouteData with $ExportRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const ExportScreen();
  }
}

/// The licenses and attributions, under Settings
/// (docs/adr/0068-licenses-and-attributions.md).
class LicensesRoute extends GoRouteData with $LicensesRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const LicensesScreen();
  }
}

/// The import (UC-12), under Settings. Its password screen has no route:
/// docs/adr/0050-import-flow.md, "The screens".
class ImportRoute extends GoRouteData with $ImportRoute {
  /// Creates the route.
  const new();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return ImportScreen(
      // Pushed: the import below it goes on waiting for its confirmation.
      onExport: () => unawaited(const ExportRoute().push<void>(context)),
    );
  }
}
