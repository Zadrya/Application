// SPDX-License-Identifier: GPL-3.0-or-later

/// Previews an import and writes it to the journal (UC-12;
/// docs/adr/0049-writing-an-import.md). The rules of what is written are the
/// plan's (docs/adr/0041-import-merge-and-replace.md).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/backup/data/journal_snapshot.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_replace.dart';
import 'package:zadrya/features/backup/domain/import_texts.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/plan_import.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/reminders/data/reminder_mapping.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';
import 'package:zadrya/features/surfaces/domain/name_visibility.dart';

/// The words an import writes into notes, in the user's language.
@immutable
final class ImportWording {
  /// Creates the wording.
  const new({required this.addition, required this.titleLabel});

  /// Words a value the journal has no field for, on one line (ADR 0042, Notes
  /// additions).
  final String Function(PwjNoteAddition addition) addition;

  /// The label of an experience's title among the notes, without the colon,
  /// such as "Title" (ADR 0041, Added text).
  final String titleLabel;
}

/// An import the user can confirm: its plan and the journal it was made from.
final class ImportPreview {
  const new _(this._incoming, this.plan, this._stored);

  final IncomingJournal _incoming;

  /// What the import does; the screen shows its counts.
  final ImportPlan plan;

  final _StoredRows _stored;

  /// Whether the journal on the device was the same for [other], row by row.
  bool isOfSameJournalAs(ImportPreview other) =>
      _stored.isSameAs(other._stored);
}

/// The result of [ImportWriter.write].
sealed class ImportOutcome {
  const new();
}

/// The import is in the journal, exactly as its plan says.
final class ImportWritten extends ImportOutcome {
  /// Wraps the [plan] written.
  const new(this.plan);

  /// What was written.
  final ImportPlan plan;
}

/// The journal changed after the preview, so nothing was written: the user
/// has to confirm [preview], made from the journal as it is now.
final class ImportJournalChanged extends ImportOutcome {
  /// Wraps the new [preview].
  const new(this.preview);

  /// The import into the journal as it is now.
  final ImportPreview preview;
}

/// An import was refused or failed; nothing was written. No message carries
/// anything of the journal or the file.
sealed class ImportWriteException implements Exception {
  const new();
}

/// A merge was refused: the journal on the device has rows that cannot be
/// read as stored, or whose experience does not exist, so what the file adds
/// to it cannot be told. A replace is still possible (ADR 0049, A damaged
/// journal).
final class ImportJournalDamaged extends ImportWriteException {
  /// Creates the refusal with the number of such rows of each kind.
  new(Map<ImportRecordKind, int> unreadable)
    : unreadable = Map.unmodifiable(unreadable);

  /// Those rows, by kind; empty when the only damage is a reference to a
  /// custom substance or unit that does not exist.
  final Map<ImportRecordKind, int> unreadable;

  @override
  String toString() => 'ImportJournalDamaged($unreadable)';
}

/// A dose was confirmed as taken that the plan does not ask about: the journal
/// is not the one the user was asked about, so the question has to be asked
/// again, with a preview without confirmed doses.
final class ImportQuestionOutdated extends ImportWriteException {
  /// Creates the exception.
  const new();

  @override
  String toString() => 'ImportQuestionOutdated()';
}

/// [ImportWriter.stop] ended the import, or was running when it was asked for.
final class ImportStopped extends ImportWriteException {
  /// Creates the exception.
  const new();

  @override
  String toString() => 'ImportStopped()';
}

/// The import failed. Only the type of the underlying error is kept: its
/// message could quote a stored value.
final class ImportFailed extends ImportWriteException {
  /// Creates the exception.
  const new(this.errorType);

  /// The type of the underlying error, such as `SqliteException`.
  final String errorType;

  @override
  String toString() => 'ImportFailed($errorType)';
}

/// Every row of the journal's tables, as stored: what a preview was made
/// from, readable or not.
@immutable
final class _StoredRows {
  const new(this._rows);

  final Map<ImportRecordKind, List<Object?>> _rows;

  Map<ImportRecordKind, int> get counts => {
    for (final MapEntry(:key, :value) in _rows.entries) key: value.length,
  };

