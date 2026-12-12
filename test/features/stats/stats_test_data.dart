// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

import '../substances/presentation/screen_dataset.dart';

/// The instant the stats tests run at: 11 December 2026, 12:00 UTC, a
/// Friday (13:00 in Madrid).
final statsNow = DateTime.utc(2026, 12, 11, 12);

/// The UUIDv7 a test number stands for.
String statsId(int number) =>
    '019ad2a0-0000-7000-8000-${number.toString().padLeft(12, '0')}';

/// The custom substance of the test journal.
final customHerb = CustomSubstance(id: statsId(900), name: 'Herb', units: 'g');

/// The custom unit of the test journal, for [customHerb].
final spoon = CustomUnit(
  id: statsId(901),
  substanceRef: customHerb.id,
  name: 'Spoon',
  unit: 'g',
  createdAt: DateTime.utc(2026),
);

/// [screenDataset], with recovery times for Ayahuasca (half 7 days, zero 14
/// to 21 days), so that MDMA has a cross-tolerance contribution, and an
/// MDMA zero time of 2 to 3 months, so that it has an uncertain window.
final SubstanceDataset statsDataset = SubstanceDataset(
  schemaVersion: screenDataset.schemaVersion,
  datasetVersion: screenDataset.datasetVersion,
  attribution: screenDataset.attribution,
  categories: screenDataset.categories,
  interactionGroups: screenDataset.interactionGroups,
  crossToleranceGroups: screenDataset.crossToleranceGroups,
  substances: [
    for (final s in screenDataset.substances)
      if (s.name == 'MDMA')
        _withTolerance(
          s,
          const Tolerance(
            full: 'with prolonged and repeated use',
            half: ToleranceTime(text: '1 month', min: 43200, max: 43200),
            zero: ToleranceTime(text: '2 - 3 months', min: 86400, max: 129600),
          ),
        )
      else if (s.name == 'Ayahuasca')
        Substance(
          name: s.name,
          aliases: s.aliases,
          url: s.url,
          summary: s.summary,
          categories: s.categories,
          classes: s.classes,
          roas: s.roas,
          tolerance: const Tolerance(
            full: 'almost immediately after ingestion',
            half: ToleranceTime(text: '1 week', min: 10080, max: 10080),
            zero: ToleranceTime(text: '2 - 3 weeks', min: 20160, max: 30240),
          ),
          crossTolerances: s.crossTolerances,
          interactions: s.interactions,
          toxicities: s.toxicities,
          saferUse: s.saferUse,
        )
      else
        s,
  ],
);

Substance _withTolerance(Substance s, Tolerance tolerance) => Substance(
  name: s.name,
  aliases: s.aliases,
  url: s.url,
  summary: s.summary,
  categories: s.categories,
  classes: s.classes,
  roas: s.roas,
  tolerance: tolerance,
  crossTolerances: s.crossTolerances,
  interactions: s.interactions,
  toxicities: s.toxicities,
  saferUse: s.saferUse,
);

/// An ingestion of the test journal, oral, by default in Madrid.
Ingestion statsIngestion(
  int id,
  String substance,
  DateTime startAt, {
  int experience = 1,
  double? dose,
  String units = 'mg',
  bool isEstimate = false,
  String zoneId = 'Europe/Madrid',
  String? consumer,
  bool isPlanned = false,
  String? customUnitId,
}) => Ingestion(
  id: statsId(id),
  experienceId: statsId(1000 + experience),
  substanceRef: substance,
  route: const DatasetRoute(AdministrationRoute.oral),
  units: units,
  dose: dose,
  isEstimate: isEstimate,
  startAt: startAt,
  zoneId: zoneId,
  consumerName: consumer,
  isPlanned: isPlanned,
  customUnitId: customUnitId,
);

