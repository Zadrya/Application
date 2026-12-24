// SPDX-License-Identifier: GPL-3.0-or-later

/// The export's read of the journal (UC-11): every user table, in one read
/// transaction, as an [ExportDocument]
/// (docs/adr/0040-export-file-layout-and-versioning.md, The document and
/// "Rows the journal cannot read").
library;

import 'package:drift/drift.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/models/checks.dart';
import 'package:zadrya/features/reminders/data/reminder_mapping.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';

/// The export is refused because some stored rows cannot be read as they
/// are: the journal reads would skip or change them (ADR 0026), or their
/// experience does not exist. It carries only counts, by table of schema v1,
/// never a row's content.
final class JournalSnapshotException implements Exception {
  /// Creates the refusal with the number of rows of each table.
  new(Map<String, int> unreadableRows)
    : unreadableRows = Map.unmodifiable(unreadableRows);

  /// The rows that could not be read as stored or whose experience does not
  /// exist, by table name, such as `ingestion`. A row counts once.
  final Map<String, int> unreadableRows;

  /// The number of such rows.
  int get total => unreadableRows.values.fold(0, (sum, n) => sum + n);

  @override
  String toString() => 'JournalSnapshotException($unreadableRows)';
}

String _tableName(JournalTable table) => switch (table) {
  JournalTable.experience => 'experience',
  JournalTable.ingestion => 'ingestion',
  JournalTable.shulginRating => 'shulgin_rating',
  JournalTable.timedNote => 'timed_note',
  JournalTable.customSubstance => 'custom_substance',
  JournalTable.customUnit => 'custom_unit',
  JournalTable.reminder => 'reminder',
};

/// Reads every user table of [database] in one transaction and builds the
/// export document, made at `clock.now()` by [appVersion] with the active
/// dataset [datasetVersion].
///
/// Settings: each `SettingKey` whose stored value decodes, written again
/// from the decoded value; others are left out (ADR 0040), but the one that
/// hides substance names, which is then written as hidden (ADR 0052). A color
/// whose UUIDv7 reference names no stored custom substance is left out too.
///
/// Throws a [JournalSnapshotException] when any row cannot be read as stored
/// (a skipped row, a zone read as UTC, a dropped deviation, a reminder or
/// color the export cannot hold), or when an ingestion, rating or timed note
/// belongs to an experience that is not stored: a backup that silently lost
/// or changed a row could be trusted as complete. Throws an
/// [ExportDocumentException] when the rows break a rule of
/// [checkExportRules], so the export never writes a file its own reader
/// refuses, and a [JournalStorageException] with only the error's type when
/// the database fails.
Future<ExportDocument> readJournalSnapshot(
  AppDatabase database, {
  required String appVersion,
  required String datasetVersion,
  required Clock clock,
}) async {
  try {
    return await database.transaction(
      () => _Snapshot(database).read(
        appVersion: appVersion,
        datasetVersion: datasetVersion,
        exportedAt: clock.now(),
      ),
    );
  } on JournalSnapshotException {
    rethrow;
  } on ExportDocumentException {
    rethrow;
  } on Exception catch (error) {
    throw JournalStorageException('${error.runtimeType}');
  }
}

/// [items] by the experience they belong to, each list in the order of
/// [items]. One pass, so that the time to read a journal grows with its rows
/// and not with its experiences times its rows.
Map<String, List<T>> _byExperience<T>(
  List<T> items,
  String Function(T) experienceId,
) {
  final groups = <String, List<T>>{};
  for (final item in items) {
    (groups[experienceId(item)] ??= []).add(item);
  }
  return groups;
}

final class _Snapshot {
  new(this._db);

  final AppDatabase _db;
  final _unreadable = <String, int>{};

  void _count(String table, [int rows = 1]) =>
      _unreadable.update(table, (n) => n + rows, ifAbsent: () => rows);

  /// Counts the rows of [table], grouped as [byExperience], whose experience
  /// is not in [stored]: leaving them out would make a partial backup.
  void _countOrphans(
    JournalTable table,
    Map<String, List<Object>> byExperience,
    Set<String> stored,
  ) {
    for (final MapEntry(key: id, value: rows) in byExperience.entries) {
      if (!stored.contains(id)) _count(_tableName(table), rows.length);
    }
  }

  /// The values of [rows], counting the rows with a problem.
  List<T> _values<T>(Iterable<MappedRow<T>> rows) {
    final values = <T>[];
    for (final row in rows) {
      if (row.problems.isNotEmpty) {
        for (final table in {for (final p in row.problems) p.table}) {
          _count(_tableName(table));
        }
      } else if (row.value case final value?) {
        values.add(value);
      }
    }
    return values;
  }

