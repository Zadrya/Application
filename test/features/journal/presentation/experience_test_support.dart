// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/theme/night_palette.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/experience_repository.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/navigation/app_shell.dart';
import 'package:zadrya/navigation/routes.dart';

import '../../../pump_app.dart';
import 'log_test_support.dart';

/// What [seedExperience] stored.
typedef Seeded = ({String experienceId, String firstId, String plannedId});

/// Stores an experience for the screen's tests: MDMA 120 mg two hours ago
/// and a planned 40 mg redose in an hour, both mine, plus a companion's
/// estimated 60 mg ± 10 and an unknown dose; with a title, location, notes,
/// and, when [withExtras], a rating, a timed note, and the stomach fullness
/// and notes of the first dose.
Future<Seeded> seedExperience(
  WidgetTester tester,
  AppDatabase db, {
  bool withExtras = true,
}) async {
  final seeded = await tester.runAsync(() async {
    // Two of the doses start together, and then the id decides the order: one
    // millisecond apart, the ids always sort as the doses were logged.
    var idTime = logNow;
    final ingestions = IngestionRepository(
      database: db,
      clock: FixedClock(logNow),
      ids: UuidV7(
        clock: () => idTime = idTime.add(const Duration(milliseconds: 1)),
      ),
    );
    final experiences = ExperienceRepository(db);
    IngestionDraft mdma(
      Duration offset, {
      double? dose,
      bool planned = false,
      String? consumer,
      bool estimate = false,
      double? deviation,
      String? stomach,
      String notes = '',
    }) => IngestionDraft(
      substanceRef: 'MDMA',
      route: const DatasetRoute(AdministrationRoute.oral),
      units: 'mg',
      dose: dose,
      startAt: logNow.add(offset),
      zoneId: 'Europe/Madrid',
      isPlanned: planned,
      consumerName: consumer,
      isEstimate: estimate,
      estimateDeviation: deviation,
      stomach: stomach,
      notes: notes,
    );
    final first = await ingestions.log(
      mdma(
        const Duration(hours: -2),
        dose: 120,
        stomach: withExtras ? 'half_full' : null,
        notes: withExtras ? '\nTested first.\n\n' : '',
      ),
    );
    final experienceId = first.ingestion.experienceId;
    final planned = await ingestions.log(
      mdma(const Duration(hours: 1), dose: 40, planned: true),
    );
    await ingestions.log(
      mdma(
        const Duration(hours: -2),
        dose: 60,
        consumer: 'Alex',
        estimate: true,
        deviation: 10,
      ),
    );
    await ingestions.log(mdma(const Duration(hours: -1)));
    await experiences.updateDetails(
      experienceId,
      title: 'Night at home',
      locationText: 'Home',
      notes: 'Calm evening.',
    );
    if (withExtras) {
      await experiences.addRating(
        experienceId,
        at: logNow.subtract(const Duration(minutes: 30)),
        option: ShulginOption.twoPlus,
      );
      await experiences.addTimedNote(
        experienceId,
        at: logNow.subtract(const Duration(minutes: 45)),
        text: 'Drank water',
        colorArgb: NightPalette.blue.toARGB32(),
      );
    }
    return (
      experienceId: experienceId,
      firstId: first.ingestion.id,
      plannedId: planned.ingestion.id,
    );
  });
  return seeded!;
}

/// Starts the app over [db] and opens the experience [id], with [zone] as
/// the device's zone (Madrid when not given).
Future<void> openExperience(
  WidgetTester tester,
  AppDatabase db,
  String id, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  DeviceTimeZone? zone,
  SubstanceDataset Function()? readDataset,
  List<Override> overrides = const [],
  Clock? clock,
  bool settle = true,
}) async {
  await pumpApp(
    tester,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    dataset: logDataset,
    readDataset: readDataset,
    overrides: [
      ...overrides,
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(clock ?? FixedClock(logNow)),
      deviceTimeZoneProvider.overrideWithValue(zone ?? MadridZone()),
    ],
  );
  ExperienceRoute(id: id).go(tester.element(find.byType(AppShell)));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // A progress indicator never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
}
