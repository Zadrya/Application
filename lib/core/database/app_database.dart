// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart';
import 'package:zadrya/core/database/app_database.steps.dart';
import 'package:zadrya/core/database/database_exception.dart';
import 'package:zadrya/core/database/tables.dart';

export 'package:zadrya/core/database/tables.dart';

part 'app_database.g.dart';

/// The encrypted local database (docs/SPEC.md, "Local data model").
///
/// Open it with `openAppDatabase`, which sets the key before anything else;
/// the constructor only takes an executor that is already keyed, or an
/// unencrypted one in schema tests.
@DriftDatabase(
  tables: [
    Experiences,
    CustomUnits,
    Ingestions,
    SubstanceColors,
    CustomSubstances,
    ShulginRatings,
    TimedNotes,
    Reminders,
    Settings,
    DatasetStates,
  ],
)
final class AppDatabase extends _$AppDatabase {
  /// Creates the database over an executor.
  new(super.e);

  /// Bump with every schema change, then run `make database-schema`.
  static const currentSchemaVersion = 1;

  /// The schema version of this app.
  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Drift runs onCreate and onUpgrade outside a transaction and writes
    // user_version only after them, so a crash in the middle would leave a
    // half-built schema at version 0 that the next start cannot create again
    // (the generated CREATE INDEX statements have no IF NOT EXISTS). Each runs
    // in one transaction instead (DDL is transactional in SQLite), which also
    // sets user_version, so the schema and its version land together or not
    // at all. Creating is also tolerant of objects a crash before this fix
    // may have left: tables use IF NOT EXISTS, and an index of the same name
    // is dropped (an index holds no data) and created again.
    onCreate: (m) => transaction(() async {
      for (final entity in allSchemaEntities) {
        if (entity is Index) {
          await customStatement('DROP INDEX IF EXISTS "${entity.entityName}"');
        }
        await m.create(entity);
      }
      await _setUserVersion(currentSchemaVersion);
    }),
    onUpgrade: (m, from, to) async {
      // A file from a newer app is never "migrated" down: refuse it.
      if (from > to) throw DatabaseTooNewException(from, to);
      await transaction(() async {
        await stepByStep()(m, from, to);
        await _setUserVersion(to);
      });
    },

    beforeOpen: (details) async {
      // The opener turns foreign keys on before Drift runs; check it here
      // too, so no executor can skip it.
      final row = await customSelect('PRAGMA foreign_keys').getSingle();
      if (row.read<int>('foreign_keys') != 1) {
        throw StateError('foreign keys are off');
      }
    },
  );

  /// Runs [action] in a transaction: every write either lands completely or
  /// not at all (docs/SPEC.md, "Non-functional requirements": Reliability).
  /// Repositories wrap every write in it.
  Future<T> write<T>(Future<T> Function() action) => transaction(action);

  /// Which journal this database holds: another number once an import replaced
  /// it. What was taken from one journal is never put into another
  /// (`JournalUndo`).
  int get journalGeneration => _journalGeneration;
  int _journalGeneration = 0;

  /// Says that the journal is replaced, inside the transaction that does it.
  /// It is not taken back when that one fails: an undo is then lost, which is
  /// safer than one in the wrong journal.
  void markJournalReplaced() => _journalGeneration++;

  final _openReads = <void Function()>{};
  bool _isClosing = false;

  /// Calls [end] once when the database closes, unless the returned function
  /// was called before; at once when it is closing or closed already, before
  /// this returns. Every read stream registers itself (`keepReadErrors`).
  void Function() endOnClose(void Function() end) {
    if (_isClosing) {
      end();
      return () {};
    }
    _openReads.add(end);
    return () => _openReads.remove(end);
  }

  /// Closes the database and ends every open read stream.
  ///
  /// Drift only waits: a listener that is paused never hears that its query
  /// has ended, and the database would stay open for as long as the pause.
  /// Riverpod pauses the reads of every screen that is not visible, so the
  /// wipe could not go on (docs/adr/0043-wiping-all-data.md, Amendment
  /// 2026-12-24). A read that starts from now on ends at once, for the same
  /// reason.
  @override
  Future<void> close() {
    _isClosing = true;
    // It has not ended yet: it waits for the reads that end below. Drift would
    // close as well with these two the other way round.
    final closed = super.close();
    final reads = [..._openReads];
    _openReads.clear();
    for (final end in reads) {
      end();
    }
    return closed;
  }

  /// Writes [version] to `user_version` inside the migration's transaction.
  /// Drift writes it again after the migration; both are the same value.
  Future<void> _setUserVersion(int version) =>
      customStatement('PRAGMA user_version = $version');
}
