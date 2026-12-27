// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'routes.dart';

// **************************************************************************
// GoRouterGenerator
// **************************************************************************

List<RouteBase> get $appRoutes => [
  $setupRoute,
  $welcomeRoute,
  $choiceRoute,
  $appShellRoute,
];

RouteBase get $setupRoute => GoRouteData.$route(
  path: '/setup',
  hasOverriddenOnExit: false,
  factory: $SetupRoute._fromState,
);

mixin $SetupRoute on GoRouteData {
  static SetupRoute _fromState(GoRouterState state) => const SetupRoute();

  @override
  String get location => GoRouteData.$location('/setup');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $welcomeRoute => GoRouteData.$route(
  path: '/welcome',
  hasOverriddenOnExit: false,
  factory: $WelcomeRoute._fromState,
);

mixin $WelcomeRoute on GoRouteData {
  static WelcomeRoute _fromState(GoRouterState state) => const WelcomeRoute();

  @override
  String get location => GoRouteData.$location('/welcome');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $choiceRoute => GoRouteData.$route(
  path: '/start',
  hasOverriddenOnExit: false,
  factory: $ChoiceRoute._fromState,
  routes: [
    GoRouteData.$route(
      path: 'import',
      hasOverriddenOnExit: false,
      factory: $OnboardingImportRoute._fromState,
    ),
  ],
);

mixin $ChoiceRoute on GoRouteData {
  static ChoiceRoute _fromState(GoRouterState state) => const ChoiceRoute();

  @override
  String get location => GoRouteData.$location('/start');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $OnboardingImportRoute on GoRouteData {
  static OnboardingImportRoute _fromState(GoRouterState state) =>
      const OnboardingImportRoute();

  @override
  String get location => GoRouteData.$location('/start/import');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $appShellRoute => StatefulShellRouteData.$route(
  factory: $AppShellRouteExtension._fromState,
  branches: [
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/journal',
          hasOverriddenOnExit: false,
          factory: $JournalRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'log',
              hasOverriddenOnExit: false,
              factory: $LogIngestionRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'calendar',
              hasOverriddenOnExit: false,
              factory: $CalendarRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'experience/:id',
              hasOverriddenOnExit: false,
              factory: $ExperienceRoute._fromState,
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/substances',
          hasOverriddenOnExit: false,
          factory: $SubstancesRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'substance/:name',
              hasOverriddenOnExit: false,
              factory: $SubstanceRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'own/:id',
              hasOverriddenOnExit: false,
              factory: $OwnSubstanceRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'checker',
              hasOverriddenOnExit: false,
              factory: $InteractionCheckerRoute._fromState,
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/stats',
          hasOverriddenOnExit: false,
          factory: $StatsRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'substance/:substanceRef',
              hasOverriddenOnExit: false,
              factory: $StatsSubstanceRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'class/:groupId',
              hasOverriddenOnExit: false,
              factory: $ToleranceClassRoute._fromState,
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/guides',
          hasOverriddenOnExit: false,
          factory: $GuidesRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: ':guideId',
              hasOverriddenOnExit: false,
              factory: $GuideRoute._fromState,
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      routes: [
        GoRouteData.$route(
          path: '/settings',
          hasOverriddenOnExit: false,
          factory: $SettingsRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'custom-units',
              hasOverriddenOnExit: false,
              factory: $CustomUnitsRoute._fromState,
              routes: [
                GoRouteData.$route(
                  path: 'new',
                  hasOverriddenOnExit: false,
                  factory: $NewCustomUnitRoute._fromState,
                ),
              ],
            ),
            GoRouteData.$route(
              path: 'reminders',
              hasOverriddenOnExit: false,
              factory: $RemindersRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'export',
              hasOverriddenOnExit: false,
              factory: $ExportRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'import',
              hasOverriddenOnExit: false,
              factory: $ImportRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'licenses',
              hasOverriddenOnExit: false,
              factory: $LicensesRoute._fromState,
            ),
          ],
        ),
      ],
    ),
  ],
);

extension $AppShellRouteExtension on AppShellRoute {
  static AppShellRoute _fromState(GoRouterState state) => const AppShellRoute();
}

mixin $JournalRoute on GoRouteData {
  static JournalRoute _fromState(GoRouterState state) => const JournalRoute();

  @override
  String get location => GoRouteData.$location('/journal');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $LogIngestionRoute on GoRouteData {
  static LogIngestionRoute _fromState(GoRouterState state) =>
      const LogIngestionRoute();

  @override
  String get location => GoRouteData.$location('/journal/log');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $CalendarRoute on GoRouteData {
  static CalendarRoute _fromState(GoRouterState state) => const CalendarRoute();

  @override
  String get location => GoRouteData.$location('/journal/calendar');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ExperienceRoute on GoRouteData {
  static ExperienceRoute _fromState(GoRouterState state) =>
      ExperienceRoute(id: state.pathParameters['id']!);

  ExperienceRoute get _self => this as ExperienceRoute;

  @override
  String get location => GoRouteData.$location(
    '/journal/experience/${Uri.encodeComponent(_self.id)}',
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $SubstancesRoute on GoRouteData {
  static SubstancesRoute _fromState(GoRouterState state) =>
      const SubstancesRoute();

  @override
  String get location => GoRouteData.$location('/substances');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $SubstanceRoute on GoRouteData {
  static SubstanceRoute _fromState(GoRouterState state) =>
      SubstanceRoute(name: state.pathParameters['name']!);

  SubstanceRoute get _self => this as SubstanceRoute;

  @override
  String get location => GoRouteData.$location(
    '/substances/substance/${Uri.encodeComponent(_self.name)}',
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $OwnSubstanceRoute on GoRouteData {
  static OwnSubstanceRoute _fromState(GoRouterState state) =>
      OwnSubstanceRoute(id: state.pathParameters['id']!);

  OwnSubstanceRoute get _self => this as OwnSubstanceRoute;

  @override
  String get location =>
      GoRouteData.$location('/substances/own/${Uri.encodeComponent(_self.id)}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $InteractionCheckerRoute on GoRouteData {
  static InteractionCheckerRoute _fromState(GoRouterState state) =>
      InteractionCheckerRoute(
        substance: state.uri.queryParameters['substance'],
      );

  InteractionCheckerRoute get _self => this as InteractionCheckerRoute;

  @override
  String get location => GoRouteData.$location(
    '/substances/checker',
    queryParams: {if (_self.substance != null) 'substance': _self.substance},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $StatsRoute on GoRouteData {
  static StatsRoute _fromState(GoRouterState state) => const StatsRoute();

  @override
  String get location => GoRouteData.$location('/stats');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $StatsSubstanceRoute on GoRouteData {
  static StatsSubstanceRoute _fromState(GoRouterState state) =>
      StatsSubstanceRoute(
        substanceRef: state.pathParameters['substanceRef']!,
        consumer: state.uri.queryParameters['consumer'],
      );

  StatsSubstanceRoute get _self => this as StatsSubstanceRoute;

  @override
  String get location => GoRouteData.$location(
    '/stats/substance/${Uri.encodeComponent(_self.substanceRef)}',
    queryParams: {if (_self.consumer != null) 'consumer': _self.consumer},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ToleranceClassRoute on GoRouteData {
  static ToleranceClassRoute _fromState(GoRouterState state) =>
      ToleranceClassRoute(
        groupId: state.pathParameters['groupId']!,
        consumer: state.uri.queryParameters['consumer'],
      );

  ToleranceClassRoute get _self => this as ToleranceClassRoute;

  @override
  String get location => GoRouteData.$location(
    '/stats/class/${Uri.encodeComponent(_self.groupId)}',
    queryParams: {if (_self.consumer != null) 'consumer': _self.consumer},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $GuidesRoute on GoRouteData {
  static GuidesRoute _fromState(GoRouterState state) => const GuidesRoute();

  @override
  String get location => GoRouteData.$location('/guides');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $GuideRoute on GoRouteData {
  static GuideRoute _fromState(GoRouterState state) =>
      GuideRoute(guideId: state.pathParameters['guideId']!);

  GuideRoute get _self => this as GuideRoute;

  @override
  String get location =>
      GoRouteData.$location('/guides/${Uri.encodeComponent(_self.guideId)}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $SettingsRoute on GoRouteData {
  static SettingsRoute _fromState(GoRouterState state) => const SettingsRoute();

  @override
  String get location => GoRouteData.$location('/settings');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $CustomUnitsRoute on GoRouteData {
  static CustomUnitsRoute _fromState(GoRouterState state) =>
      const CustomUnitsRoute();

  @override
  String get location => GoRouteData.$location('/settings/custom-units');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NewCustomUnitRoute on GoRouteData {
  static NewCustomUnitRoute _fromState(GoRouterState state) =>
      const NewCustomUnitRoute();

  @override
  String get location => GoRouteData.$location('/settings/custom-units/new');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $RemindersRoute on GoRouteData {
  static RemindersRoute _fromState(GoRouterState state) =>
      const RemindersRoute();

  @override
  String get location => GoRouteData.$location('/settings/reminders');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ExportRoute on GoRouteData {
  static ExportRoute _fromState(GoRouterState state) => const ExportRoute();

  @override
  String get location => GoRouteData.$location('/settings/export');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ImportRoute on GoRouteData {
  static ImportRoute _fromState(GoRouterState state) => const ImportRoute();

  @override
  String get location => GoRouteData.$location('/settings/import');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $LicensesRoute on GoRouteData {
  static LicensesRoute _fromState(GoRouterState state) => const LicensesRoute();

  @override
  String get location => GoRouteData.$location('/settings/licenses');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}