  /// The `substanceRef` of the frequency alerts that can be read, by id.
  Map<String, String> get alertSubstances => alertSubstancesOf(
    _rows[ImportRecordKind.reminder]!
        .cast<ReminderRow>()
        .map((row) => reminderFromRow(row).value)
        .nonNulls,
  );

  /// Whether nothing but the colors that Zadrya chose is different: they come
  /// by themselves a moment after a substance is logged, and a plan can be
  /// written over them (docs/adr/0066-substance-colors.md).
  bool isSameAs(_StoredRows other) => ImportRecordKind.values.every((kind) {
    final here = _ofUser(_rows[kind]!);
    final there = _ofUser(other._rows[kind]!);
    if (here.length != there.length) return false;
    for (var i = 0; i < here.length; i++) {
      if (here[i] != there[i]) return false;
    }
    return true;
  });

  static List<Object?> _ofUser(List<Object?> rows) => [
    for (final row in rows)
      if (row is! SubstanceColorRow ||
          !SubstanceColor.isAssigned(row.colorArgb))
        row,
  ];
}

/// Previews imports and writes them.
final class ImportWriter {
  /// A writer over [_database]. Tests plan in their own isolate with `run`
  /// and shorten the batches.
  new(
    this._database, {
    @visibleForTesting this._run = Isolate.run,
    @visibleForTesting this._batchSize = 500,
  });

  final AppDatabase _database;
  final ContainerRunner _run;
  final int _batchSize;

  final Set<Future<void>> _running = {};

  /// Gives up the plannings under way.
  final Set<void Function()> _planning = {};
  int _stops = 0;

  /// The import of [incoming] by [mode] into the journal as it is now.
  /// Nothing is written. [taken] are the ids of the planned doses the user
  /// confirmed as taken, among those an earlier preview asked about
  /// ([ImportPlan.plannedHereTakenInFile]).
  ///
  /// Throws an [ImportWriteException]: [ImportJournalDamaged] for a merge into
  /// a journal with rows that cannot be read. A replace deletes those, and
  /// its plan counts them ([ImportCounts.unreadable]).
  Future<ImportPreview> preview(
    IncomingJournal incoming,
    ImportMode mode, {
    Set<String> taken = const {},
  }) => _tracked(() => _preview(incoming, mode, taken));

  Future<ImportPreview> _preview(
    IncomingJournal incoming,
    ImportMode mode,
    Set<String> taken,
  ) async {
    final (stored, local, unreadable) = await _database.transaction(() async {
      final stored = await _storedRows();
      final (local, unreadable) = await _readJournal();
      return (stored, local, unreadable);
    });
    _checkNotStopped();
    if (mode == ImportMode.merge && local == null) {
      throw ImportJournalDamaged(unreadable);
    }
    final plan = await _unlessStopped(
      _plan(
        _run,
        incoming,
        mode,
        taken: taken,
        local: local,
        stored: stored.counts,
        alertSubstances: stored.alertSubstances,
        unreadable: unreadable,
      ),
    );
    return ImportPreview._(incoming, plan, stored);
  }

  /// Writes [preview] in one transaction: all of it, or nothing. When the
  /// journal is no longer the one it was made from, nothing is written and the
  /// result is a new preview to confirm, which asks about the planned doses
  /// again.
  ///
  /// [alongside] runs last in the same transaction, for a write that must land
  /// with the import or not at all: the onboarding's own setting (ADR 0015).
  ///
  /// [keepNamesHidden] hides substance names on the device too when the file
  /// has them hidden, for the import of the first launch (ADR 0051).
  ///
  /// Throws an [ImportWriteException], after the rollback.
  Future<ImportOutcome> write(
    ImportPreview preview, {
    required ImportWording wording,
    Future<void> Function()? alongside,
    bool keepNamesHidden = false,
  }) => _tracked(() async {
    final written = await _database.write(() async {
      if (!(await _storedRows()).isSameAs(preview._stored)) return false;
      await _apply(preview.plan, wording);
      if (keepNamesHidden && preview.plan.fileHidesNames) await _hideNames();
      await alongside?.call();
      return true;
    });
    if (written) return ImportWritten(preview.plan);
    // Still the same work for [stop]: nothing may start once it completed.
    _checkNotStopped();
    return ImportJournalChanged(
      await _preview(preview._incoming, preview.plan.mode, const {}),
    );
  });

