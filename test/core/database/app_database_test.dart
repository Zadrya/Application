// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';

/// Schema behaviour on an in-memory database. Encryption and opening are
/// covered by encrypted_sqlite_test.dart and database_opener_test.dart.
void main() {
  late AppDatabase db;
  final ids = UuidV7();

  setUp(() {
    db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
      ),
    );
  });

  tearDown(() => db.close());

  Future<String> addExperience() async {
    final id = ids.next();
    await db
        .into(db.experiences)
        .insert(ExperiencesCompanion.insert(id: id, createdAt: 1, sortAt: 1));
    return id;
  }

  IngestionsCompanion ingestion(String experienceId, {String? customUnitId}) =>
      IngestionsCompanion.insert(
        id: ids.next(),
        experienceId: experienceId,
        substanceRef: 'Caffeine',
        route: 'oral',
        units: 'mg',
        startAt: 1000,
        tz: 'Europe/Madrid',
        customUnitId: Value(customUnitId),
      );

  Future<int> count(String table) async {
    final row = await db
        .customSelect('SELECT count(*) AS n FROM $table')
        .getSingle();
    return row.read<int>('n');
  }

  Matcher throwsConstraint() => throwsA(isA<SqliteException>());

  group('schema v1', () {
    test('has every table of the spec, all STRICT', () async {
      final rows = await db
          .customSelect(
            "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%' ORDER BY name",
          )
          .get();
      expect(rows.map((r) => r.read<String>('name')), [
        'custom_substance',
        'custom_unit',
        'dataset_state',
        'experience',
        'ingestion',
        'reminder',
        'setting',
        'shulgin_rating',
        'substance_color',
        'timed_note',
      ]);
      for (final row in rows) {
        expect(row.read<String>('sql'), endsWith('STRICT'));
      }
    });

    test('has the indexes the spec lists', () async {
      final rows = await db
          .customSelect(
            'SELECT name, sql FROM sqlite_master '
            "WHERE type = 'index' AND sql IS NOT NULL",
          )
          .get();
      final sqlByName = {
        for (final r in rows) r.read<String>('name'): r.read<String>('sql'),
      };
      expect(sqlByName['experience_sort_at'], contains('(sort_at)'));
      expect(sqlByName['ingestion_start_at'], contains('(start_at)'));
      expect(
        sqlByName['ingestion_substance_ref_start_at'],
        contains('(substance_ref, start_at)'),
      );
      expect(sqlByName['ingestion_consumer_name'], contains('(consumer_name)'));
    });

    test('stores the documented defaults', () async {
      final id = await addExperience();
      final row = await (db.select(
        db.experiences,
      )..where((e) => e.id.equals(id))).getSingle();
      expect(row.title, '');
      expect(row.locationText, '');
      expect(row.notes, '');
      expect(row.isFavorite, isFalse);

      await db
          .into(db.reminders)
          .insert(
            RemindersCompanion.insert(
              id: ids.next(),
              kind: 'hydration',
              schedule: '{}',
              params: '{}',
            ),
          );
      final reminder = await db.select(db.reminders).getSingle();
      expect(reminder.enabled, isFalse, reason: 'reminders are off by default');
    });

    test('keeps an unknown dose and "me" as null', () async {
      final experience = await addExperience();
      await db.into(db.ingestions).insert(ingestion(experience));
      final row = await db.select(db.ingestions).getSingle();
      expect(row.dose, isNull);
      expect(row.consumerName, isNull);
      expect(row.endAt, isNull);
    });
  });

  group('planned ingestions', () {
    test('an ingestion is real unless marked planned', () async {
      final experience = await addExperience();
      await db.into(db.ingestions).insert(ingestion(experience));
      await db
          .into(db.ingestions)
          .insert(ingestion(experience).copyWith(isPlanned: const Value(true)));
      final rows = await (db.select(
        db.ingestions,
      )..orderBy([(i) => OrderingTerm(expression: i.isPlanned)])).get();
      expect(rows.map((r) => r.isPlanned), [false, true]);
    });

    test('is_planned holds only 0 or 1', () async {
      final experience = await addExperience();
      final columns = await db
          .customSelect(
            "SELECT sql FROM sqlite_master WHERE name = 'ingestion'",
          )
          .getSingle();
      expect(
        columns.read<String>('sql'),
        contains(
          '"is_planned" INTEGER NOT NULL DEFAULT 0 '
          'CHECK ("is_planned" IN (0, 1))',
        ),
      );
      await expectLater(
        db.customStatement(
          'INSERT INTO ingestion (id, experience_id, substance_ref, route, '
          'units, start_at, tz, is_planned) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [ids.next(), experience, 'Caffeine', 'oral', 'mg', 1, 'UTC', 2],
        ),
        throwsConstraint(),
      );
    });
  });

  group('relations', () {
    test('deleting an experience deletes its ingestions, ratings and timed '
        'notes', () async {
      final kept = await addExperience();
      final deleted = await addExperience();
      for (final experience in [kept, deleted]) {
        await db.into(db.ingestions).insert(ingestion(experience));
        await db
            .into(db.shulginRatings)
            .insert(
              ShulginRatingsCompanion.insert(
                id: ids.next(),
                experienceId: experience,
                at: 1,
                option: 'plus',
              ),
            );
        await db
            .into(db.timedNotes)
            .insert(
              TimedNotesCompanion.insert(
                id: ids.next(),
                experienceId: experience,
                at: 1,
                noteText: 'note',
                colorArgb: 0xFFD4A84A,
              ),
            );
      }

      await (db.delete(
        db.experiences,
      )..where((e) => e.id.equals(deleted))).go();

      for (final table in ['ingestion', 'shulgin_rating', 'timed_note']) {
        expect(await count(table), 1, reason: table);
      }
      final ingestions = await db.select(db.ingestions).get();
      expect(ingestions.single.experienceId, kept);
    });

    test('an ingestion needs an existing experience', () async {
      await expectLater(
        db.into(db.ingestions).insert(ingestion(ids.next())),
        throwsConstraint(),
      );
    });

    test('a custom unit in use cannot be deleted', () async {
      final unitId = ids.next();
      await db
          .into(db.customUnits)
          .insert(
            CustomUnitsCompanion.insert(
              id: unitId,
              substanceRef: 'Caffeine',
              name: 'coffee',
              unit: 'cup',
              createdAt: 1,
            ),
          );
      final experience = await addExperience();
      await db
          .into(db.ingestions)
          .insert(ingestion(experience, customUnitId: unitId));

      await expectLater(
        (db.delete(db.customUnits)..where((u) => u.id.equals(unitId))).go(),
        throwsConstraint(),
      );
      expect(await count('custom_unit'), 1);
    });
  });

  group('constraints', () {
    test('identifiers must be UUIDv7', () async {
      for (final bad in [
        'not-a-uuid',
        '017f22e2-79b0-4cc3-98c4-dc0c0c07398f', // version 4
        '017f22e2-79b0-7cc3-c8c4-dc0c0c07398f', // wrong variant
      ]) {
        await expectLater(
          db
              .into(db.experiences)
              .insert(
                ExperiencesCompanion.insert(id: bad, createdAt: 1, sortAt: 1),
              ),
          throwsConstraint(),
          reason: bad,
        );
      }
    });

    test('STRICT tables reject a value of the wrong type', () async {
      await expectLater(
        db.customStatement(
          'INSERT INTO experience (id, created_at, sort_at) VALUES (?, ?, ?)',
          [ids.next(), 'yesterday', 1],
        ),
        throwsConstraint(),
      );
    });

    test('a time range cannot end before it starts', () async {
      final experience = await addExperience();
      await expectLater(
        db
            .into(db.ingestions)
            .insert(ingestion(experience).copyWith(endAt: const Value(999))),
        throwsConstraint(),
      );
    });

    test('doses and deviations are not negative and the zone is set', () async {
      final experience = await addExperience();
      for (final bad in [
        ingestion(experience).copyWith(dose: const Value(-1)),
        ingestion(experience).copyWith(estimateDeviation: const Value(-0.5)),
        ingestion(experience).copyWith(tz: const Value('')),
      ]) {
        await expectLater(
          db.into(db.ingestions).insert(bad),
          throwsConstraint(),
        );
      }
    });

    test('closed enumerations are checked', () async {
      final experience = await addExperience();
      await expectLater(
        db
            .into(db.shulginRatings)
            .insert(
              ShulginRatingsCompanion.insert(
                id: ids.next(),
                experienceId: experience,
                at: 1,
                option: 'five_plus',
              ),
            ),
        throwsConstraint(),
      );
      await expectLater(
        db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                id: ids.next(),
                kind: 'push',
                schedule: '{}',
                params: '{}',
              ),
            ),
        throwsConstraint(),
      );
    });

    test('JSON columns hold valid JSON', () async {
      await expectLater(
        db
            .into(db.settings)
            .insert(SettingsCompanion.insert(key: 'theme', value: 'dark')),
        throwsConstraint(),
      );
      await db
          .into(db.settings)
          .insert(SettingsCompanion.insert(key: 'theme', value: '"dark"'));
      expect(await count('setting'), 1);
    });

    test('colors fit in 32 bits', () async {
      await expectLater(
        db
            .into(db.substanceColors)
            .insert(
              SubstanceColorsCompanion.insert(
                substanceRef: 'Caffeine',
                colorArgb: 0x100000000,
              ),
            ),
        throwsConstraint(),
      );
    });
  });

  group('dataset_state', () {
    DatasetStatesCompanion state({Value<int> id = const Value.absent()}) =>
        DatasetStatesCompanion.insert(
          id: id,
          activeVersion: '2026.11.20',
          schemaVersion: '1.0.0',
          source: 'bundled',
          sha256: 'a' * 64,
          installedAt: 1,
        );

    test('holds a single row', () async {
      await db.into(db.datasetStates).insert(state());
      await expectLater(
        db.into(db.datasetStates).insert(state()),
        throwsConstraint(),
      );
      await expectLater(
        db.into(db.datasetStates).insert(state(id: const Value(2))),
        throwsConstraint(),
      );
      expect(await count('dataset_state'), 1);
    });

    test('is replaced in place when written with id 1', () async {
      // id is the rowid, so an upsert must name it: without it SQLite picks
      // the next rowid, which the check rejects.
      await db.into(db.datasetStates).insert(state());
      await db
          .into(db.datasetStates)
          .insertOnConflictUpdate(
            state(id: const Value(1))
                .copyWith(source: const Value('downloaded')),
          );
      final row = await db.select(db.datasetStates).getSingle();
      expect(row.id, 1);
      expect(row.source, 'downloaded');
      expect(row.lastCheckAt, isNull);
    });

    test('checks the source and the hash', () async {
      await expectLater(
        db
            .into(db.datasetStates)
            .insert(state().copyWith(source: const Value('mirror'))),
        throwsConstraint(),
      );
      for (final bad in ['A' * 64, 'a' * 63, '${'a' * 63}g']) {
        await expectLater(
          db
              .into(db.datasetStates)
              .insert(state().copyWith(sha256: Value(bad))),
          throwsConstraint(),
          reason: bad,
        );
      }
    });
  });

  group('writes run in transactions', () {
    test('a failure midway leaves nothing behind', () async {
      await expectLater(
        db.write(() async {
          final experience = await addExperience();
          await db.into(db.ingestions).insert(ingestion(experience));
          throw StateError('injected failure after two inserts');
        }),
        throwsStateError,
      );
      expect(await count('experience'), 0);
      expect(await count('ingestion'), 0);
    });

    test('a constraint violation midway leaves nothing behind', () async {
      await expectLater(
        db.write(() async {
          final experience = await addExperience();
          await db.into(db.ingestions).insert(ingestion(experience));
          await db.into(db.ingestions).insert(ingestion(ids.next()));
        }),
        throwsConstraint(),
      );
      expect(await count('experience'), 0);
      expect(await count('ingestion'), 0);
    });

    test('a successful write lands completely', () async {
      final result = await db.write(() async {
        final experience = await addExperience();
        await db.into(db.ingestions).insert(ingestion(experience));
        return experience;
      });
      expect(result, matches(UuidV7.pattern));
      expect(await count('experience'), 1);
      expect(await count('ingestion'), 1);
    });
  });

  test('refuses to open with foreign keys off', () async {
    final unchecked = AppDatabase(NativeDatabase.memory());
    addTearDown(unchecked.close);
    await expectLater(
      unchecked.customSelect('SELECT 1').get(),
      throwsStateError,
    );
  });
}
