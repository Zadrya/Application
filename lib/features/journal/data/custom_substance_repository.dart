// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart';
import 'package:drift/extensions/json1.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_store.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// Reads and writes custom substances and custom units (docs/SPEC.md,
/// "Substances"; docs/adr/0026-journal-data-layer.md).
final class CustomSubstanceRepository {
  /// Creates the repository; [ids] generates identifiers.
  new(this._database, {required this._clock, UuidV7? ids})
    : _ids = ids ?? UuidV7();

  final AppDatabase _database;
  final Clock _clock;
  final UuidV7 _ids;

  /// Every custom substance, by name.
  Stream<JournalRead<CustomSubstance>> watchSubstances() {
    final query = _database.select(_database.customSubstances)
      ..orderBy([
        (t) => OrderingTerm.asc(t.name),
        (t) => OrderingTerm.asc(t.id),
      ]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(customSubstanceFromRow))),
    );
  }

  /// Creates a custom substance. Throws an [ArgumentError] when [name] or
  /// [units] is blank.
  Future<CustomSubstance> createSubstance({
    required String name,
    required String units,
    String description = '',
  }) => journalWrite(_database, () async {
    final substance = CustomSubstance(
      id: _ids.next(),
      name: name,
      units: units,
      description: description,
    );
    await _database
        .into(_database.customSubstances)
        .insert(customSubstanceToRow(substance));
    return substance;
  });

  /// Stores the new values of [substance]. Throws [RecordNotFound] when it
  /// is not stored.
  Future<void> updateSubstance(CustomSubstance substance) =>
      journalWrite(_database, () async {
        final changed =
            await (_database.update(_database.customSubstances)
                  ..where((t) => t.id.equals(substance.id)))
                .write(customSubstanceToRow(substance));
        if (changed == 0) {
          throw RecordNotFound(JournalTable.customSubstance, substance.id);
        }
      });

  /// Deletes the custom substance [id] and its color. Throws
  /// [CustomSubstanceInUse] when an ingestion or a custom unit refers to it,
  /// and [RecordNotFound] when it is not stored.
  Future<void> deleteSubstance(String id) => journalWrite(_database, () async {
    final usedByIngestion = await _exists(
      _database.ingestions,
      _database.ingestions.substanceRef.equals(id),
    );
    final usedByUnit = await _exists(
      _database.customUnits,
      _database.customUnits.substanceRef.equals(id),
    );
    if (usedByIngestion || usedByUnit) throw CustomSubstanceInUse(id);
    final deleted = await (_database.delete(
      _database.customSubstances,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) throw RecordNotFound(JournalTable.customSubstance, id);
    // Its color goes with it: an orphan color would name no substance.
    await (_database.delete(
      _database.substanceColors,
    )..where((t) => t.substanceRef.equals(id))).go();
    // So does its frequency alert, which nothing could set off again.
    await (_database.delete(_database.reminders)..where(
          (t) =>
              t.kind.equals(ReminderKind.frequency.name) &
              t.params.jsonExtract<String>(r'$.substanceRef').equals(id),
        ))
        .go();
  });

  /// Every custom unit, archived ones included, by substance and name.
  Stream<JournalRead<CustomUnit>> watchUnits() => _watchUnits(null);

  /// The custom units of [substanceRef]; archived ones only when
  /// [includeArchived] (the logging screen leaves them out).
  Stream<JournalRead<CustomUnit>> watchUnitsFor(
    String substanceRef, {
    bool includeArchived = false,
  }) => _watchUnits(
    (t) =>
        t.substanceRef.equals(substanceRef) &
        (includeArchived ? const Constant(true) : t.archived.not()),
  );

  Stream<JournalRead<CustomUnit>> _watchUnits(
    Expression<bool> Function($CustomUnitsTable t)? filter,
  ) {
    final query = _database.select(_database.customUnits);
    if (filter != null) query.where(filter);
    query.orderBy([
      (t) => OrderingTerm.asc(t.substanceRef),
      (t) => OrderingTerm.asc(t.name),
      (t) => OrderingTerm.asc(t.id),
    ]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(customUnitFromRow))),
    );
  }

  /// Creates a custom unit of [substanceRef]. Throws [RecordNotFound] when
  /// [substanceRef] is a custom substance id that is not stored, and an
  /// [ArgumentError] for a value [CustomUnit] refuses.
  Future<CustomUnit> createUnit({
    required String substanceRef,
    required String name,
    required String unit,
    double? dosePerUnit,
    bool isEstimate = false,
  }) => journalWrite(_database, () async {
    final created = CustomUnit(
      id: _ids.next(),
      substanceRef: substanceRef,
      name: name,
      unit: unit,
      dosePerUnit: dosePerUnit,
      isEstimate: isEstimate,
      createdAt: _clock.now(),
    );
    await requireSubstance(_database, substanceRef);
    await _database
        .into(_database.customUnits)
        .insert(customUnitToRow(created));
    return created;
  });

  /// Stores the new values of [unit], archiving included. Throws
  /// [RecordNotFound] when it, or its custom substance, is not stored, and
  /// [CustomUnitInUse] when an ingestion counts in it and its substance,
  /// unit, dose per unit or estimate flag would change: the screen archives
  /// it and creates a new unit instead. Its name may change.
  Future<void> updateUnit(CustomUnit unit) => journalWrite(_database, () async {
    final stored = await (_database.select(
      _database.customUnits,
    )..where((t) => t.id.equals(unit.id))).getSingleOrNull();
    if (stored == null) throw RecordNotFound(JournalTable.customUnit, unit.id);
    final changesMeaning =
        stored.substanceRef != unit.substanceRef ||
        stored.unit != unit.unit ||
        stored.dosePerUnit != unit.dosePerUnit ||
        stored.isEstimate != unit.isEstimate;
    if (changesMeaning &&
        await _exists(
          _database.ingestions,
          _database.ingestions.customUnitId.equals(unit.id),
        )) {
      throw CustomUnitInUse(unit.id);
    }
    await requireSubstance(_database, unit.substanceRef);
    await (_database.update(
      _database.customUnits,
    )..where((t) => t.id.equals(unit.id))).write(customUnitToRow(unit));
  });

  /// Deletes the custom unit [id]. Throws [CustomUnitInUse] when an
  /// ingestion counts in it (archive it instead), and [RecordNotFound] when
  /// it is not stored.
  Future<void> deleteUnit(String id) => journalWrite(_database, () async {
    if (await _exists(
      _database.ingestions,
      _database.ingestions.customUnitId.equals(id),
    )) {
      throw CustomUnitInUse(id);
    }
    final deleted = await (_database.delete(
      _database.customUnits,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) throw RecordNotFound(JournalTable.customUnit, id);
  });

  Future<bool> _exists(
    TableInfo<Table, Object?> table,
    Expression<bool> where,
  ) async {
    final row =
        await (_database.selectOnly(table)
              ..addColumns([const Constant(1)])
              ..where(where)
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }
}
