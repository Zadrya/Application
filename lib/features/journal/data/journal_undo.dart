// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_store.dart';

/// The rows a delete removed, exactly as they were stored (identifiers,
/// rows the value types cannot read and the experience's creation time
/// included), so that an undo puts back everything it took
/// (docs/adr/0034-experience-screen.md, Undo). Only [JournalUndo] makes and
/// reads it.
@immutable
final class DeletedRows {
  const new _({
    this.experience,
    this.ingestions = const [],
    this.ratings = const [],
    this.notes = const [],
  });

  /// The experience, when the delete emptied and deleted it.
  final ExperienceRow? experience;

  /// The ingestions.
  final List<IngestionRow> ingestions;

  /// The Shulgin ratings.
  final List<ShulginRatingRow> ratings;

  /// The timed notes.
  final List<TimedNoteRow> notes;
}

/// A delete of an ingestion and what it removed.
typedef UndoableIngestionDelete = ({
  IngestionChange change,
  DeletedRows? deleted,
});

/// Deletes that the experience screen can undo for 5 s (UC-03): each keeps
/// the rows it removes, read in the same transaction, and [restore] puts
/// them back in one transaction.
final class JournalUndo {
  /// Creates the deletes over [_database]; ingestions are deleted through
  /// [_ingestions], so the rules of the last ingestion stay in one place.
  new(this._database, this._ingestions);

  final AppDatabase _database;
  final IngestionRepository _ingestions;

  /// Deletes the rating [id]. Throws [RecordNotFound] when it is not
  /// stored.
  Future<DeletedRows> deleteRating(String id) =>
      journalWrite(_database, () async {
        final row = await (_database.select(
          _database.shulginRatings,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (row == null) throw RecordNotFound(JournalTable.shulginRating, id);
        await (_database.delete(
          _database.shulginRatings,
        )..where((t) => t.id.equals(id))).go();
        return DeletedRows._(ratings: [row]);
      });

  /// Deletes the timed note [id]. Throws [RecordNotFound] when it is not
  /// stored.
  Future<DeletedRows> deleteTimedNote(String id) =>
      journalWrite(_database, () async {
        final row = await (_database.select(
          _database.timedNotes,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (row == null) throw RecordNotFound(JournalTable.timedNote, id);
        await (_database.delete(
          _database.timedNotes,
        )..where((t) => t.id.equals(id))).go();
        return DeletedRows._(notes: [row]);
      });

  /// Deletes the ingestion [id] as `IngestionRepository.delete` does: when
  /// it is the last of its experience, nothing is deleted and the change is
  /// [NeedsEmptiedExperienceConfirmation] unless [deleteEmptiedExperience]
  /// is true. The rows removed come with the change: the ingestion, or the
  /// whole experience with every ingestion, rating and note it held.
  Future<UndoableIngestionDelete> deleteIngestion(
    String id, {
    bool deleteEmptiedExperience = false,
  }) => journalWrite(_database, () async {
    final row = await (_database.select(
      _database.ingestions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw RecordNotFound(JournalTable.ingestion, id);
    final experienceId = row.experienceId;
    // Read before the delete: the cascade takes them with the experience.
    final experience = await (_database.select(
      _database.experiences,
    )..where((t) => t.id.equals(experienceId))).getSingleOrNull();
    final ingestions = await (_database.select(
      _database.ingestions,
    )..where((t) => t.experienceId.equals(experienceId))).get();
    final ratings = await (_database.select(
      _database.shulginRatings,
    )..where((t) => t.experienceId.equals(experienceId))).get();
    final notes = await (_database.select(
      _database.timedNotes,
    )..where((t) => t.experienceId.equals(experienceId))).get();
    final change = await _ingestions.delete(
      id,
      deleteEmptiedExperience: deleteEmptiedExperience,
    );
    final deleted = switch (change) {
      NeedsEmptiedExperienceConfirmation() => null,
      IngestionChangeApplied(deletedExperienceId: null) => DeletedRows._(
        ingestions: [row],
      ),
      IngestionChangeApplied() => DeletedRows._(
        experience: experience,
        ingestions: ingestions,
        ratings: ratings,
        notes: notes,
      ),
    };
    return (change: change, deleted: deleted);
  });

  /// Puts [rows] back as they were stored, in one transaction, and sets the
  /// sort time of an experience that got an ingestion back. Fails closed:
  /// when anything stands in the way, nothing is restored. A custom
  /// substance or unit deleted meanwhile throws [RecordNotFound]; the
  /// experience deleted meanwhile, or a row with the same identifier,
  /// throws a [JournalStorageException].
  Future<void> restore(DeletedRows rows) => journalWrite(_database, () async {
    if (rows.experience case final experience?) {
      await _database.into(_database.experiences).insert(experience);
    }
    for (final row in rows.ingestions) {
      // A custom substance has no foreign key: it is checked here, as on
      // every other write.
      await requireSubstance(_database, row.substanceRef);
      await requireCustomUnit(
        _database,
        row.customUnitId,
        substanceRef: row.substanceRef,
      );
      await _database.into(_database.ingestions).insert(row);
    }
    for (final row in rows.ratings) {
      await _database.into(_database.shulginRatings).insert(row);
    }
    for (final row in rows.notes) {
      await _database.into(_database.timedNotes).insert(row);
    }
    if (rows.experience == null) {
      for (final id in {for (final row in rows.ingestions) row.experienceId}) {
        await refreshSortAt(_database, id);
      }
    }
  });
}
