// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/features/journal/data/experience_repository.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

import 'journal_test_support.dart';

final now = DateTime.utc(2026, 12, 1, 12);

Matcher notFound(JournalTable table) =>
    throwsA(isA<RecordNotFound>().having((e) => e.table, 'table', table));

void main() {
  late AppDatabase db;
  late ExperienceRepository repository;
  final ids = UuidV7();

  setUp(() {
    db = openTestDatabase();
    repository = ExperienceRepository(db);
  });

  tearDown(() => db.close());

  Future<String> experience({int sortAt = 0, String? id}) async {
    final experienceId = id ?? ids.next();
    await insertRawExperience(db, experienceId, sortAt: sortAt);
    return experienceId;
  }

  group('experiences', () {
    test('favorites first, then newest first', () async {
      final old = await experience(sortAt: 1);
      final recent = await experience(sortAt: 3);
      final favorite = await experience(sortAt: 2);
      await repository.updateDetails(favorite, isFavorite: true);
      final read = await repository.watchAll().first;
      expect(read.items.map((e) => e.id), [favorite, recent, old]);
      expect(read.isComplete, isTrue);
    });

    test(
      'a row with an uppercase identifier is skipped and reported',
      () async {
        const upper = '019AD2A0-0000-7000-8000-0000000000E1';
        await experience(id: upper);
        final read = await repository.watchAll().first;
        expect(read.items, isEmpty);
        expect(read.problems, [
          const SkippedRow(
            JournalTable.experience,
            upper,
            SkipReason.invalidIdentifier,
          ),
        ]);
      },
    );

    test('details change one field at a time', () async {
      final id = await experience();
      await repository.updateDetails(id, title: 'Festival');
      await repository.updateDetails(id, locationText: 'Home', notes: 'Calm');
      final value = (await repository.watchOne(id).first).items.single;
      expect(
        (value.title, value.locationText, value.notes, value.isFavorite),
        ('Festival', 'Home', 'Calm', false),
      );
    });

    test('an experience that is not stored is refused', () async {
      await expectLater(
        repository.updateDetails(ids.next(), title: 'x'),
        notFound(JournalTable.experience),
      );
      await expectLater(
        repository.delete(ids.next()),
        notFound(JournalTable.experience),
      );
    });

    test('deleting removes its ingestions, ratings and notes', () async {
      final id = await experience();
      final kept = await experience();
      await insertRawIngestion(db, id: ids.next(), experienceId: id);
      await insertRawIngestion(db, id: ids.next(), experienceId: kept);
      await repository.addRating(id, at: now, option: ShulginOption.plus);
      await repository.addTimedNote(id, at: now, text: 'a', colorArgb: 1);
      await repository.delete(id);
      expect(
        await repository.watchOne(id).first,
        isA<JournalRead<Object>>().having((r) => r.items, 'items', isEmpty),
      );
      expect(await countRows(db, 'ingestion'), 1);
      expect(await countRows(db, 'shulgin_rating'), 0);
      expect(await countRows(db, 'timed_note'), 0);
    });
  });

  group('ratings', () {
    test('are added, read in time order, changed and deleted', () async {
      final id = await experience();
      final later = await repository.addRating(
        id,
        at: now,
        option: ShulginOption.twoPlus,
      );
      final earlier = await repository.addRating(
        id,
        at: now.subtract(const Duration(hours: 1)),
        option: ShulginOption.plus,
      );
      expect((await repository.watchRatings(id).first).items, [earlier, later]);
      final changed = ShulginRating(
        id: later.id,
        experienceId: id,
        at: later.at,
        option: ShulginOption.fourPlus,
      );
      await repository.updateRating(changed);
      await repository.deleteRating(earlier.id);
      expect((await repository.watchRatings(id).first).items, [changed]);
    });

    test('need a stored experience and rating', () async {
      await expectLater(
        repository.addRating(ids.next(), at: now, option: ShulginOption.plus),
        notFound(JournalTable.experience),
      );
      final id = await experience();
      final other = await experience();
      final rating = await repository.addRating(
        id,
        at: now,
        option: ShulginOption.plus,
      );
      // A rating stays in its experience.
      await expectLater(
        repository.updateRating(
          ShulginRating(
            id: rating.id,
            experienceId: other,
            at: now,
            option: ShulginOption.minus,
          ),
        ),
        notFound(JournalTable.shulginRating),
      );
      await expectLater(
        repository.deleteRating(ids.next()),
        notFound(JournalTable.shulginRating),
      );
      expect(await countRows(db, 'shulgin_rating'), 1);
    });
  });

  group('timed notes', () {
    test('are added, read in time order, changed and deleted', () async {
      final id = await experience();
      final second = await repository.addTimedNote(
        id,
        at: now,
        text: 'ate',
        colorArgb: 0xFF112233,
        showInTimeline: false,
      );
      final first = await repository.addTimedNote(
        id,
        at: now.subtract(const Duration(minutes: 1)),
        text: 'water',
        colorArgb: 0,
      );
      expect(first.showInTimeline, isTrue);
      expect((await repository.watchTimedNotes(id).first).items, [
        first,
        second,
      ]);
      final changed = TimedNote(
        id: second.id,
        experienceId: id,
        at: second.at,
        text: 'ate a lot',
        colorArgb: second.colorArgb,
      );
      await repository.updateTimedNote(changed);
      await repository.deleteTimedNote(first.id);
      expect((await repository.watchTimedNotes(id).first).items, [changed]);
    });

    test('need a stored experience and note', () async {
      await expectLater(
        repository.addTimedNote(ids.next(), at: now, text: '', colorArgb: 0),
        notFound(JournalTable.experience),
      );
      await expectLater(
        repository.updateTimedNote(
          TimedNote(
            id: ids.next(),
            experienceId: ids.next(),
            at: now,
            text: '',
            colorArgb: 0,
          ),
        ),
        notFound(JournalTable.timedNote),
      );
      await expectLater(
        repository.deleteTimedNote(ids.next()),
        notFound(JournalTable.timedNote),
      );
    });

    test('a color that is not 32 bits is refused', () async {
      final id = await experience();
      await expectLater(
        repository.addTimedNote(id, at: now, text: '', colorArgb: -1),
        throwsArgumentError,
      );
      expect(await countRows(db, 'timed_note'), 0);
    });
  });
}
