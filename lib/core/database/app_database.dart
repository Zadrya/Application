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
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // A file from a newer app is never "migrated" down: refuse it.
      if (from > to) throw DatabaseTooNewException(from, to);
      await stepByStep()(m, from, to);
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
}
