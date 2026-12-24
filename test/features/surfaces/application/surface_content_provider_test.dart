// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/application/journal_providers.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/substances/application/substance_catalog.dart';
import 'package:zadrya/features/surfaces/application/surface_content_provider.dart';

import '../../journal/data/journal_test_support.dart';
import '../../journal/domain/fixture_ingestions.dart';
import '../../settings/settings_test_support.dart';
import '../../substances/presentation/screen_dataset.dart';
import 'provider_updates.dart';

const custom = '019ad2a0-0000-7000-8000-0000000000f1';
final taken = DateTime.utc(2026, 12, 5, 20);

final class _Reads extends ProviderObserver {
  new(this.read);

  final Set<Object> read;

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) =>
      read.add(context.provider);
}

void main() {
  late AppDatabase db;
  late bool datasetReadable;
  late DateTime now;
  late FutureOr<SurfaceContent> Function(SurfaceInput input, DateTime now)
  runner;

  /// Every provider the content made the container read.
  late Set<Object> read;
  late ProviderUpdates updates;

  setUp(() async {
    db = openTestDatabase();
    datasetReadable = true;
    now = DateTime.utc(2026, 12, 5, 21);
    read = {};
    runner = surfaceContentOf;
    updates = ProviderUpdates();
    await insertRawExperience(db, uuid('e1'));
  });
  tearDown(() => db.close());

  Future<void> dose(
    String id, {
    String substance = 'MDMA',
    String experience = 'e1',
    DateTime? at,
    String? consumer,
  }) => insertRawIngestion(
    db,
    id: uuid(id),
    experienceId: uuid(experience),
    substanceRef: substance,
    startAt: (at ?? taken).millisecondsSinceEpoch,
    consumerName: consumer,
  );

  Future<void> settled() => pumpEventQueue(times: 50);

  /// The container, and every value the provider gives from the first on.
  (ProviderContainer, List<SurfaceContent?>) listen({
    List<Override> overrides = const [],
  }) {
    final container = ProviderContainer(
      observers: [_Reads(read), updates],
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(now)),
        surfaceRunnerProvider.overrideWithValue(
          (input, now) async => await runner(input, now),
        ),
        activeDatasetProvider.overrideWith(
          (ref) async =>
              datasetReadable ? screenDataset : throw StateError('unreadable'),
        ),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    final values = <SurfaceContent?>[];
    container.listen(
      surfaceContentProvider,
      (_, content) => values.add(content),
      fireImmediately: true,
    );
    return (container, values);
  }

  test('unknown until read, then follows the journal', () async {
    final (_, values) = listen();
    expect(values, [null]);
    await settled();
    expect(values.last, const NothingActive());
    await dose('i1');
    await settled();
    final content = values.last! as ActiveWithNames;
    expect(content.substance, 'MDMA');
    expect(content.showUntil, DateTime.utc(2026, 12, 6, 2));
    expect(content.curve, isNotNull);
  });

  test('hiding the names takes them off at once', () async {
    await dose('i1');
    final (container, values) = listen();
    await settled();
    expect(values.last, isA<ActiveWithNames>());
    await container
        .read(settingsRepositoryProvider)
        .write(SettingKey.hideSubstanceNames, true);
    await settled();
    expect(values.last, isA<ActiveWithoutNames>());
  });

  test('a setting that cannot be understood hides the names', () async {
    await storeSetting(db, 'privacy.hideSubstanceNames', '"yes"');
    await dose('i1');
    final (_, values) = listen();
    await settled();
    expect(values.last, isA<ActiveWithoutNames>());
    expect(values.whereType<ActiveWithNames>(), isEmpty);
  });

  test('a journal that cannot be read shows nothing, whatever it had '
      'shown', () async {
    await dose('i1');
    final (_, values) = listen();
    await settled();
    expect(values.last, isA<ActiveWithNames>());
    await db.customStatement('DROP TABLE ingestion');
    db.notifyUpdates({TableUpdate.onTable(db.ingestions)});
    await settled();
    expect(values.last, const NothingActive());
  });

  test('an experience that cannot be read shows nothing', () async {
    await dose('i1');
    final (_, values) = listen(
      overrides: [
        experienceIngestionsProvider(uuid('e1'))
            .overrideWith((ref) => Stream.error(StateError('unreadable'))),
      ],
    );
    await settled();
    expect(values.last, const NothingActive());
  });

  test('a dose that begins an experience gives null, then its content; '
      'never nothing active', () async {
    await dose('i1');
    final (_, values) = listen();
    await settled();
    values.clear();
    await insertRawExperience(db, uuid('e2'));
    await dose('i2', experience: 'e2', at: DateTime.utc(2026, 12, 5, 20, 30));
    await settled();
    expect(values, contains(null));
    expect(
      (values.last! as ActiveWithNames).lastTakenAt,
      DateTime.utc(2026, 12, 5, 20, 30),
    );
    expect(values, isNot(contains(const NothingActive())));
  });

  test('without the dataset the end is not known', () async {
    await dose('i1');
    datasetReadable = false;
    final (_, values) = listen();
    await settled();
    final content = values.last! as ActiveWithNames;
    expect(content.isEndKnown, isFalse);
    expect(content.curve, isNull);
  });

  test(
    'a custom substance shows its name, and none when it has none',
    () async {
      await dose('i1', substance: custom);
      final (_, values) = listen();
      await settled();
      expect(values.last, isA<ActiveWithoutNames>());
      await db
          .into(db.customSubstances)
          .insert(
            CustomSubstancesCompanion.insert(
              id: custom,
              name: 'My blend',
              units: 'mg',
            ),
          );
      await settled();
      expect((values.last! as ActiveWithNames).substance, 'My blend');
    },
  );

  test('a stored blank consumer is the user', () async {
    await dose('i1', consumer: '  ');
    final (_, values) = listen();
    await settled();
    expect(values.last, isA<ActiveWithNames>());
  });

  test("the user's grouping window, and the default after it cannot be "
      'read', () async {
    await storeSetting(db, 'journal.groupingWindowMinutes', '120');
    await dose('i1', substance: 'Caffeine');
    final (container, values) = listen();
    await settled();
    DateTime end() => (values.last! as ActiveContent).showUntil;
    expect(end(), taken.add(const Duration(hours: 2)));

    await db.customStatement('DROP TABLE setting');
    db.notifyUpdates({TableUpdate.onTable(db.settings)});
    await settled();
    expect(container.read(groupingWindowSettingProvider).hasError, isTrue);
    expect(end(), taken.add(const Duration(hours: 12)));
  });

  test('a custom name goes when the names can no longer be read', () async {
    await db
        .into(db.customSubstances)
        .insert(
          CustomSubstancesCompanion.insert(
            id: custom,
            name: 'My blend',
            units: 'mg',
          ),
        );
    await dose('i1', substance: custom);
    final (container, values) = listen();
    await settled();
    expect((values.last! as ActiveWithNames).substance, 'My blend');
    // The unit rows refer to the table, so they go first.
    await db.customStatement('DROP TABLE custom_unit');
    await db.customStatement('DROP TABLE custom_substance');
    db.notifyUpdates({TableUpdate.onTable(db.customSubstances)});
    await settled();
    expect(container.read(customSubstancesProvider).hasError, isTrue);
    expect(values.last, isA<ActiveWithoutNames>());
  });

  test('durations go when the dataset can no longer be read', () async {
    await dose('i1');
    final (container, values) = listen();
    await settled();
    expect((values.last! as ActiveWithNames).isEndKnown, isTrue);
    datasetReadable = false;
    container.invalidate(activeDatasetProvider);
    await settled();
    expect(container.read(substanceCatalogProvider).hasError, isTrue);
    expect((values.last! as ActiveWithNames).isEndKnown, isFalse);
  });

  // A read that fails is read again after a pause (Riverpod), never at once:
  // the widget will keep this provider alive for the whole run.
  for (final (table, whileUnreadable) in [
    ('setting', isA<ActiveWithoutNames>()),
    ('custom_substance', isA<ActiveWithNames>()),
    ('ingestion', isA<NothingActive>()),
  ]) {
    for (final fromStart in [true, false]) {
      test(
        '$table that cannot be read${fromStart ? '' : ' any more'} is not read '
        'in a loop, and the content comes back with it',
        timeout: const Timeout(Duration(seconds: 30)),
        () async {
          await dose('i1');
          if (fromStart) await hideTable(db, table);
          final (container, values) = listen();
          await settled();
          if (!fromStart) {
            expect(values.last, isA<ActiveWithNames>());
            await hideTable(db, table);
            values.clear();
            db.notifyUpdates({TableUpdate(table)});
          }
          expect(await updates.during(updateWindow), lessThan(maxUpdates));
          expect(container.read(surfaceContentProvider), whileUnreadable);
          if (table == 'setting') {
            expect(values.whereType<ActiveWithNames>(), isEmpty);
          }

          await showTable(db, table);
          db.notifyUpdates({TableUpdate(table)});
          await settled();
          expect(
            container.read(surfaceContentProvider),
            isA<ActiveWithNames>(),
          );
        },
      );
    }
  }

  test(
    'comes back without a change of the table, by the retries',
    timeout: const Timeout(Duration(seconds: 30)),
    () async {
      await dose('i1');
      await hideTable(db, 'ingestion');
      final (_, values) = listen();
      await settled();
      expect(values.last, const NothingActive());
      await showTable(db, 'ingestion');
      await Future<void>.delayed(updateWindow);
      expect(values.last, isA<ActiveWithNames>());
    },
  );

  test('is computed in another isolate, to the same result', () async {
    await dose('i1');
    await dose('i2', at: taken.add(const Duration(minutes: 30)));
    final (container, values) = listen();
    await settled();
    final input = container.read(surfaceReadingProvider).input!;
    final elsewhere = ProviderContainer();
    addTearDown(elsewhere.dispose);
    expect(
      await elsewhere.read(surfaceRunnerProvider)(input, now),
      values.last,
    );
  });

  test('one computed from what has changed since is never given', () async {
    await dose('i1');
    final gate = Completer<void>();
    runner = (input, now) async {
      if (input.namesVisible) await gate.future;
      return surfaceContentOf(input, now);
    };
    final (container, values) = listen();
    await settled();
    await container
        .read(settingsRepositoryProvider)
        .write(SettingKey.hideSubstanceNames, true);
    await settled();
    gate.complete();
    await settled();
    expect(values.last, isA<ActiveWithoutNames>());
    expect(values.whereType<ActiveWithNames>(), isEmpty);
  });

  test('one that cannot be computed shows nothing', () async {
    await dose('i1');
    runner = (_, _) => throw StateError('MDMA');
    final (_, values) = listen();
    await settled();
    expect(values, [null, const NothingActive()]);
  });

  test('refreshing reads again what failed, and only that', () async {
    await dose('i1');
    for (final table in ['ingestion', 'custom_substance', 'setting']) {
      await hideTable(db, table);
    }
    datasetReadable = false;
    final (container, values) = listen();
    await settled();
    expect(values.last, const NothingActive());
    expect(container.read(surfaceReadingProvider).failed, hasLength(5));
    for (final table in ['ingestion', 'custom_substance', 'setting']) {
      await showTable(db, table);
    }
    datasetReadable = true;
    container.read(surfaceContentProvider.notifier).refresh();
    await settled();
    expect((values.last! as ActiveWithNames).isEndKnown, isTrue);
    expect(container.read(surfaceReadingProvider).failed, isEmpty);
  });

  test('reads the whole of an active experience, and no other', () async {
    final old = taken.subtract(const Duration(days: 5));
    await insertRawExperience(db, uuid('e2'));
    await dose('i1', at: old);
    await dose('i2');
    await dose('i3', experience: 'e2', at: old);
    final (_, values) = listen();
    await settled();
    expect((values.last! as ActiveWithNames).curve!.startAt, old);
    expect(read, contains(experienceIngestionsProvider(uuid('e1'))));
    expect(read, isNot(contains(experienceIngestionsProvider(uuid('e2')))));
    expect(read, isNot(contains(allIngestionsProvider)));
  });

  test(
    'finds a dose older than the grouping window that still lasts',
    () async {
      now = DateTime.utc(2026, 12, 6, 1, 30);
      await storeSetting(db, 'journal.groupingWindowMinutes', '60');
      await dose('i1');
      final (_, values) = listen();
      await settled();
      expect(values.last, isA<ActiveWithNames>());
    },
  );
}
