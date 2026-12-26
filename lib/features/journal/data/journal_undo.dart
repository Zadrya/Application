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
  const new _(
    this._generation, {
    this.experience,
    this.ingestions = const [],
    this.ratings = const [],
    this.notes = const [],
    this._orphans = const {},
  });

  /// The [AppDatabase.journalGeneration] they were taken from.
  final int _generation;

  /// The experience, when the delete took it.
  final ExperienceRow? experience;

  /// The ingestions.
  final List<IngestionRow> ingestions;

  /// The Shulgin ratings.
  final List<ShulginRatingRow> ratings;

  /// The timed notes.
  final List<TimedNoteRow> notes;

  /// The ingestions whose custom substance or unit was already missing or
  /// wrong when they were deleted: they come back as they were.
  final Set<String> _orphans;
}

/// A delete of an ingestion and what it removed.
typedef UndoableIngestionDelete = ({
  IngestionChange change,
  DeletedRows? deleted,
});

/// Deletes that can be undone for a few seconds (UC-03): each keeps the rows it
/// removes, read in the same transaction, and [restore] puts them back in one
/// transaction.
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
        return DeletedRows._(_database.journalGeneration, ratings: [row]);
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
        return DeletedRows._(_database.journalGeneration, notes: [row]);
      });

  /// Deletes the experience [id] with every ingestion, rating and timed note it
  /// holds, also those that cannot be read. Throws [RecordNotFound] when it is
  /// not stored.
  Future<DeletedRows> deleteExperience(String id) =>
      journalWrite(_database, () async {
        final rows = await _rowsOf(id);
        if (rows.experience == null) {
          throw RecordNotFound(JournalTable.experience, id);
        }
        // The cascade takes the rest.
        await (_database.delete(
          _database.experiences,
        )..where((t) => t.id.equals(id))).go();
        return rows;
      });

  /// The experience [id] and all it holds, as stored.
  Future<DeletedRows> _rowsOf(String id) async {
    final ingestions = await (_database.select(
      _database.ingestions,
    )..where((t) => t.experienceId.equals(id))).get();
    final orphans = <String>{};
    for (final row in ingestions) {
      try {
        await _requireReferences(row);
      } on JournalException {
        orphans.add(row.id);
      }
    }
    return DeletedRows._(
      _database.journalGeneration,
      experience: await (_database.select(
        _database.experiences,
      )..where((t) => t.id.equals(id))).getSingleOrNull(),
      ingestions: ingestions,
      ratings: await (_database.select(
        _database.shulginRatings,
      )..where((t) => t.experienceId.equals(id))).get(),
      notes: await (_database.select(
        _database.timedNotes,
      )..where((t) => t.experienceId.equals(id))).get(),
      orphans: orphans,
    );
  }

  /// A custom substance has no foreign key: it is checked here, as on every
  /// other write.
  Future<void> _requireReferences(IngestionRow row) async {
    await requireSubstance(_database, row.substanceRef);
    await requireCustomUnit(
      _database,
      row.customUnitId,
      substanceRef: row.substanceRef,
    );
  }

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
    // Read before the delete: the cascade takes them with the experience.
    final whole = await _rowsOf(row.experienceId);
    final change = await _ingestions.delete(
      id,
      deleteEmptiedExperience: deleteEmptiedExperience,
    );
    final deleted = switch (change) {
      NeedsEmptiedExperienceConfirmation() => null,
      IngestionChangeApplied(deletedExperienceId: null) => DeletedRows._(
        whole._generation,
        ingestions: [row],
        orphans: whole._orphans,
      ),
      IngestionChangeApplied() => whole,
    };
    return (change: change, deleted: deleted);
  });

  /// Puts [rows] back as they were stored, in one transaction, and sets the
  /// sort time of an experience that got an ingestion back. Fails closed:
  /// when anything stands in the way, nothing is restored. A custom
  /// substance or unit deleted meanwhile throws [RecordNotFound]; the
  /// experience deleted meanwhile, or a row with the same identifier,
  /// throws a [JournalStorageException]. A journal an import put in the place
  /// of the one they came from throws a [StateError].
  Future<void> restore(DeletedRows rows) => journalWrite(_database, () async {
    if (rows._generation != _database.journalGeneration) {
      throw StateError('the journal was replaced');
    }
    if (rows.experience case final experience?) {
      await _database.into(_database.experiences).insert(experience);
    }
    for (final row in rows.ingestions) {
      if (!rows._orphans.contains(row.id)) await _requireReferences(row);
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
