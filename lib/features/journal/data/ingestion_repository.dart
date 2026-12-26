// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_store.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/consumer_names.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/logging_rules.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';

/// A new ingestion as the logging screen fills it in (UC-02): every field
/// of [Ingestion] but the identifiers, which the repository assigns.
@immutable
final class IngestionDraft {
  /// Creates the draft. The values are checked when it is logged, by the
  /// [Ingestion] constructor.
  const new({
    required this.substanceRef,
    required this.route,
    required this.units,
    required this.startAt,
    required this.zoneId,
    this.dose,
    this.isEstimate = false,
    this.estimateDeviation,
    this.endAt,
    this.stomach,
    this.consumerName,
    this.notes = '',
    this.isPlanned = false,
    this.customUnitId,
  });

  /// See [Ingestion.substanceRef].
  final String substanceRef;

  /// See [Ingestion.route].
  final IngestionRoute route;

  /// See [Ingestion.units].
  final String units;

  /// See [Ingestion.startAt].
  final DateTime startAt;

  /// See [Ingestion.zoneId].
  final String zoneId;

  /// See [Ingestion.dose].
  final double? dose;

  /// See [Ingestion.isEstimate].
  final bool isEstimate;

  /// See [Ingestion.estimateDeviation].
  final double? estimateDeviation;

  /// See [Ingestion.endAt].
  final DateTime? endAt;

  /// See [Ingestion.stomach].
  final String? stomach;

  /// The companion's name as typed; it is normalized when logged.
  final String? consumerName;

  /// See [Ingestion.notes].
  final String notes;

  /// See [Ingestion.isPlanned].
  final bool isPlanned;

  /// See [Ingestion.customUnitId].
  final String? customUnitId;

  Ingestion _build(String id, String experienceId, String? consumer) =>
      Ingestion(
        id: id,
        experienceId: experienceId,
        substanceRef: substanceRef,
        route: route,
        units: units,
        startAt: startAt,
        zoneId: zoneId,
        dose: dose,
        isEstimate: isEstimate,
        estimateDeviation: estimateDeviation,
        endAt: endAt,
        stomach: stomach,
        consumerName: consumer,
        notes: notes,
        isPlanned: isPlanned,
        customUnitId: customUnitId,
      );
}

/// An ingestion that was logged.
@immutable
final class LoggedIngestion {
  /// Creates the result.
  const new(this.ingestion, {required this.createdExperience});

  /// The ingestion as stored, with its identifiers.
  final Ingestion ingestion;

  /// Whether logging it created its experience.
  final bool createdExperience;
}

/// The result of an edit or a delete.
@immutable
sealed class IngestionChange {
  const new();
}

/// The change was written.
final class IngestionChangeApplied extends IngestionChange {
  /// Creates the result.
  const new({this.ingestion, this.deletedExperienceId});

  /// The ingestion as stored after an edit; null after a delete.
  final Ingestion? ingestion;

  /// The experience the change emptied and deleted, after the user
  /// confirmed it; null when none was.
  final String? deletedExperienceId;
}

/// Nothing was written: the change would leave the experience
/// [experienceId] without any ingestion. The screen asks the user (UC-03)
/// and calls again with `deleteEmptiedExperience: true` to delete it.
final class NeedsEmptiedExperienceConfirmation extends IngestionChange {
  /// Creates the result.
  const new(this.experienceId);

  /// The experience that would be left empty.
  final String experienceId;
}

/// Every stored ingestion, not checked yet: [read] does it, which takes
/// several frames for a long journal, so it can go to another isolate first.
@immutable
final class StoredIngestions {
  /// Creates the rows as stored, oldest first.
  const new(this._rows);

  final List<IngestionRow> _rows;

  /// The substances they are of.
  Set<String> get substanceRefs => {for (final row in _rows) row.substanceRef};

  /// The ingestions, as [IngestionRepository.watchAll] gives them.
  JournalRead<Ingestion> read() => gather(_rows.map(ingestionFromRow));
}

