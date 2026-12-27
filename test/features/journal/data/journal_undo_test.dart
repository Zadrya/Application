// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/experience_repository.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_undo.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';

import 'journal_test_support.dart';

final now = DateTime.utc(2026, 12, 1, 12);

IngestionDraft draft(DateTime startAt) => IngestionDraft(
  substanceRef: 'MDMA',
  route: const DatasetRoute(AdministrationRoute.oral),
  units: 'mg',
  dose: 100,
  startAt: startAt,
  zoneId: 'Europe/Madrid',
);

/// Every row of the four tables an experience holds, as stored.
Future<Set<Object>> snapshot(AppDatabase db) async => {
  ...await db.select(db.experiences).get(),
  ...await db.select(db.ingestions).get(),
  ...await db.select(db.shulginRatings).get(),
  ...await db.select(db.timedNotes).get(),
};

void main() {
  late AppDatabase db;
  late IngestionRepository ingestions;
  late ExperienceRepository experiences;
  late JournalUndo undo;

  setUp(() {
    db = openTestDatabase();
    ingestions = IngestionRepository(database: db, clock: FixedClock(now));
    experiences = ExperienceRepository(db);
    undo = JournalUndo(db, ingestions);
  });
  tearDown(() => db.close());

  test('a deleted rating comes back with its identifier', () async {
    final logged = await ingestions.log(draft(now));
    final experienceId = logged.ingestion.experienceId;
    await experiences.addRating(
      experienceId,
      at: now,
      option: ShulginOption.twoPlus,
    );
    final before = await snapshot(db);
    final rating = (await db.select(db.shulginRatings).get()).single;

    final deleted = await undo.deleteRating(rating.id);
    expect(await countRows(db, 'shulgin_rating'), 0);
    await undo.restore(deleted);
    expect(await snapshot(db), before);
  });

  test('a deleted timed note comes back with its identifier', () async {
    final logged = await ingestions.log(draft(now));
    await experiences.addTimedNote(
      logged.ingestion.experienceId,
      at: now,
      text: 'water',
      colorArgb: 0xFFD4A84A,
    );
    final before = await snapshot(db);
    final note = (await db.select(db.timedNotes).get()).single;

    final deleted = await undo.deleteTimedNote(note.id);
    expect(await countRows(db, 'timed_note'), 0);
    await undo.restore(deleted);
    expect(await snapshot(db), before);
  });

  test('deleting a rating or a note that is not stored is refused', () async {
    const missing = '019ad2a0-0000-7000-8000-000000000009';
    expect(undo.deleteRating(missing), throwsA(isA<RecordNotFound>()));
    expect(undo.deleteTimedNote(missing), throwsA(isA<RecordNotFound>()));
    expect(undo.deleteIngestion(missing), throwsA(isA<RecordNotFound>()));
  });

  test('a deleted ingestion comes back and the sort time follows it', () async {
    final first = await ingestions.log(
      draft(now.subtract(const Duration(hours: 2))),
    );
    await ingestions.log(draft(now));
    final before = await snapshot(db);

    final result = await undo.deleteIngestion(first.ingestion.id);
    expect(result.change, isA<IngestionChangeApplied>());
    final experience = (await db.select(db.experiences).get()).single;
    expect(experience.sortAt, now.millisecondsSinceEpoch);

    await undo.restore(result.deleted!);
    expect(await snapshot(db), before);
  });

  test('the last ingestion needs a confirmation and deletes nothing '
      'without it', () async {
    final logged = await ingestions.log(draft(now));
    final before = await snapshot(db);

    final result = await undo.deleteIngestion(logged.ingestion.id);
    expect(result.change, isA<NeedsEmptiedExperienceConfirmation>());
    expect(result.deleted, isNull);
    expect(await snapshot(db), before);
  });

  test('the last ingestion, confirmed, takes the experience with its '
      'ratings, notes and unreadable rows, and all of it comes back', () async {
    final logged = await ingestions.log(draft(now));
    final experienceId = logged.ingestion.experienceId;
    await experiences.updateDetails(
      experienceId,
      title: 'Night',
      locationText: 'Home',
      notes: 'calm',
      isFavorite: true,
    );
    await experiences.addRating(
      experienceId,
      at: now,
      option: ShulginOption.plus,
    );
    await experiences.addTimedNote(
      experienceId,
      at: now,
      text: 'water',
      colorArgb: 0xFF4C7DFF,
    );
    // A row the value types cannot read still counts: it is restored too.
    await insertRawIngestion(
      db,
      id: '019ad2a0-0000-7000-8000-000000000008',
      experienceId: experienceId,
      substanceRef: ' ',
      startAt: now.millisecondsSinceEpoch,
    );
    final before = await snapshot(db);

    final unreadableFirst = await undo.deleteIngestion(
      '019ad2a0-0000-7000-8000-000000000008',
    );
    await undo.restore(unreadableFirst.deleted!);
    expect(await snapshot(db), before);

    await undo.deleteIngestion('019ad2a0-0000-7000-8000-000000000008');
    final result = await undo.deleteIngestion(
      logged.ingestion.id,
      deleteEmptiedExperience: true,
    );
    final change = result.change as IngestionChangeApplied;
    expect(change.deletedExperienceId, experienceId);
    expect(await snapshot(db), isEmpty);

    await undo.restore(result.deleted!);
    final restored = await snapshot(db);
    expect(restored, hasLength(before.length - 1));
    for (final row in restored) {
      expect(before, contains(row));
    }
  });

  group('a whole experience', () {
    /// One with two doses, a rating, a note, and rows of an old import: one the
    /// value types cannot read, and one of a custom substance that is gone.
    Future<String> seed() async {
      final logged = await ingestions.log(draft(now));
      final id = logged.ingestion.experienceId;
      await ingestions.log(draft(now.subtract(const Duration(hours: 1))));
      await experiences.updateDetails(id, title: 'Night', isFavorite: true);
      await experiences.addRating(id, at: now, option: ShulginOption.plus);
      await experiences.addTimedNote(
        id,
        at: now,
        text: 'water',
        colorArgb: 0xFF4C7DFF,
      );
      for (final (n, substance) in [
        (8, ' '),
        (9, '019ad2a0-0000-7000-8000-0000000000c1'),
      ]) {
        await insertRawIngestion(
          db,
          id: '019ad2a0-0000-7000-8000-00000000000$n',
          experienceId: id,
          substanceRef: substance,
          startAt: now.millisecondsSinceEpoch,
        );
      }
      return id;
    }

    test('goes with all it holds and comes back as it was', () async {
      final other = await ingestions.log(
        draft(now.subtract(const Duration(days: 9))),
      );
      final id = await seed();
      final before = await snapshot(db);

      final deleted = await undo.deleteExperience(id);
      expect(await snapshot(db), hasLength(2));
      expect(
        (await db.select(db.experiences).getSingle()).id,
        other.ingestion.experienceId,
      );

      await undo.restore(deleted);
      expect(await snapshot(db), before);
    });

    test('that is not stored is refused', () async {
      final id = await seed();
      await undo.deleteExperience(id);
      await expectLater(
        undo.deleteExperience(id),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.experience,
          ),
        ),
      );
    });

    test('is never put into another journal', () async {
      final deleted = await undo.deleteExperience(await seed());
      db.markJournalReplaced();
      await expectLater(undo.restore(deleted), throwsStateError);
      expect(await snapshot(db), isEmpty);

      final later = await undo.deleteExperience(await seed());
      await undo.restore(later);
      expect(await snapshot(db), hasLength(7));
    });

    test('is not put back once the wipe has closed the database', () async {
      final deleted = await undo.deleteExperience(await seed());
      await db.close();
      await expectLater(undo.restore(deleted), throwsA(anything));
    });
  });

  test('a restore that cannot land restores nothing', () async {
    final first = await ingestions.log(
      draft(now.subtract(const Duration(hours: 2))),
    );
    await ingestions.log(draft(now));
    final result = await undo.deleteIngestion(first.ingestion.id);
    // The experience is deleted meanwhile: the ingestion has nowhere to go.
    await experiences.delete(first.ingestion.experienceId);

    await expectLater(
      undo.restore(result.deleted!),
      throwsA(isA<JournalStorageException>()),
    );
    expect(await snapshot(db), isEmpty);
  });

  test('restoring twice is refused, so nothing is duplicated', () async {
    final logged = await ingestions.log(draft(now));
    await experiences.addRating(
      logged.ingestion.experienceId,
      at: now,
      option: ShulginOption.plus,
    );
    final rating = (await db.select(db.shulginRatings).get()).single;
    final deleted = await undo.deleteRating(rating.id);
    await undo.restore(deleted);

    await expectLater(
      undo.restore(deleted),
      throwsA(isA<JournalStorageException>()),
    );
    expect(await countRows(db, 'shulgin_rating'), 1);
  });
  group('a custom substance or unit deleted meanwhile', () {
    late CustomSubstanceRepository custom;
    setUp(() => custom = CustomSubstanceRepository(db, clock: FixedClock(now)));

    Future<UndoableIngestionDelete> deleteCustomIngestion({
      required bool withUnit,
    }) async {
      final substance = await custom.createSubstance(
        name: 'Tea blend',
        units: 'g',
      );
      final unit = withUnit
          ? await custom.createUnit(
              substanceRef: substance.id,
              baseUnit: 'g',
              name: 'cup',
              unit: 'g',
              dosePerUnit: 2,
            )
          : null;
      final first = await ingestions.log(
        IngestionDraft(
          substanceRef: substance.id,
          route: const DatasetRoute(AdministrationRoute.oral),
          units: unit == null ? 'g' : 'cup',
          dose: 1,
          customUnitId: unit?.id,
          startAt: now.subtract(const Duration(hours: 2)),
          zoneId: 'Europe/Madrid',
        ),
      );
      await ingestions.log(draft(now));
      final result = await undo.deleteIngestion(first.ingestion.id);
      if (unit != null) await custom.deleteUnit(unit.id);
      return result;
    }

    test('a deleted custom substance makes the restore fail closed', () async {
      final result = await deleteCustomIngestion(withUnit: false);
      final substance = (await db.select(db.customSubstances).get()).single;
      await custom.deleteSubstance(substance.id);
      final before = await snapshot(db);

      await expectLater(
        undo.restore(result.deleted!),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.customSubstance,
          ),
        ),
      );
      expect(await snapshot(db), before);
    });

    test('a deleted custom unit makes the restore fail closed', () async {
      final result = await deleteCustomIngestion(withUnit: true);
      final before = await snapshot(db);

      await expectLater(
        undo.restore(result.deleted!),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.customUnit,
          ),
        ),
      );
      expect(await snapshot(db), before);
    });
  });
}