  /// Ends the imports under way and completes once none reads or writes the
  /// database any more.
  /// The wipe (UC-14) awaits it before it deletes anything (ADR 0043).
  ///
  /// A write under way is rolled back at its next batch and throws
  /// [ImportStopped]; one that is already committing completes, and so does a
  /// read of the journal. The planning cannot be cancelled and touches no
  /// database, so it is not waited for: its preview throws [ImportStopped] at
  /// once, and its isolate ends by itself with nobody to take the plan.
  ///
  /// An import asked for meanwhile is refused; one asked for afterwards runs,
  /// so the caller lets none start.
  Future<void> stop() async {
    _stops++;
    for (final giveUp in _planning) {
      giveUp();
    }
    try {
      await Future.wait(_running.toList());
    } finally {
      _stops--;
    }
  }

  void _checkNotStopped() {
    if (_stops > 0) throw const ImportStopped();
  }

  /// The result of [planning], or [ImportStopped] as soon as [stop] is called.
  Future<T> _unlessStopped<T>(Future<T> planning) async {
    final stopped = Completer<T>();
    void giveUp() {
      if (!stopped.isCompleted) stopped.completeError(const ImportStopped());
    }

    _planning.add(giveUp);
    try {
      // The one that comes later is ignored, an error too.
      return await Future.any([planning, stopped.future]);
    } finally {
      _planning.remove(giveUp);
    }
  }

  /// Runs [action] so that [stop] waits for it, with typed failures only.
  Future<T> _tracked<T>(Future<T> Function() action) async {
    _checkNotStopped();
    final running = _typed(action);
    // Never an error of its own: the caller gets it.
    final ended = running.then<void>((_) {}, onError: (_) {});
    _running.add(ended);
    try {
      return await running;
    } finally {
      _running.remove(ended);
    }
  }