/// The test journal: MDMA (a redose, an estimate, an unknown dose, a dose
/// in grams), Ayahuasca in mL, the custom Herb in grams and in a custom
/// unit, Ketamine (no recovery times), a companion's dose and a planned
/// one, which never count.
final List<Ingestion> statsIngestions = [
  statsIngestion(
    1,
    'MDMA',
    DateTime.utc(2026, 6, 15, 20),
    dose: 0.1,
    units: 'g',
  ),
  statsIngestion(2, 'MDMA', DateTime.utc(2026, 10, 1, 21), experience: 2),
  statsIngestion(
    3,
    'MDMA',
    DateTime.utc(2026, 11, 20, 22),
    experience: 3,
    dose: 120,
    isEstimate: true,
  ),
  statsIngestion(
    4,
    'Ayahuasca',
    DateTime.utc(2026, 11, 28, 19),
    experience: 4,
    dose: 150,
    units: 'mL',
  ),
  statsIngestion(
    5,
    'MDMA',
    DateTime.utc(2026, 12, 10, 22),
    experience: 5,
    dose: 100,
  ),
  statsIngestion(
    6,
    'MDMA',
    DateTime.utc(2026, 12, 11, 0, 30),
    experience: 5,
    dose: 50,
  ),
  statsIngestion(
    7,
    customHerb.id,
    DateTime.utc(2026, 12, 2, 18),
    experience: 6,
    dose: 3,
    units: 'g',
  ),
  statsIngestion(
    8,
    customHerb.id,
    DateTime.utc(2026, 12, 3, 18),
    experience: 7,
    dose: 2,
    units: 'g',
    customUnitId: spoon.id,
  ),
  statsIngestion(
    9,
    'Ketamine',
    DateTime.utc(2026, 12, 6, 23),
    experience: 8,
    dose: 40,
  ),
  statsIngestion(
    10,
    'MDMA',
    DateTime.utc(2026, 12, 5, 22),
    experience: 9,
    dose: 80,
    consumer: 'Alex',
  ),
  statsIngestion(
    11,
    'MDMA',
    DateTime.utc(2026, 12, 12, 22),
    experience: 10,
    dose: 100,
    isPlanned: true,
  ),
];

/// A device zone reader that always answers [zone].
final class FixedDeviceTimeZone implements DeviceTimeZone {
  /// Creates the reader.
  const new([this.zone = const DeviceZone('Europe/Madrid')]);

  /// The zone it answers.
  final DeviceZone zone;

  @override
  Future<DeviceZone> current() async => zone;
}

/// A device zone reader whose [zone] a test changes, which counts its
/// [reads].
final class ChangingDeviceTimeZone implements DeviceTimeZone {
  /// Creates the reader at [zone].
  new(this.zone);

  /// The zone it answers now.
  DeviceZone zone;

  /// How many times the zone was read.
  int reads = 0;

  @override
  Future<DeviceZone> current() async {
    reads++;
    return zone;
  }
}

/// The overrides that serve [ingestions] (the test journal by default) with
/// [problems] through the journal providers, at [statsNow] in Madrid. With
/// [failure], the ingestion read fails instead.
List<Override> statsOverrides({
  List<Ingestion>? ingestions,
  List<ReadProblem> problems = const [],
  Object? failure,
  Stream<JournalRead<Ingestion>>? ingestionStream,
  Object? customUnitsFailure,
  Object? companionsFailure,
  List<String> companions = const ['Alex'],
  Clock? clock,
  DeviceZone zone = const DeviceZone('Europe/Madrid'),
  DeviceTimeZone? deviceTimeZone,
}) => [
  allIngestionsProvider.overrideWith(
    (ref) =>
        ingestionStream ??
        (failure != null
            ? Stream.error(failure)
            : Stream.value(
                JournalRead(ingestions ?? statsIngestions, problems),
              )),
  ),
  customSubstancesProvider.overrideWith(
    (ref) => Stream.value(JournalRead([customHerb])),
  ),
  customUnitsProvider.overrideWith(
    (ref) => customUnitsFailure != null
        ? Stream.error(customUnitsFailure)
        : Stream.value(JournalRead([spoon])),
  ),
  companionNamesProvider.overrideWith(
    (ref) => companionsFailure != null
        ? Stream.error(companionsFailure)
        : Stream.value(companions),
  ),
  clockProvider.overrideWithValue(clock ?? FixedClock(statsNow)),
  deviceTimeZoneProvider.overrideWithValue(
    deviceTimeZone ?? FixedDeviceTimeZone(zone),
  ),
];
