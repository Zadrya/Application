// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_store.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';
import 'package:zadrya/features/journal/domain/models/timed_note.dart';

/// Reads and writes experiences, their Shulgin ratings and their timed
/// notes (docs/SPEC.md, "Experiences"). Experiences are created by logging
/// (`IngestionRepository.log`), never here.
final class ExperienceRepository {
  /// Creates the repository; [ids] generates identifiers.
  new(this._database, {UuidV7? ids}) : _ids = ids ?? UuidV7();

  final AppDatabase _database;
  final UuidV7 _ids;

  /// Every experience for the journal list: favorites first, then newest
  /// first by sort time (docs/SPEC.md, "Journal").
  Stream<JournalRead<Experience>> watchAll() {
    final query = _database.select(_database.experiences)
      ..orderBy([
        (t) => OrderingTerm.desc(t.isFavorite),
        (t) => OrderingTerm.desc(t.sortAt),
        (t) => OrderingTerm.desc(t.id),
      ]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(experienceFromRow))),
    );
  }

  /// The experience [id]: one item, or none when it is not stored (or was
  /// deleted) or could not be read (see the problems).
  Stream<JournalRead<Experience>> watchOne(String id) {
    final query = _database.select(_database.experiences)
      ..where((t) => t.id.equals(id));
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(experienceFromRow))),
    );
  }

  /// Sets the fields given of the experience [id]; the others keep their
  /// value. Throws [RecordNotFound] when it is not stored.
  Future<void> updateDetails(
    String id, {
    String? title,
    String? locationText,
    String? notes,
    bool? isFavorite,
  }) => journalWrite(_database, () async {
    final changed =
        await (_database.update(
          _database.experiences,
        )..where((t) => t.id.equals(id))).write(
          ExperiencesCompanion(
            title: Value.absentIfNull(title),
            locationText: Value.absentIfNull(locationText),
            notes: Value.absentIfNull(notes),
            isFavorite: Value.absentIfNull(isFavorite),
          ),
        );
    if (changed == 0) throw RecordNotFound(JournalTable.experience, id);
  });

  /// Deletes the experience [id] with its ingestions, ratings and timed
  /// notes (the screen confirms first). Throws [RecordNotFound] when it is
  /// not stored.
  Future<void> delete(String id) => journalWrite(_database, () async {
    final deleted = await (_database.delete(
      _database.experiences,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) throw RecordNotFound(JournalTable.experience, id);
  });

  /// The ratings of the experience [experienceId], in time order.
  Stream<JournalRead<ShulginRating>> watchRatings(String experienceId) {
    final query = _database.select(_database.shulginRatings)
      ..where((t) => t.experienceId.equals(experienceId))
      ..orderBy([(t) => OrderingTerm.asc(t.at), (t) => OrderingTerm.asc(t.id)]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(ratingFromRow))),
    );
  }

  /// Adds a rating of [option] at [at] to the experience [experienceId].
  /// Throws [RecordNotFound] when the experience is not stored.
  Future<ShulginRating> addRating(
    String experienceId, {
    required DateTime at,
    required ShulginOption option,
  }) => journalWrite(_database, () async {
    final rating = ShulginRating(
      id: _ids.next(),
      experienceId: experienceId,
      at: at,
      option: option,
    );
    await requireExperience(_database, experienceId);
    await _database.into(_database.shulginRatings).insert(ratingToRow(rating));
    return rating;
  });

  /// Stores the new values of the rating [rating], which stays in its
  /// experience. Throws [RecordNotFound] when it is not stored there.
  Future<void> updateRating(ShulginRating rating) =>
      journalWrite(_database, () async {
        final changed =
            await (_database.update(_database.shulginRatings)..where(
                  (t) =>
                      t.id.equals(rating.id) &
                      t.experienceId.equals(rating.experienceId),
                ))
                .write(ratingToRow(rating));
        if (changed == 0) {
          throw RecordNotFound(JournalTable.shulginRating, rating.id);
        }
      });

  /// Deletes the rating [id]. Throws [RecordNotFound] when it is not
  /// stored.
  Future<void> deleteRating(String id) => journalWrite(_database, () async {
    final deleted = await (_database.delete(
      _database.shulginRatings,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) throw RecordNotFound(JournalTable.shulginRating, id);
  });

  /// The timed notes of the experience [experienceId], in time order.
  Stream<JournalRead<TimedNote>> watchTimedNotes(String experienceId) {
    final query = _database.select(_database.timedNotes)
      ..where((t) => t.experienceId.equals(experienceId))
      ..orderBy([(t) => OrderingTerm.asc(t.at), (t) => OrderingTerm.asc(t.id)]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(timedNoteFromRow))),
    );
  }

  /// Adds a timed note to the experience [experienceId]. Throws
  /// [RecordNotFound] when the experience is not stored.
  Future<TimedNote> addTimedNote(
    String experienceId, {
    required DateTime at,
    required String text,
    required int colorArgb,
    bool showInTimeline = true,
  }) => journalWrite(_database, () async {
    final note = TimedNote(
      id: _ids.next(),
      experienceId: experienceId,
      at: at,
      text: text,
      colorArgb: colorArgb,
      showInTimeline: showInTimeline,
    );
    await requireExperience(_database, experienceId);
    await _database.into(_database.timedNotes).insert(timedNoteToRow(note));
    return note;
  });

  /// Stores the new values of [note], which stays in its experience. Throws
  /// [RecordNotFound] when it is not stored there.
  Future<void> updateTimedNote(TimedNote note) =>
      journalWrite(_database, () async {
        final changed =
            await (_database.update(_database.timedNotes)..where(
                  (t) =>
                      t.id.equals(note.id) &
                      t.experienceId.equals(note.experienceId),
                ))
                .write(timedNoteToRow(note));
        if (changed == 0) {
          throw RecordNotFound(JournalTable.timedNote, note.id);
        }
      });

  /// Deletes the timed note [id]. Throws [RecordNotFound] when it is not
  /// stored.
  Future<void> deleteTimedNote(String id) => journalWrite(_database, () async {
    final deleted = await (_database.delete(
      _database.timedNotes,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) throw RecordNotFound(JournalTable.timedNote, id);
  });
}