  static Future<T> _typed<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ImportWriteException {
      rethrow;
    } on NotPlannedHereException {
      throw const ImportQuestionOutdated();
    } on JournalStorageException catch (error) {
      // The read of the journal: it already kept only the type.
      throw ImportFailed(error.errorType);
    } on Object catch (error) {
      // Errors too: a missed case must not reach a log with journal content.
      throw ImportFailed('${error.runtimeType}');
    }
  }

  /// The table of each kind.
  late final Map<ImportRecordKind, TableInfo<Table, Object>> _tables = {
    ImportRecordKind.experience: _database.experiences,
    ImportRecordKind.ingestion: _database.ingestions,
    ImportRecordKind.shulginRating: _database.shulginRatings,
    ImportRecordKind.timedNote: _database.timedNotes,
    ImportRecordKind.customSubstance: _database.customSubstances,
    ImportRecordKind.customUnit: _database.customUnits,
    ImportRecordKind.substanceColor: _database.substanceColors,
    ImportRecordKind.reminder: _database.reminders,
  };

  Future<_StoredRows> _storedRows() async => _StoredRows({
    for (final MapEntry(key: kind, value: table) in _tables.entries)
      kind: await (_database.select(
        table,
      )..orderBy([(_) => OrderingTerm.asc(table.$primaryKey.single)])).get(),
  });

  /// The journal, or null and the rows that cannot be read as stored, by kind.
  Future<(ExportDocument?, Map<ImportRecordKind, int>)> _readJournal() async {
    try {
      final journal = await readJournalSnapshot(
        _database,
        appVersion: appVersion,
        // Only a file has a use for these two.
        datasetVersion: appVersion,
        clock: const SystemClock(),
      );
      return (journal, const <ImportRecordKind, int>{});
    } on JournalSnapshotException catch (error) {
      return (
        null,
        {
          for (final MapEntry(key: kind, value: table) in _tables.entries)
            kind: ?error.unreadableRows[table.actualTableName],
        },
      );
    } on ExportDocumentException {
      return (null, const <ImportRecordKind, int>{});
    }
  }

  Future<void> _apply(ImportPlan plan, ImportWording wording) async {
    final db = _database;
    // No undo of an earlier delete may land in the journal of the file.
    if (plan.deletes.isNotEmpty) db.markJournalReplaced();
    for (final kind in _deletionOrder) {
      if (!plan.deletes.contains(kind)) continue;
      _checkNotStopped();
      await db.delete(_tables[kind]!).go();
    }
    await _inBatches(plan.reminderDeletes, (batch, part) {
      batch.deleteWhere(db.reminders, (r) => r.id.isIn(part));
    });

    // Additions the notes hold already were written by an earlier import.
    String notes(String id, String own) {
      final added = [
        for (final addition in plan.noteAdditions[id] ?? <PwjNoteAddition>[])
          if (wording.addition(addition) case final line
              when !holdsText(own, line))
            line,
      ].join('\n');
      return addToNotes(own, [added]);
    }

    // A record comes after those it refers to.
    await _insert(
      db.customSubstances,
      plan.customSubstances.map(customSubstanceToRow),
    );
    await _insert(db.customUnits, plan.customUnits.map(customUnitToRow));
    await _insert(
      db.experiences,
      plan.experiences.map(
        (e) => experienceToRow(e).copyWith(notes: Value(notes(e.id, e.notes))),
      ),
    );
    await _insert(
      db.ingestions,
      plan.ingestions.map(
        (i) => ingestionToRow(i).copyWith(notes: Value(notes(i.id, i.notes))),
      ),
    );
    await _insert(db.shulginRatings, plan.ratings.map(ratingToRow));
    await _insert(db.timedNotes, plan.timedNotes.map(timedNoteToRow));
    await _insert(
      db.substanceColors,
      plan.substanceColors.map(
        (color) => SubstanceColorsCompanion.insert(
          substanceRef: color.substanceRef,
          colorArgb: color.colorArgb,
        ),
      ),
      // Over a row left by a deleted custom substance (ADR 0041).
      mode: InsertMode.insertOrReplace,
    );
    await _insert(
      db.reminders,
      // Off, whatever the plan says.
      plan.reminders.map((r) => reminderToRow(r.withEnabled(enabled: false))),
      // Over an alert left by a deleted custom substance (ADR 0041).
      mode: InsertMode.insertOrReplace,
    );

    await _update(db.ingestions, {
      for (final i in plan.ingestionUpdates)
        i.id: ingestionToRow(i).copyWith(notes: Value(notes(i.id, i.notes))),
    }, (ingestion, id) => ingestion.id.equals(id));
    await _update(
      db.experiences,
      plan.experienceTexts.map(
        (id, text) => MapEntry(
          id,
          ExperiencesCompanion(
            title: Value(text.title),
            notes: Value(text.notesWith(titleLabel: wording.titleLabel)),
          ),
        ),
      ),
      (experience, id) => experience.id.equals(id),
    );
    await _update(
      db.experiences,
      plan.sortAtUpdates.map(
        (id, sortAt) => MapEntry(
          id,
          ExperiencesCompanion(sortAt: Value(sortAt.millisecondsSinceEpoch)),
        ),
      ),
      (experience, id) => experience.id.equals(id),
    );
    if (plan.settings case final settings?) await _replaceSettings(settings);
  }

  /// Children before the rows they refer to.
  static const List<ImportRecordKind> _deletionOrder = [
    ImportRecordKind.ingestion,
    ImportRecordKind.shulginRating,
    ImportRecordKind.timedNote,
    ImportRecordKind.experience,
    ImportRecordKind.customUnit,
    ImportRecordKind.customSubstance,
    ImportRecordKind.substanceColor,
    ImportRecordKind.reminder,
  ];

  /// Inserts [rows], built batch by batch, so that neither this isolate nor
  /// the database's works for long without a pause.
  Future<void> _insert<T extends Table, D>(
    TableInfo<T, D> table,
    Iterable<Insertable<D>> rows, {
    InsertMode mode = InsertMode.insert,
  }) => _inBatches(
    rows,
    (batch, part) => batch.insertAll(table, part, mode: mode),
  );

  /// Changes the given columns of rows already in [table], by id.
  Future<void> _update<T extends Table, D>(
    TableInfo<T, D> table,
    Map<String, Insertable<D>> changes,
    Expression<bool> Function(T row, String id) hasId,
  ) => _inBatches(changes.entries, (batch, part) {
    for (final MapEntry(key: id, value: change) in part) {
      batch.update(table, change, where: (row) => hasId(row, id));
    }
  });

  Future<void> _inBatches<E>(
    Iterable<E> items,
    void Function(Batch batch, List<E> part) add,
  ) async {
    final iterator = items.iterator;
    while (true) {
      _checkNotStopped();
      final part = <E>[];
      while (part.length < _batchSize && iterator.moveNext()) {
        part.add(iterator.current);
      }
      if (part.isEmpty) return;
      await _database.batch((batch) => add(batch, part));
    }
  }

  /// What the device says about hiding substance names. A database error fails
  /// the import, which leaves the setting as it was.
  Future<HideNamesReading> _hideNamesReading() async {
    const key = SettingKey.hideSubstanceNames;
    final row = await (_database.select(
      _database.settings,
    )..where((s) => s.key.equals(key.name))).getSingleOrNull();
    if (row == null) return HideNamesReading.absent;
    return switch (key.decode(row.value)) {
      true => HideNamesReading.on,
      false => HideNamesReading.off,
      null => HideNamesReading.invalid,
    };
  }

  Future<void> _hideNames() async {
    const key = SettingKey.hideSubstanceNames;
    await _database
        .into(_database.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: key.name, value: key.encode(true)),
        );
  }

  /// Puts [settings] in the place of the stored preferences. Any other row of
  /// `setting` is the device's and stays: `onboarding.completed`, and the
  /// choice about automatic dataset checks ([datasetUpdatesSetting]). Hidden
  /// substance names stay hidden unless [settings] clearly show them
  /// ([hidesNamesAfterReplace]).
  Future<void> _replaceSettings(Map<String, Object?> settings) async {
    final db = _database;
    final device = await _hideNamesReading();
    final keys = [
      for (final key in SettingKey.values)
        if (key.name != datasetUpdatesSetting) key,
    ];
    await (db.delete(
      db.settings,
    )..where((s) => s.key.isIn([for (final key in keys) key.name]))).go();
    await _insert(db.settings, [
      for (final key in keys)
        if (settings.containsKey(key.name))
          // One this app cannot read is left out: it reads as its default.
          if (key.decode(jsonEncode(settings[key.name])) case final value?)
            SettingsCompanion.insert(key: key.name, value: key.encode(value)),
    ]);
    if (hidesNamesAfterReplace(device, settings[hideNamesSetting])) {
      await _hideNames();
    }
  }
}

