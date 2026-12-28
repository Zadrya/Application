// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';

/// The current time of the logging tests.
final logNow = DateTime.utc(2026, 12, 11, 12);

/// A small dataset for the logging form's tests, so that they do not change
/// when the bundled dataset is updated: MDMA with full oral doses and
/// durations and a dangerous MAOIs group, Phenelzine in that group,
/// Ketamine without any interaction data, Cannabis with routes in different
/// units, and a substance without routes.
final SubstanceDataset logDataset = SubstanceDataset(
  schemaVersion: SemanticVersion.parse('1.0.0'),
  datasetVersion: SemanticVersion.parse('1.0.0'),
  attribution: const [],
  categories: const [],
  interactionGroups: const [
    SubstanceGroup(id: 'maois', name: 'MAOIs', members: ['Phenelzine']),
  ],
  crossToleranceGroups: const [],
  substances: [
    _substance(
      'MDMA',
      aliases: const ['Molly'],
      roas: const [
        Roa(
          route: AdministrationRoute.oral,
          dose: Dose(
            units: 'mg',
            thresholdMin: 20,
            lightMin: 40,
            commonMin: 75,
            strongMin: 140,
            heavyMin: 180,
          ),
          duration: PhaseDurations(
            onset: DurationRange(min: 20, max: 60),
            comeup: DurationRange(min: 15, max: 30),
            peak: DurationRange(min: 90, max: 150),
            offset: DurationRange(min: 60, max: 120),
          ),
        ),
        Roa(
          route: AdministrationRoute.insufflated,
          dose: Dose(units: 'mg', thresholdMin: 10, commonMin: 50),
        ),
      ],
      interactions: const Interactions(
        dangerous: [GroupTarget('maois')],
        unsafe: [],
        uncertain: [SubstanceTarget('Caffeine')],
      ),
    ),
    _substance(
      'Phenelzine',
      roas: const [
        Roa(
          route: AdministrationRoute.oral,
          dose: Dose(units: 'mg', commonMin: 15),
        ),
      ],
      interactions: const Interactions(
        dangerous: [SubstanceTarget('MDMA')],
        unsafe: [],
        uncertain: [],
      ),
    ),
    _substance(
      'Ketamine',
      roas: const [Roa(route: AdministrationRoute.insufflated)],
      interactions: const Interactions(
        dangerous: [],
        unsafe: [],
        uncertain: [],
      ),
    ),
    _substance(
      'Cannabis',
      roas: const [
        Roa(
          route: AdministrationRoute.oral,
          dose: Dose(units: 'mg THC', commonMin: 10),
        ),
        Roa(
          route: AdministrationRoute.smoked,
          dose: Dose(units: 'mg', commonMin: 50),
        ),
      ],
      interactions: const Interactions(
        dangerous: [],
        unsafe: [],
        uncertain: [],
      ),
    ),
    _substance(
      'Caffeine',
      roas: const [],
      interactions: const Interactions(
        dangerous: [],
        unsafe: [],
        uncertain: [SubstanceTarget('MDMA')],
      ),
    ),
  ],
);

Substance _substance(
  String name, {
  required List<Roa> roas,
  required Interactions interactions,
  List<String> aliases = const [],
}) => Substance(
  name: name,
  aliases: aliases,
  url: 'https://psychonautwiki.org/wiki/$name',
  categories: const [],
  classes: const SubstanceClasses(psychoactive: [], chemical: []),
  roas: roas,
  crossTolerances: const [],
  interactions: interactions,
  toxicities: const [],
);

/// Chooses [route] in the open form, by its name with or without its "no dose
/// data" mark. The form chooses none for a substance never logged with several
/// routes in the data, or none.
Future<void> chooseRoute(WidgetTester tester, String route) async {
  final field = find.byType(DropdownButtonFormField<IngestionRoute>);
  await tester.tap(field);
  await tester.pumpAndSettle();
  // The menu opens at the route chosen: the first ones can be above it.
  if (find.textContaining(route).evaluate().isEmpty) {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 1000));
    await tester.pumpAndSettle();
  }
  // A route of the user is the last one, below what the menu shows.
  if (find.textContaining(route).evaluate().isEmpty) {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -1000));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.textContaining(route).last);
  await tester.pumpAndSettle();
}

/// A device in Madrid.
final class MadridZone implements DeviceTimeZone {
  @override
  Future<DeviceZone> current() async => const DeviceZone('Europe/Madrid');
}

/// The overrides that give the logging form [database], a clock at
/// [logNow] and a device in Madrid; [logDataset] goes to `pumpApp`.
List<Override> logOverrides(
  AppDatabase database, {
  DateTime? now,
  FixedClock? clock,
}) => [
  appDatabaseProvider.overrideWithValue(database),
  clockProvider.overrideWithValue(clock ?? FixedClock(now ?? logNow)),
  deviceTimeZoneProvider.overrideWithValue(MadridZone()),
];

/// Unmounts the app, so that its database stream queries close while the
/// test still runs: drift closes them on a zero-length timer, which a test
/// must not leave pending.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}
