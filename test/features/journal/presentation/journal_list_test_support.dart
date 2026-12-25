// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/surfaces/data/live_display_port.dart';

import '../../../pump_app.dart';
import 'calendar_test_support.dart';

export 'calendar_test_support.dart' show calendarDatabase, calendarNow, testId;

/// Inserts an experience with its sort time, as the data layer keeps it.
Future<String> addListExperience(
  AppDatabase db,
  int n, {
  required String sortAt,
  String title = '',
  String location = '',
  String notes = '',
  bool favorite = false,
}) async {
  final id = testId('e', n);
  await db
      .into(db.experiences)
      .insert(
        ExperiencesCompanion.insert(
          id: id,
          title: Value(title),
          locationText: Value(location),
          notes: Value(notes),
          isFavorite: Value(favorite),
          createdAt: 0,
          sortAt: DateTime.parse(sortAt).millisecondsSinceEpoch,
        ),
      );
  return id;
}

var _ingestions = 0;

/// Inserts an ingestion.
Future<void> addListIngestion(
  AppDatabase db,
  String experienceId,
  String substance,
  String startAt, {
  String zone = 'Europe/Madrid',
  bool planned = false,
  String notes = '',
}) => db
    .into(db.ingestions)
    .insert(
      IngestionsCompanion.insert(
        id: testId('d', ++_ingestions),
        experienceId: experienceId,
        substanceRef: substance,
        route: 'oral',
        units: 'mg',
        startAt: DateTime.parse(startAt).millisecondsSinceEpoch,
        tz: zone,
        isPlanned: Value(planned),
        notes: Value(notes),
      ),
    );

/// Inserts a custom substance; a blank [name] cannot be read back.
Future<String> addCustomSubstance(AppDatabase db, int n, String name) async {
  final id = testId('c', n);
  await db
      .into(db.customSubstances)
      .insert(
        CustomSubstancesCompanion.insert(id: id, name: name, units: 'mg'),
      );
  return id;
}

/// The journal the goldens and most tests show: a favorite from November
/// pinned above three December experiences, a planned redose, a custom
/// substance and an untitled experience.
Future<void> seedJournal(AppDatabase db) async {
  final night = await addListExperience(
    db,
    1,
    sortAt: '2026-12-05T21:00:00Z',
    title: 'Night out',
    location: 'Café Sur',
    notes: 'Met friends',
  );
  await addListIngestion(db, night, 'Caffeine', '2026-12-05T21:00:00Z');
  await addListIngestion(db, night, 'MDMA', '2026-12-05T21:30:00Z');
  await addListIngestion(
    db,
    night,
    'MDMA',
    '2026-12-06T00:00:00Z',
    planned: true,
  );
  final untitled = await addListExperience(
    db,
    2,
    sortAt: '2026-12-08T08:00:00Z',
  );
  await addListIngestion(
    db,
    untitled,
    'Ketamine',
    '2026-12-08T08:00:00Z',
    zone: 'America/New_York',
  );
  final lotus = await addCustomSubstance(db, 1, 'Blue Lotus tea');
  final ceremony = await addListExperience(
    db,
    3,
    sortAt: '2026-11-20T18:00:00Z',
    title: 'Ayahuasca ceremony',
    notes: 'Ñandú retreat',
    favorite: true,
  );
  await addListIngestion(db, ceremony, 'Ayahuasca', '2026-11-20T18:00:00Z');
  await addListIngestion(db, ceremony, lotus, '2026-11-20T19:00:00Z');
  final quiet = await addListExperience(
    db,
    4,
    sortAt: '2026-12-02T20:00:00Z',
    title: 'Quiet evening',
  );
  await addListIngestion(
    db,
    quiet,
    'Kava',
    '2026-12-02T20:00:00Z',
    notes: 'Felt calm',
  );
}

/// Rows the journal cannot read back: an experience with an uppercase
/// identifier, a custom substance without a name, and an ingestion whose
/// zone is not an IANA identifier (read as UTC).
Future<void> seedProblems(AppDatabase db) async {
  await db
      .into(db.experiences)
      .insert(
        ExperiencesCompanion.insert(
          id: testId('e', 99).toUpperCase(),
          createdAt: 0,
          sortAt: 0,
        ),
      );
  final nameless = await addCustomSubstance(db, 2, ' ');
  final odd = await addListExperience(
    db,
    5,
    sortAt: '2026-12-10T12:00:00Z',
    title: 'Odd zone',
  );
  await addListIngestion(
    db,
    odd,
    nameless,
    '2026-12-10T12:00:00Z',
    zone: 'not a zone',
  );
}

/// Pumps the app over [db] at [calendarNow] on the Journal tab, on a
/// surface tall enough for the list unless the test set its own.
Future<void> pumpJournal(
  WidgetTester tester,
  AppDatabase db, {
  Locale locale = const Locale('en', 'US'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  LiveDisplayPort liveDisplay = const NoLiveDisplay(),
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  if (tester.view.physicalSize == const Size(2400, 1800)) {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
  }
  await pumpApp(
    tester,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    settle: settle,
    liveDisplay: liveDisplay,
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(FixedClock(calendarNow)),
      deviceTimeZoneProvider.overrideWithValue(const _Madrid()),
      ...overrides,
    ],
  );
  // Unmount before the database closes: drift closes its stream queries on
  // a zero-length timer, which only runs while the test pumps.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}

final class _Madrid implements DeviceTimeZone {
  const new();

  @override
  Future<DeviceZone> current() async => const DeviceZone('Europe/Madrid');
}