/// Reads and writes ingestions and substance colors, and keeps experiences
/// and their sort time in step (ADR 0018, docs/adr/0026-journal-data-layer.md).
final class IngestionRepository {
  /// Creates the repository. [groupingWindow] gives the user's window
  /// (12 h by default); [ids] generates identifiers.
  new({
    required this._database,
    required this._clock,
    Future<Duration> Function()? groupingWindow,
    UuidV7? ids,
  }) : _groupingWindow = groupingWindow ?? _defaultWindow,
       _ids = ids ?? UuidV7();

  final AppDatabase _database;
  final Clock _clock;
  final Future<Duration> Function() _groupingWindow;
  final UuidV7 _ids;

  static Future<Duration> _defaultWindow() async => defaultGroupingWindow;

  $IngestionsTable get _table => _database.ingestions;

  final _logged = StreamController<String>.broadcast();

  /// The id of each dose the user logs from now on, or marks as taken, once
  /// it is stored: never of a planned one, nor of an import, another edit or
  /// a restore. No write waits for who listens, or fails because of them.
  Stream<String> get logged => _logged.stream;

  Stream<JournalRead<Ingestion>> _watch(
    Expression<bool> Function($IngestionsTable t)? filter,
  ) {
    final query = _database.select(_table);
    if (filter != null) query.where(filter);
    query.orderBy([
      (t) => OrderingTerm.asc(t.startAt),
      (t) => OrderingTerm.asc(t.id),
    ]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(ingestionFromRow))),
    );
  }

  /// Every ingestion, oldest first.
  Stream<JournalRead<Ingestion>> watchAll() => _watch(null);

  /// Every ingestion as it is stored now, oldest first. Throws a
  /// [JournalStorageException] when it cannot be read.
  Future<StoredIngestions> stored() async {
    final query = _database.select(_table)
      ..orderBy([
        (t) => OrderingTerm.asc(t.startAt),
        (t) => OrderingTerm.asc(t.id),
      ]);
    try {
      return StoredIngestions(await query.get());
    } on Exception catch (error) {
      throw JournalStorageException('${error.runtimeType}');
    }
  }

  /// The ingestions of the experience [experienceId], oldest first.
  Stream<JournalRead<Ingestion>> watchForExperience(String experienceId) =>
      _watch((t) => t.experienceId.equals(experienceId));

  /// The ingestions whose interval touches `[from, to)`, oldest first.
  Stream<JournalRead<Ingestion>> watchBetween(DateTime from, DateTime to) =>
      _watch(
        (t) =>
            t.startAt.isSmallerThanValue(to.millisecondsSinceEpoch) &
            coalesce([t.endAt, t.startAt])
                .isBiggerOrEqualValue(from.millisecondsSinceEpoch),
      );

  /// The companions, one spelling per person: the one most rows of the
  /// journal use ([spellingsOf], docs/adr/0038-consumer-names.md); sorted.
  /// Every screen reads companions from here, so they all show it.
  Stream<List<String>> watchCompanionNames() => journalStream(
    _database,
    _storedNamesQuery().watch().map(_companionsFrom),
  );

  /// The stable color of each substance, by substance reference.
  Stream<Map<String, int>> watchSubstanceColors() => journalStream(
    _database,
    _database
        .select(_database.substanceColors)
        .watch()
        .map(
          (rows) => {for (final row in rows) row.substanceRef: row.colorArgb},
        ),
  );

  /// Sets the color of [substanceRef] to [colorArgb] (0xAARRGGBB). Throws
  /// [RecordNotFound] when [substanceRef] is a custom substance id that is
  /// not stored: a color never outlives its substance (ADR 0040).
  Future<void> setSubstanceColor(String substanceRef, int colorArgb) =>
      journalWrite(_database, () => _setColor(substanceRef, colorArgb));

  /// The substances of the journal that have no color, the first one taken
  /// first (then by reference).
  Stream<List<String>> watchSubstancesWithoutColor() =>
      journalStream(_database, _withoutColor().watch());

  Selectable<String> _withoutColor() => _database
      .customSelect(
        'SELECT i.substance_ref AS ref FROM ingestion i '
        'WHERE NOT EXISTS (SELECT 1 FROM substance_color c '
        'WHERE c.substance_ref = i.substance_ref) '
        'GROUP BY i.substance_ref ORDER BY MIN(i.start_at), i.substance_ref',
        readsFrom: {_table, _database.substanceColors},
      )
      .map((row) => row.read<String>('ref'));

  /// Gives each of the [watchSubstancesWithoutColor] the least used color of
  /// its family (docs/adr/0066-substance-colors.md), marked as chosen by
  /// Zadrya. A stored color is never written over. A reference the table must
  /// not hold is left out: a custom substance that is not stored, or a blank
  /// one.
  Future<void> assignMissingColors(
    SubstanceFamily Function(String substanceRef) familyOf,
  ) => journalWrite(_database, () async {
    final stored = [
      for (final row in await _database.select(_database.substanceColors).get())
        row.colorArgb,
    ];
    for (final substance in await _withoutColor().get()) {
      if (substance.trim().isEmpty) continue;
      final color = SubstanceColor.leastUsed(familyOf(substance), stored);
      try {
        await _setColor(substance, color.assignedArgb);
      } on RecordNotFound {
        continue;
      }
      stored.add(color.assignedArgb);
    }
  });

  /// Logs [draft] (UC-02): assigns it to an experience with
  /// `assignExperience` (the [override] wins), creates the experience when
  /// it is new, stores [colorArgb] as its substance's color when given, and
  /// sets the experience's sort time. All in one transaction.
  ///
  /// Throws [FutureIngestionNotPlanned] for a future time that is not
  /// planned, [RecordNotFound] for a chosen experience, custom substance or
  /// custom unit that is not stored, [CustomUnitOfAnotherSubstance] for a
  /// custom unit of another substance, and an [ArgumentError] for a value the
  /// [Ingestion] constructor refuses.
  Future<LoggedIngestion> log(
    IngestionDraft draft, {
    GroupingOverride? override,
    int? colorArgb,
  }) async {
    final logged = await _log(draft, override: override, colorArgb: colorArgb);
    if (!draft.isPlanned) _logged.add(logged.ingestion.id);
    return logged;
  }

  Future<LoggedIngestion> _log(
    IngestionDraft draft, {
    required GroupingOverride? override,
    required int? colorArgb,
  }) => journalWrite(_database, () async {
    final now = _clock.now();
    final newExperienceId = _ids.next();
    final consumer = normalizeConsumerName(
      draft.consumerName,
      await _companionNames(),
    );
    final provisional = draft._build(_ids.next(), newExperienceId, consumer);
    if (isUnplannedFuture(provisional, now)) {
      throw const FutureIngestionNotPlanned();
    }
    await requireSubstance(_database, provisional.substanceRef);
    await requireCustomUnit(
      _database,
      provisional.customUnitId,
      substanceRef: provisional.substanceRef,
    );
    final window = await _groupingWindow();
    final assignment = assignExperience(
      startAt: provisional.startAt,
      endAt: provisional.endAt,
      existing: await _near(provisional, window),
      window: window,
      override: override,
    );
    final String experienceId;
    switch (assignment) {
      case ExistingExperience(experienceId: final id):
        await requireExperience(_database, id);
        experienceId = id;
      case NewExperience():
        experienceId = newExperienceId;
        await _database
            .into(_database.experiences)
            .insert(
              experienceToRow(
                Experience(
                  id: experienceId,
                  createdAt: now,
                  sortAt: provisional.startAt,
                ),
              ),
            );
    }
    final ingestion = draft._build(provisional.id, experienceId, consumer);
    await _database.into(_table).insert(ingestionToRow(ingestion));
    if (colorArgb != null) await _setColor(ingestion.substanceRef, colorArgb);
    await refreshSortAt(_database, experienceId);
    return LoggedIngestion(
      ingestion,
      createdExperience: assignment is NewExperience,
    );
  });

  /// Stores [edited], the new values of a stored ingestion read from the
  /// experience it names (UC-03, UC-04). It stays in that experience unless
  /// the [override] moves it (`reassignExperience`); sort times follow.
  ///
  /// When the move would leave the old experience without any ingestion,
  /// nothing is written and the result is
  /// [NeedsEmptiedExperienceConfirmation], unless [deleteEmptiedExperience]
  /// is true: then that experience is deleted with its ratings and notes in
  /// the same transaction.
  ///
  /// Throws [RecordNotFound] when the ingestion, a chosen experience, a
  /// custom substance or a custom unit is not stored, [IngestionMoved] when
  /// the stored row is in another experience, and
  /// [FutureIngestionNotPlanned] for a future time that is not planned
  /// (turning a planned ingestion into a real one included).
  Future<IngestionChange> edit(
    Ingestion edited, {
    GroupingOverride? override,
    bool deleteEmptiedExperience = false,
    int? colorArgb,
  }) async {
    var isTaken = false;
    final change = await journalWrite(_database, () async {
      final stored = await _row(edited.id);
      isTaken = stored.isPlanned && !edited.isPlanned;
      return await _edit(
        edited,
        stored: stored,
        override: override,
        deleteEmptiedExperience: deleteEmptiedExperience,
        colorArgb: colorArgb,
      );
    });
    if (isTaken && change is IngestionChangeApplied) _logged.add(edited.id);
    return change;
  }

  Future<IngestionChange> _edit(
    Ingestion edited, {
    required IngestionRow stored,
    required GroupingOverride? override,
    required bool deleteEmptiedExperience,
    required int? colorArgb,
  }) async {
    if (stored.experienceId != edited.experienceId) {
      throw IngestionMoved(edited.id);
    }
    if (isUnplannedFuture(edited, _clock.now())) {
      throw const FutureIngestionNotPlanned();
    }
    await requireSubstance(_database, edited.substanceRef);
    await requireCustomUnit(
      _database,
      edited.customUnitId,
      substanceRef: edited.substanceRef,
    );
    final current = edited.experienceId;
    final reassignment = reassignExperience(
      edited: edited,
      existing: await readableIngestions(_database, current),
      override: override,
    );
    final String target;
    switch (reassignment.assignment) {
      case ExistingExperience(experienceId: final id):
        if (id != current) await requireExperience(_database, id);
        target = id;
      case NewExperience():
        target = _ids.next();
    }
    // Stored rows count, readable or not, so a row the mapper skips still
    // keeps its experience.
    final emptied =
        target != current && await _othersIn(current, edited.id) == 0;
    if (emptied && !deleteEmptiedExperience) {
      return NeedsEmptiedExperienceConfirmation(current);
    }
    if (reassignment.assignment is NewExperience) {
      await _database
          .into(_database.experiences)
          .insert(
            experienceToRow(
              Experience(
                id: target,
                createdAt: _clock.now(),
                sortAt: edited.startAt,
              ),
            ),
          );
    }
    final consumer = normalizeConsumerName(
      edited.consumerName,
      await _companionNames(),
    );
    final updated = _copy(edited, experienceId: target, consumer: consumer);
    await _database.update(_table).replace(ingestionToRow(updated));
    if (colorArgb != null) await _setColor(updated.substanceRef, colorArgb);
    await refreshSortAt(_database, target);
    if (emptied) {
      await _deleteExperience(current);
    } else if (target != current) {
      await refreshSortAt(_database, current);
    }
    return IngestionChangeApplied(
      ingestion: updated,
      deletedExperienceId: emptied ? current : null,
    );
  }

  /// Deletes the ingestion [id] and sets its experience's sort time again.
  ///
  /// When it is the last ingestion of its experience, nothing is deleted
  /// and the result is [NeedsEmptiedExperienceConfirmation], unless
  /// [deleteEmptiedExperience] is true: then the experience is deleted with
  /// it, ratings and notes included (UC-03). Throws [RecordNotFound] when
  /// the ingestion is not stored.
  Future<IngestionChange> delete(
    String id, {
    bool deleteEmptiedExperience = false,
  }) => journalWrite(_database, () async {
    final stored = await _row(id);
    final experienceId = stored.experienceId;
    final emptied = await _othersIn(experienceId, id) == 0;
    if (emptied && !deleteEmptiedExperience) {
      return NeedsEmptiedExperienceConfirmation(experienceId);
    }
    await (_database.delete(_table)..where((t) => t.id.equals(id))).go();
    if (emptied) {
      await _deleteExperience(experienceId);
    } else {
      await refreshSortAt(_database, experienceId);
    }
    return IngestionChangeApplied(
      deletedExperienceId: emptied ? experienceId : null,
    );
  });

  Future<IngestionRow> _row(String id) async {
    final row = await (_database.select(
      _table,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw RecordNotFound(JournalTable.ingestion, id);
    return row;
  }

  /// The companions as [watchCompanionNames] lists them.
  Future<List<String>> _companionNames() async =>
      _companionsFrom(await _storedNamesQuery().get());

  /// Each stored consumer name with the number of rows that carry it.
  JoinedSelectStatement<$IngestionsTable, IngestionRow> _storedNamesQuery() {
    final name = _table.consumerName;
    return _database.selectOnly(_table)
      ..addColumns([name, _rowCount])
      ..where(name.isNotNull())
      ..groupBy([name]);
  }

  static final Expression<int> _rowCount = countAll();

  List<String> _companionsFrom(List<TypedResult> rows) => spellingsOf([
    for (final row in rows)
      (name: row.read(_table.consumerName), rows: row.read(_rowCount)!),
  ]).values.toList()..sort();

  /// The readable ingestions that may be within [window] of [ingestion]; the
  /// domain decides which are.
  Future<List<Ingestion>> _near(Ingestion ingestion, Duration window) async {
    final lower = ingestion.startAt.subtract(window).millisecondsSinceEpoch;
    final upper = (ingestion.endAt ?? ingestion.startAt)
        .add(window)
        .millisecondsSinceEpoch;
    final rows =
        await (_database.select(_table)..where(
              (t) =>
                  t.startAt.isSmallerOrEqualValue(upper) &
                  coalesce([t.endAt, t.startAt]).isBiggerOrEqualValue(lower),
            ))
            .get();
    return [for (final row in rows) ?ingestionFromRow(row).value];
  }

  Future<int> _othersIn(String experienceId, String ingestionId) {
    final count = _table.id.count();
    final query = _database.selectOnly(_table)
      ..addColumns([count])
      ..where(
        _table.experienceId.equals(experienceId) &
            _table.id.equals(ingestionId).not(),
      );
    return query.map((row) => row.read(count)!).getSingle();
  }

  Future<void> _deleteExperience(String experienceId) => (_database.delete(
    _database.experiences,
  )..where((t) => t.id.equals(experienceId))).go();

  Future<void> _setColor(String substanceRef, int colorArgb) async {
    checkColor(colorArgb, 'colorArgb');
    await requireSubstance(_database, substanceRef);
    await _database
        .into(_database.substanceColors)
        .insertOnConflictUpdate(
          SubstanceColorsCompanion.insert(
            substanceRef: substanceRef,
            colorArgb: colorArgb,
          ),
        );
  }
}

Ingestion _copy(
  Ingestion source, {
  required String experienceId,
  required String? consumer,
}) => Ingestion(
  id: source.id,
  experienceId: experienceId,
  substanceRef: source.substanceRef,
  route: source.route,
  units: source.units,
  startAt: source.startAt,
  zoneId: source.zoneId,
  dose: source.dose,
  isEstimate: source.isEstimate,
  estimateDeviation: source.estimateDeviation,
  endAt: source.endAt,
  stomach: source.stomach,
  consumerName: consumer,
  notes: source.notes,
  isPlanned: source.isPlanned,
  customUnitId: source.customUnitId,
);
