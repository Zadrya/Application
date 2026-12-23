// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/surface_content_provider.dart';

import '../../journal/data/journal_test_support.dart';
import '../../journal/domain/fixture_ingestions.dart';
import '../../settings/settings_test_support.dart';
import '../../substances/presentation/screen_dataset.dart';

const custom = '019ad2a0-0000-7000-8000-0000000000f1';
final taken = DateTime.utc(2026, 12, 5, 20);

void main() {
  late AppDatabase db;

  setUp(() async {
    db = openTestDatabase();
    await insertRawExperience(db, uuid('e1'));
  });
  tearDown(() => db.close());

  Future<void> dose(String id, {String substance = 'MDMA'}) =>
      insertRawIngestion(
        db,
        id: uuid(id),
        experienceId: uuid('e1'),
        substanceRef: substance,
        startAt: taken.millisecondsSinceEpoch,
      );

  Future<void> settled() => pumpEventQueue(times: 50);

  /// The container, and every value the provider gives from the first on.
  (ProviderContainer, List<SurfaceContent?>) listen({bool withDataset = true}) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          FixedClock(DateTime.utc(2026, 12, 5, 21)),
        ),
        activeDatasetProvider.overrideWith(
          (ref) async =>
              withDataset ? screenDataset : throw StateError('unreadable'),
        ),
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

  test('without the dataset the end is not known', () async {
    await dose('i1');
    final (_, values) = listen(withDataset: false);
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
}
