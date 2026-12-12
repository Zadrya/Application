// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';

import '../../onboarding/fake_initialization_ports.dart';
import '../data/journal_test_support.dart';

final now = DateTime.utc(2026, 12, 1, 12);

final class FakeDeviceTimeZone implements DeviceTimeZone {
  @override
  Future<DeviceZone> current() async => const DeviceZone('Europe/Madrid');
}

IngestionDraft draft(DateTime startAt) => IngestionDraft(
  substanceRef: 'Caffeine',
  route: const DatasetRoute(AdministrationRoute.oral),
  units: 'mg',
  startAt: startAt,
  zoneId: 'Europe/Madrid',
);

/// The first value of an auto-disposed provider, kept alive while read.
Future<T> first<T>(
  ProviderContainer container,
  ProviderListenable<Future<T>> provider,
) {
  final subscription = container.listen(provider, (_, _) {});
  addTearDown(subscription.close);
  return subscription.read();
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(now)),
        deviceTimeZoneProvider.overrideWithValue(FakeDeviceTimeZone()),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('logging reads the grouping window setting', () async {
    await container
        .read(settingsRepositoryProvider)
        .write(SettingKey.groupingWindow, const Duration(hours: 1));
    final repository = container.read(ingestionRepositoryProvider);
    await repository.log(draft(now.subtract(const Duration(hours: 2))));
    final second = await repository.log(draft(now));
    expect(second.createdExperience, isTrue);
    expect(
      (await first(container, groupingWindowSettingProvider.future)).value,
      const Duration(hours: 1),
    );
  });

  test('every read has a stream provider over the repositories', () async {
    final logged = await container
        .read(ingestionRepositoryProvider)
        .log(draft(now), colorArgb: 0xFF000000);
    final experienceId = logged.ingestion.experienceId;
    await container
        .read(experienceRepositoryProvider)
        .addRating(experienceId, at: now, option: ShulginOption.plus);
    await container
        .read(experienceRepositoryProvider)
        .addTimedNote(experienceId, at: now, text: '', colorArgb: 0);
    await container
        .read(customSubstanceRepositoryProvider)
        .createUnit(substanceRef: 'Caffeine', name: 'cup', unit: 'cup');
    await container
        .read(customSubstanceRepositoryProvider)
        .createSubstance(name: 'Kava', units: 'g');

    expect(
      (await first(container, experiencesProvider.future)).items.single.id,
      experienceId,
    );
    expect(
      (await first(container, experienceProvider(experienceId).future)).items,
      hasLength(1),
    );
    expect(
      (await first(
        container,
        experienceIngestionsProvider(experienceId).future,
      )).items,
      [logged.ingestion],
    );
    expect((await first(container, allIngestionsProvider.future)).items, [
      logged.ingestion,
    ]);
    expect(
      (await first(
        container,
        experienceRatingsProvider(experienceId).future,
      )).items,
      hasLength(1),
    );
    expect(
      (await first(
        container,
        experienceTimedNotesProvider(experienceId).future,
      )).items,
      hasLength(1),
    );
    expect(
      (await first(container, customUnitsProvider.future)).items,
      hasLength(1),
    );
    expect(
      (await first(container, customSubstancesProvider.future)).items,
      hasLength(1),
    );
    expect(await first(container, substanceColorsProvider.future), {
      'Caffeine': 0xFF000000,
    });
    expect(await first(container, companionNamesProvider.future), isEmpty);
    expect(
      (await first(container, hideSubstanceNamesSettingProvider.future)).value,
      isFalse,
    );
    expect(
      (await first(container, timelineTimeModeSettingProvider.future)).value,
      TimelineTimeMode.clock,
    );
    expect(
      (await first(container, journalViewSettingProvider.future)).value,
      JournalView.list,
    );
    expect(
      await first(container, currentDeviceZoneProvider.future),
      const DeviceZone('Europe/Madrid'),
    );
  });

  test(
    'companion names are listed once per person, blank ones left out',
    () async {
      // Every reader compares names by the one rule (ADR 0038), so the shared
      // list shows one spelling per person and never a blank companion.
      String id(int n) =>
          '019ad2a0-0000-7000-8000-${n.toString().padLeft(12, '0')}';
      await insertRawExperience(db, id(100));
      for (final (index, name) in ['Alex', 'alex ', 'ALEX', '  '].indexed) {
        await insertRawIngestion(
          db,
          id: id(index),
          experienceId: id(100),
          consumerName: name,
        );
      }
      expect(await first(container, companionNamesProvider.future), ['ALEX']);
    },
  );

  test('the database is unavailable before the launch is ready', () {
    final launching = ProviderContainer(
      overrides: [
        initializationPortsProvider.overrideWithValue(
          FakeInitializationPorts(FakeDevice()),
        ),
      ],
    );
    addTearDown(launching.dispose);
    expect(
      () => launching.read(appDatabaseProvider),
      throwsA(predicate((error) => '$error'.contains('the launch is ready'))),
    );
  });

  test('the app clock and device zone are the platform ones', () {
    final plain = ProviderContainer();
    addTearDown(plain.dispose);
    expect(plain.read(clockProvider), isA<SystemClock>());
    expect(
      plain.read(deviceTimeZoneProvider),
      isA<MethodChannelDeviceTimeZone>(),
    );
  });
}
