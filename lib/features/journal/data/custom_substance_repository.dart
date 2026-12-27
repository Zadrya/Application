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

/// How many ingestions and custom units refer to a custom substance.
typedef CustomSubstanceUse = ({int ingestions, int units});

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

  /// What refers to the custom substance [id], counting rows that cannot be
  /// read as well: while there is any, its unit cannot change
  /// ([updateSubstance]) and it cannot be deleted ([deleteSubstance]).
  Stream<CustomSubstanceUse> watchUse(String id) {
    Expression<int> count(
      TableInfo<Table, Object?> table,
      GeneratedColumn<String> substanceRef,
    ) => subqueryExpression<int>(
      _database.selectOnly(table)
        ..addColumns([countAll()])
        ..where(substanceRef.equals(id)),
    );
    final ingestions = count(
      _database.ingestions,
      _database.ingestions.substanceRef,
    );
    final units = count(
      _database.customUnits,
      _database.customUnits.substanceRef,
    );
    return journalStream(
      _database,
      _database
          .selectExpressions([ingestions, units])
          .watchSingle()
          .map(
            (row) =>
                (ingestions: row.read(ingestions)!, units: row.read(units)!),
          ),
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
  /// is not stored, and [CustomSubstanceInUse] when its unit would change
  /// while an ingestion or a custom unit refers to it: the dose per unit of a
  /// custom unit is counted in it, so every such dose would become another
  /// amount. Its name and description may change.
  Future<void> updateSubstance(CustomSubstance substance) =>
      journalWrite(_database, () async {
        final id = substance.id;
        final stored = await (_database.select(
          _database.customSubstances,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (stored == null) {
          throw RecordNotFound(JournalTable.customSubstance, id);
        }
        if (stored.units != substance.units && await _isUsed(id)) {
          throw CustomSubstanceInUse(id);
        }
        await (_database.update(_database.customSubstances)
              ..where((t) => t.id.equals(id)))
            .write(customSubstanceToRow(substance));
      });

  /// Deletes the custom substance [id] and its color. Throws
  /// [CustomSubstanceInUse] when an ingestion or a custom unit refers to it,
  /// and [RecordNotFound] when it is not stored.
  Future<void> deleteSubstance(String id) => journalWrite(_database, () async {
    if (await _isUsed(id)) throw CustomSubstanceInUse(id);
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

  /// The ids of the custom units that an ingestion counts in, planned ones and
  /// rows that cannot be read included: none of these can be deleted
  /// ([deleteUnit]).
  Stream<Set<String>> watchUsedUnits() {
    final unit = _database.ingestions.customUnitId;
    final query = _database.selectOnly(_database.ingestions, distinct: true)
      ..addColumns([unit])
      ..where(unit.isNotNull());
    return journalStream(
      _database,
      query.watch().map((rows) => {for (final row in rows) row.read(unit)!}),
    );
  }

  /// Creates a custom unit of [substanceRef]. Throws [RecordNotFound] when
  /// [substanceRef] is a custom substance id that is not stored, and an
  /// [ArgumentError] for a value [CustomUnit] refuses.
  ///
  /// [baseUnit] is the unit [dosePerUnit] is counted in, as the form showed
  /// it. For a custom substance it must be the stored one, or this throws
  /// [CustomSubstanceUnitChanged]: its unit can change while the form is open.
  Future<CustomUnit> createUnit({
    required String substanceRef,
    required String name,
    required String unit,
    String? baseUnit,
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
    final own = await (_database.select(
      _database.customSubstances,
    )..where((t) => t.id.equals(substanceRef))).getSingleOrNull();
    if (own != null && own.units != baseUnit) {
      throw CustomSubstanceUnitChanged(substanceRef);
    }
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

  /// Whether an ingestion or a custom unit refers to the custom substance
  /// [id].
  Future<bool> _isUsed(String id) async =>
      await _exists(
        _database.ingestions,
        _database.ingestions.substanceRef.equals(id),
      ) ||
      await _exists(
        _database.customUnits,
        _database.customUnits.substanceRef.equals(id),
      );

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
