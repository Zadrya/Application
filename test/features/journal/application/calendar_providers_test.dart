// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/calendar_providers.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';

import '../../substances/presentation/screen_dataset.dart';
import '../data/journal_test_support.dart';
import '../domain/fixture_ingestions.dart';

final class FixedDeviceTimeZone implements DeviceTimeZone {
  const new(this.zone);

  final DeviceZone zone;

  @override
  Future<DeviceZone> current() async => zone;
}

/// The first value of an auto-disposed provider, kept alive while read.
Future<T> first<T>(
  ProviderContainer container,
  ProviderListenable<Future<T>> provider,
) {
  final subscription = container.listen(provider, (_, _) {});
  addTearDown(subscription.close);
  return subscription.read();
}

int ms(String instant) => DateTime.parse(instant).millisecondsSinceEpoch;

String dateKey(DateTime date) => date.toIso8601String().substring(0, 10);

void main() {
  setUpAll(initializeTimeZoneDatabase);

  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  ProviderContainer containerWith(
    List<Override> overrides, {
    DateTime? now,
    DeviceZone zone = const DeviceZone('Europe/Madrid'),
  }) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          FixedClock(now ?? DateTime.utc(2026, 12, 11, 12)),
        ),
        deviceTimeZoneProvider.overrideWithValue(FixedDeviceTimeZone(zone)),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> seed() async {
    await insertRawExperience(db, uuid('e1'));
    // 22:30 in Madrid: MDMA (oral) lasts up to 6 h in the screen dataset.
    await insertRawIngestion(
      db,
      id: uuid('i1'),
      experienceId: uuid('e1'),
      substanceRef: 'MDMA',
      startAt: ms('2026-12-05T21:30:00Z'),
    );
    await insertRawIngestion(
      db,
      id: uuid('i2'),
      experienceId: uuid('e1'),
      startAt: ms('2026-12-05T21:00:00Z'),
      consumerName: 'Alex',
    );
  }

  Map<String, List<Object>> daysWithData(CalendarMonth month) => {
    for (final day in month.days.where((d) => d.experiences.isNotEmpty))
      dateKey(day.date): [
        ...day.substances,
        for (final e in day.experiences) e.isContinuation,
      ],
  };

  /// December 2026 once the source is loaded: the grid is synchronous over
  /// it.
  Future<CalendarMonth> december(
    ProviderContainer container, [
    CalendarFilter? filter,
  ]) async {
    await first(container, calendarSourceProvider.future);
    final provider = calendarMonthGridProvider(
      year: 2026,
      month: 12,
      firstWeekday: DateTime.monday,
      filter: filter ?? CalendarFilter(),
    );
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    return subscription.read();
  }

  test('a dose whose effects pass midnight shows on the next day as a '
      'continuation (docs/adr/0021-calendar-aggregation.md)', () async {
    await seed();
    final container = containerWith([
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
    ]);
    final source = await first(container, calendarSourceProvider.future);
    expect(source.durationsUnavailable, isFalse);
    expect(source.substances, ['Caffeine', 'MDMA']);
    expect(source.companions, ['Alex']);
    final month = await december(container);
    expect(daysWithData(month), {
      '2026-12-05': ['Caffeine', 'MDMA', false],
      '2026-12-06': ['MDMA', true],
    });
  });

  test('the filter is applied to the month', () async {
    await seed();
    final container = containerWith([
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
    ]);
    final month = await december(
      container,
      CalendarFilter(consumers: const {'Alex'}),
    );
    expect(daysWithData(month), {
      '2026-12-05': ['Caffeine', false],
    });
  });

  test('a dataset that cannot be read keeps each dose on its own day, and '
      'says so', () async {
    await seed();
    final container = containerWith([
      activeDatasetProvider.overrideWith(
        (ref) async => throw StateError('unreadable'),
      ),
    ]);
    final source = await first(container, calendarSourceProvider.future);
    expect(source.durationsUnavailable, isTrue);
    final month = await december(container);
    expect(daysWithData(month), {
      '2026-12-05': ['Caffeine', 'MDMA', false],
    });
  });

  test('a journal that cannot be read fails the month instead of showing '
      'it empty', () async {
    final container = containerWith([
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
      allIngestionsProvider.overrideWith(
        (ref) => Stream.error(StateError('unreadable')),
      ),
    ]);
    await expectLater(december(container), throwsA(isA<StateError>()));
  });

  test('rows the journal skips are reported with the month', () async {
    await seed();
    await insertRawIngestion(
      db,
      id: uuid('i3'),
      experienceId: uuid('e1'),
      route: ' ',
      startAt: ms('2026-12-05T20:00:00Z'),
    );
    final container = containerWith([
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
    ]);
    final source = await first(container, calendarSourceProvider.future);
    expect(source.problems, [
      SkippedRow(JournalTable.ingestion, uuid('i3'), SkipReason.blankRoute),
    ]);
    expect(source.ingestions, hasLength(2));
  });

  // Hosts run anywhere from UTC-11 to UTC+11 (CI and Docker in UTC): at
  // 12:00 UTC every one of them is on December 11, so a local fallback
  // gives that date on any host, while Kiritimati (UTC+14) is already on
  // the 12th and Pago Pago (UTC-11) at 10:00 UTC still on the 10th.
  test('an ingestion whose zone could not be read flags its day', () async {
    await insertRawExperience(db, uuid('e1'));
    await insertRawIngestion(
      db,
      id: uuid('i1'),
      experienceId: uuid('e1'),
      startAt: ms('2026-12-03T12:00:00Z'),
      tz: 'not a zone',
    );
    final container = containerWith([
      activeDatasetProvider.overrideWith((ref) async => screenDataset),
    ]);
    final source = await first(container, calendarSourceProvider.future);
    expect(source.zoneUnreadable, {uuid('i1')});
    final month = await december(container);
    final day = month.days.firstWhere(
      (d) => d.date == DateTime.utc(2026, 12, 3),
    );
    expect(day.hasUnresolvedZone, isTrue);
    expect(month.unresolvedZones, isEmpty);
  });

  group('today', () {
    Future<DateTime> today(String instant, DeviceZone zone) async {
      final container = containerWith(
        [],
        now: DateTime.parse(instant),
        zone: zone,
      );
      await first(container, currentDeviceZoneProvider.future);
      final date = container.read(calendarTodayProvider);
      return date;
    }

    test('is the date in the device zone, east', () async {
      expect(
        await today(
          '2026-12-11T12:00:00Z',
          const DeviceZone('Pacific/Kiritimati'),
        ),
        DateTime.utc(2026, 12, 12),
      );
    });

    test('is the date in the device zone, west', () async {
      expect(
        await today(
          '2026-12-11T10:00:00Z',
          const DeviceZone('Pacific/Pago_Pago'),
        ),
        DateTime.utc(2026, 12, 10),
      );
    });

    test('with the UTC fallback is the local date, not the UTC one', () async {
      expect(
        await today('2026-12-11T12:00:00Z', DeviceZone.utcFallback),
        DateTime.utc(2026, 12, 11),
      );
    });

    test('with any fallback zone is the local date', () async {
      expect(
        await today(
          '2026-12-11T12:00:00Z',
          const DeviceZone('Pacific/Kiritimati', isFallback: true),
        ),
        DateTime.utc(2026, 12, 11),
      );
    });

    test('in a zone the database does not know is the local date', () async {
      expect(
        await today('2026-12-11T12:00:00Z', const DeviceZone('Mars/Olympus')),
        DateTime.utc(2026, 12, 11),
      );
    });
  });

  test('experiences and custom substance names are indexed by id', () async {
    await seed();
    final container = containerWith([]);
    final experiences = await first(
      container,
      calendarExperiencesProvider.future,
    );
    expect(experiences.byId.keys, [uuid('e1')]);
    expect(experiences.isComplete, isTrue);
    final custom = await container
        .read(customSubstanceRepositoryProvider)
        .createSubstance(name: 'House blend', units: 'mg');
    final names = await first(container, calendarCustomNamesProvider.future);
    expect(names.byId, {custom.id: 'House blend'});
    expect(names.isComplete, isTrue);
  });

  test('experiences that cannot be read make the lookup incomplete', () async {
    await seed();
    // An instant out of range: the mapper skips the row (ADR 0026).
    await insertRawExperience(db, uuid('e2'), createdAt: 9000000000000000000);
    final container = containerWith([]);
    final experiences = await first(
      container,
      calendarExperiencesProvider.future,
    );
    expect(experiences.isComplete, isFalse);
    expect(experiences.byId.keys, [uuid('e1')]);
  });
}