  T? _record<T>(String table, T Function() build) {
    try {
      return build();
      // The value types refuse with an ArgumentError by contract (ADR 0014).
      // ignore: avoid_catching_errors
    } on ArgumentError {
      _count(table);
      return null;
    }
  }

  Future<ExportDocument> read({
    required String appVersion,
    required String datasetVersion,
    required DateTime exportedAt,
  }) async {
    final db = _db;
    final experienceRows =
        await (db.select(db.experiences)..orderBy([
              (t) => OrderingTerm.asc(t.sortAt),
              (t) => OrderingTerm.asc(t.id),
            ]))
            .get();
    final experiences = _values(experienceRows.map(experienceFromRow));
    final ingestions = _values(
      (await (db.select(db.ingestions)..orderBy([
                (t) => OrderingTerm.asc(t.startAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
              .get())
          .map(ingestionFromRow),
    );
    final ratings = _values(
      (await (db.select(db.shulginRatings)..orderBy([
                (t) => OrderingTerm.asc(t.at),
                (t) => OrderingTerm.asc(t.id),
              ]))
              .get())
          .map(ratingFromRow),
    );
    final notes = _values(
      (await (db.select(db.timedNotes)..orderBy([
                (t) => OrderingTerm.asc(t.at),
                (t) => OrderingTerm.asc(t.id),
              ]))
              .get())
          .map(timedNoteFromRow),
    );
    final substances = _values(
      (await (db.select(
        db.customSubstances,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get()).map(
        customSubstanceFromRow,
      ),
    );
    final units = _values(
      (await (db.select(
        db.customUnits,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get()).map(
        customUnitFromRow,
      ),
    );
    final substanceIds = {
      for (final row in await db.select(db.customSubstances).get()) row.id,
    };
    final colors = [
      for (final row in await (db.select(
        db.substanceColors,
      )..orderBy([(t) => OrderingTerm.asc(t.substanceRef)])).get())
        // A color whose custom substance is gone (left by older builds) is
        // left out, as a setting that does not decode: no journal data is
        // lost, and the export is not blocked by a row the user cannot
        // reach (ADR 0040, Rows the journal cannot read).
        if (!isUuidV7(row.substanceRef) ||
            substanceIds.contains(row.substanceRef))
          ?_record(
            'substance_color',
            () => ExportedSubstanceColor(
              substanceRef: row.substanceRef,
              colorArgb: row.colorArgb,
            ),
          ),
    ];
    final reminders = [
      for (final reminder in _values(
        (await (db.select(
          db.reminders,
        )..orderBy([(t) => OrderingTerm.asc(t.id)])).get()).map(
          reminderFromRow,
        ),
      ))
        // A frequency alert whose custom substance is gone is left out for the
        // same reason as its color.
        if (reminder is! FrequencyAlert ||
            !isUuidV7(reminder.substanceRef) ||
            substanceIds.contains(reminder.substanceRef))
          reminder,
    ];
    final settings = await _settings();

    final ingestionsOf = _byExperience(ingestions, (i) => i.experienceId);
    final ratingsOf = _byExperience(ratings, (r) => r.experienceId);
    final notesOf = _byExperience(notes, (n) => n.experienceId);
    // Every stored experience, readable or not: one that cannot be read is
    // counted itself, and its rows are not missing theirs.
    final stored = {for (final row in experienceRows) row.id};
    _countOrphans(JournalTable.ingestion, ingestionsOf, stored);
    _countOrphans(JournalTable.shulginRating, ratingsOf, stored);
    _countOrphans(JournalTable.timedNote, notesOf, stored);

    if (_unreadable.isNotEmpty) throw JournalSnapshotException(_unreadable);

    final document = ExportDocument(
      exportedAt: exportedAt,
      appVersion: appVersion,
      datasetVersion: datasetVersion,
      experiences: [
        for (final e in experiences)
          ExportedExperience(
            e,
            ingestions: ingestionsOf[e.id] ?? const [],
            ratings: ratingsOf[e.id] ?? const [],
            timedNotes: notesOf[e.id] ?? const [],
          ),
      ],
      customSubstances: substances,
      customUnits: units,
      substanceColors: colors,
      reminders: reminders,
      settings: settings,
    );
    checkExportRules(document);
    return document;
  }

  /// What is written for a stored value of [key] that does not decode, null for
  /// nothing: names are hidden while theirs cannot be understood (ADR 0052).
  static Object? _instead(SettingKey<Object> key) =>
      key.name == SettingKey.hideSubstanceNames.name ? true : null;

  Future<Map<String, Object?>> _settings() async {
    final stored = {
      for (final row in await _db.select(_db.settings).get())
        row.key: row.value,
    };
    return {
      for (final key in SettingKey.values)
        if (stored[key.name] case final text?)
          if (key.decode(text) ?? _instead(key) case final value?)
            key.name: parseStrictJsonText(key.encode(value)),
    };
  }
}
