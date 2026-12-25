// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/data/journal_store.dart';
import 'package:zadrya/features/reminders/data/reminder_mapping.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

/// Reads and writes the reminders and alerts (docs/SPEC.md, UC-09;
/// docs/adr/0054-reminder-model-and-planner.md, Storage).
final class ReminderRepository {
  /// Creates the repository; [ids] generates identifiers.
  new(this._database, {UuidV7? ids}) : _ids = ids ?? UuidV7();

  final AppDatabase _database;
  final UuidV7 _ids;

  /// Every reminder, on or off, oldest first.
  Stream<JournalRead<Reminder>> watchAll() {
    final query = _database.select(_database.reminders)
      ..orderBy([(t) => OrderingTerm.asc(t.id)]);
    return journalStream(
      _database,
      query.watch().map((rows) => gather(rows.map(reminderFromRow))),
    );
  }

  /// An event after each write to what a plan is made of: the reminders, the
  /// ingestions and the custom substances. It is false when only names
  /// changed, which move no alert. It reads nothing.
  Stream<bool> watchPlanChanges() => journalStream(
    _database,
    _database
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            _database.reminders,
            _database.ingestions,
            _database.customSubstances,
          ]),
        )
        .map(
          (updates) => updates.any(
            (update) =>
                update.table != _database.customSubstances.actualTableName,
          ),
        ),
  );

  /// Stores the reminder [build] makes with a new identifier. Throws
  /// [ReminderSlotTaken] when a stored one, on or off, has its slot, and
  /// [RecordNotFound] when its custom substance is not stored.
  Future<Reminder> create(Reminder Function(String id) build) => journalWrite(
    _database,
    () async {
      final reminder = build(_ids.next());
      await _check(reminder, sharesWith: (other) => true);
      await _database.into(_database.reminders).insert(reminderToRow(reminder));
      return reminder;
    },
  );

  /// Stores the new values of [reminder], which stays on or off as it is
  /// stored: only [setEnabled] changes that, so that a form never undoes a
  /// switch. Throws [RecordNotFound] when it, or its custom substance, is not
  /// stored, and [ReminderSlotTaken] when it is on while another one with its
  /// slot is, or when it moves to the slot of another. Two rows an import left
  /// with one slot can both be edited while they are not both on.
  Future<void> update(Reminder reminder) => journalWrite(_database, () async {
    final row = await _row(reminder.id);
    final moves = reminderFromRow(row).value?.slot != reminder.slot;
    await _check(
      reminder,
      sharesWith: (other) => moves || row.enabled && other.enabled,
    );
    await _write(
      reminder.id,
      reminderToRow(reminder.withEnabled(enabled: row.enabled)),
    );
  });

  /// Switches the reminder [id] on or off, and changes nothing else of it: an
  /// edit since it was read stays. Throws [RecordNotFound] when it, or its
  /// custom substance, is not stored, and [ReminderSlotTaken] when another one
  /// with its slot is on.
  Future<void> setEnabled(String id, {required bool enabled}) =>
      journalWrite(_database, () async {
        final reminder = reminderFromRow(await _row(id)).value;
        if (enabled && reminder != null) {
          await _check(reminder, sharesWith: (other) => other.enabled);
        }
        await _write(id, RemindersCompanion(enabled: Value(enabled)));
      });

  Future<ReminderRow> _row(String id) async =>
      await (_database.select(
        _database.reminders,
      )..where((t) => t.id.equals(id))).getSingleOrNull() ??
      (throw RecordNotFound(JournalTable.reminder, id));

  Future<void> _write(String id, Insertable<ReminderRow> values) =>
      (_database.update(
        _database.reminders,
      )..where((t) => t.id.equals(id))).write(values);

  /// Switches every reminder off, also one that cannot be read.
  Future<void> disableAll() => _disable((t) => t.enabled.equals(true));

  /// Switches every reminder of [kind] off, also one that cannot be read.
  Future<void> disable(ReminderKind kind) =>
      _disable((t) => t.enabled.equals(true) & t.kind.equals(kind.name));

  Future<void> _disable(Expression<bool> Function(Reminders) which) =>
      journalWrite(
        _database,
        () => (_database.update(
          _database.reminders,
        )..where(which)).write(const RemindersCompanion(enabled: Value(false))),
      );

  /// Deletes the reminder [id]. Throws [RecordNotFound] when it is not
  /// stored.
  Future<void> delete(String id) => journalWrite(_database, () async {
    final deleted = await (_database.delete(
      _database.reminders,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) throw RecordNotFound(JournalTable.reminder, id);
  });

  Future<void> _check(
    Reminder reminder, {
    required bool Function(Reminder other) sharesWith,
  }) async {
    if (reminder is FrequencyAlert) {
      await requireSubstance(_database, reminder.substanceRef);
    }
    if (reminder.slot == null) return;
    final rows = await (_database.select(
      _database.reminders,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    for (final other
        in rows.map((row) => reminderFromRow(row).value).nonNulls) {
      if (other.id != reminder.id &&
          other.slot == reminder.slot &&
          sharesWith(other)) {
        throw ReminderSlotTaken(other.id);
      }
    }
  }
}