/// A function of its own, so what it sends to the other isolate holds its
/// arguments and nothing else. [local] is null only for a replace, which
/// needs no more of the device than its counts and what its frequency alerts
/// are about.
Future<ImportPlan> _plan(
  ContainerRunner run,
  IncomingJournal incoming,
  ImportMode mode, {
  required Set<String> taken,
  required ExportDocument? local,
  required Map<ImportRecordKind, int> stored,
  required Map<ImportRecordKind, int> unreadable,
  required Map<String, String> alertSubstances,
}) => switch (mode) {
  ImportMode.merge => run(
    () => planImport(local!, incoming, mode, taken: taken),
  ),
  ImportMode.replace when taken.isNotEmpty =>
    throw const NotPlannedHereException(),
  ImportMode.replace => _planReplace(
    run,
    incoming,
    stored: stored,
    unreadable: unreadable,
    alertSubstances: alertSubstances,
    canExportFirst: local != null,
  ),
};

/// Apart from [_plan], so that the journal is not sent to the other isolate.
Future<ImportPlan> _planReplace(
  ContainerRunner run,
  IncomingJournal incoming, {
  required Map<ImportRecordKind, int> stored,
  required Map<ImportRecordKind, int> unreadable,
  required Map<String, String> alertSubstances,
  required bool canExportFirst,
}) => run(
  () => planReplace(
    stored,
    incoming,
    unreadable: unreadable,
    alertSubstances: alertSubstances,
    canExportFirst: canExportFirst,
  ),
);
