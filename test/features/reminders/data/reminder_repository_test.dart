// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/reminders/data/reminder_repository.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

import '../../journal/data/journal_test_support.dart';

const _first = '019ad2a0-0000-7000-8000-0000000000d1';
const _second = '019ad2a0-0000-7000-8000-0000000000d2';

FrequencyAlert Function(String id) _alert(String substance, {int uses = 3}) =>
    (id) => FrequencyAlert(
      id: id,
      substanceRef: substance,
      uses: uses,
      windowDays: 30,
    );

Matcher _taken(String id) =>
    throwsA(isA<ReminderSlotTaken>().having((e) => e.id, 'id', id));

void main() {
  late AppDatabase db;
  late ReminderRepository repository;

  setUp(() {
    db = openTestDatabase();
    // Each identifier is a millisecond after the last: those of the same
    // millisecond sort at random, and reads are in their order.
    var now = DateTime.utc(2026, 12, 23);
    repository = ReminderRepository(
      db,
      ids: UuidV7(clock: () => now = now.add(const Duration(milliseconds: 1))),
    );
  });

  tearDown(() => db.close());

  Future<List<Reminder>> stored() async {
    final read = await repository.watchAll().first;
    expect(read.isComplete, isTrue);
    return read.items;
  }

  /// A row as an import leaves it, bypassing the repository.
  Future<void> insert(
    String id,
    String kind, {
    String schedule = '{}',
    String params = '{}',
    bool enabled = false,
  }) => db
      .into(db.reminders)
      .insert(
        RemindersCompanion.insert(
          id: id,
          kind: kind,
          enabled: Value(enabled),
          schedule: schedule,
          params: params,
        ),
      );

  test('each kind is created off, read back, changed and deleted', () async {
    final created = [
      await repository.create((id) => HydrationReminder(id: id)),
      await repository.create(
        (id) => SupplementReminder(id: id, minuteOfDay: 540, label: 'Zinc'),
      ),
      await repository.create(
        (id) => SupplementReminder(id: id, minuteOfDay: 1260, label: 'Zinc'),
      ),
      await repository.create((id) => RedoseAlert(id: id)),
      await repository.create(_alert('MDMA')),
      await repository.create(_alert('LSD')),
    ];
    expect(await stored(), created);
    expect(created.every((r) => !r.enabled), isTrue);

    final on = created[3].withEnabled(enabled: true);
    await repository.setEnabled(on.id, enabled: true);
    final often = HydrationReminder(id: created[0].id, everyMinutes: 90);
    await repository.update(often);
    await repository.delete(created[1].id);
    expect(await stored(), [often, created[2], on, created[4], created[5]]);
  });

  test('a value out of range stores nothing', () async {
    await expectLater(
      repository.create((id) => HydrationReminder(id: id, everyMinutes: 5)),
      throwsArgumentError,
    );
    expect(await stored(), isEmpty);
  });

  test('one that is not stored is refused', () async {
    final missing = throwsA(
      isA<RecordNotFound>()
          .having((e) => e.table, 'table', JournalTable.reminder)
          .having((e) => e.id, 'id', _first),
    );
    await expectLater(repository.update(RedoseAlert(id: _first)), missing);
    await expectLater(repository.setEnabled(_first, enabled: true), missing);
    await expectLater(repository.delete(_first), missing);
  });

  test('a switch keeps an edit, and an edit keeps the switch', () async {
    final seen = await repository.create(
      (id) => SupplementReminder(id: id, minuteOfDay: 540, label: 'Zinc'),
    );
    SupplementReminder renamed({required bool enabled}) => SupplementReminder(
      id: seen.id,
      minuteOfDay: 600,
      label: 'Iron',
      enabled: enabled,
    );
    await repository.update(renamed(enabled: false));
    await repository.setEnabled(seen.id, enabled: true);
    expect(await stored(), [renamed(enabled: true)]);
    await repository.update(renamed(enabled: false));
    expect(await stored(), [renamed(enabled: true)]);
  });

  test('one that cannot be read can be switched off', () async {
    await insert(
      _first,
      'hydration',
      schedule: '{"everyMinutes": 5}',
      enabled: true,
    );
    await repository.setEnabled(_first, enabled: false);
    expect((await db.select(db.reminders).get()).single.enabled, isFalse);
  });

  group('one per slot', () {
    test('a second one of its kind or substance is not created', () async {
      final redose = await repository.create((id) => RedoseAlert(id: id));
      final mdma = await repository.create(_alert('MDMA'));
      await expectLater(
        repository.create((id) => RedoseAlert(id: id)),
        _taken(redose.id),
      );
      await expectLater(
        repository.create(_alert('MDMA', uses: 9)),
        _taken(mdma.id),
      );
      expect(await stored(), [redose, mdma]);
      expect('${ReminderSlotTaken(mdma.id)}', contains(mdma.id));
    });

    test('an alert does not move to the substance of another', () async {
      final mdma = await repository.create(_alert('MDMA'));
      final lsd = await repository.create(_alert('LSD'));
      await expectLater(
        repository.update(_alert('MDMA')(lsd.id)),
        _taken(mdma.id),
      );
      await repository.update(_alert('Ketamine')(lsd.id));
      expect(await stored(), [mdma, _alert('Ketamine')(lsd.id)]);
    });

    test('two an import left are edited, but only one is on', () async {
      await insert(_first, 'redose');
      await insert(_second, 'redose');
      await repository.setEnabled(_second, enabled: true);
      await expectLater(
        repository.setEnabled(_first, enabled: true),
        _taken(_second),
      );
      await repository.update(RedoseAlert(id: _first));
      await repository.setEnabled(_second, enabled: false);
      await repository.setEnabled(_first, enabled: true);
      expect(await stored(), [
        RedoseAlert(id: _first, enabled: true),
        RedoseAlert(id: _second),
      ]);
    });
  });

  group('custom substances', () {
    late CustomSubstanceRepository substances;
    setUp(
      () => substances = CustomSubstanceRepository(
        db,
        clock: FixedClock(DateTime.utc(2026, 12)),
      ),
    );

    test('an alert about one that is not stored is refused', () async {
      await expectLater(
        repository.create(_alert(UuidV7().next())),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.customSubstance,
          ),
        ),
      );
    });

    test('deleting one deletes its alert, and only its alert', () async {
      final tea = await substances.createSubstance(name: 'Tea', units: 'g');
      await repository.create(_alert(tea.id));
      // One that cannot be read goes too.
      await insert(
        _first,
        'frequency',
        params: '{"substanceRef": "${tea.id}", "uses": 0}',
      );
      final mdma = await repository.create(_alert('MDMA'));
      final label = await repository.create(
        (id) => SupplementReminder(id: id, minuteOfDay: 0, label: tea.id),
      );
      await substances.deleteSubstance(tea.id);
      expect(await stored(), [mdma, label]);
    });
  });

  test('rows that cannot be read are reported, and never block', () async {
    await insert(_first, 'hydration', schedule: '{"everyMinutes": 5}');
    await insert(_second, 'redose', schedule: '[]');
    const third = '019ad2a0-0000-7000-8000-0000000000d3';
    await insert(third, 'redose', params: '{"a": 1, "a": 2}');
    const fourth = '019AD2A0-0000-7000-8000-0000000000d4';
    await insert(fourth, 'redose');
    final read = await repository.watchAll().first;
    expect(read.items, isEmpty);
    expect(read.problems, [
      const SkippedRow(
        JournalTable.reminder,
        fourth,
        SkipReason.invalidIdentifier,
      ),
      for (final id in [_first, _second, third])
        SkippedRow(JournalTable.reminder, id, SkipReason.invalidValue),
    ]);
    // The user can write over one, or add the kind again.
    await repository.update(HydrationReminder(id: _first));
    final redose = await repository.create((id) => RedoseAlert(id: id));
    expect((await repository.watchAll().first).items, [
      HydrationReminder(id: _first),
      redose,
    ]);
  });

  test('all are switched off, also one that cannot be read', () async {
    await insert(_first, 'hydration', schedule: '{"everyMinutes": 5}');
    await db
        .update(db.reminders)
        .write(const RemindersCompanion(enabled: Value(true)));
    final redose = await repository.create(
      (id) => RedoseAlert(id: id, enabled: true),
    );
    await repository.disableAll();
    final rows = await db.select(db.reminders).get();
    expect(rows.map((row) => (row.id, row.enabled)), [
      (_first, false),
      (redose.id, false),
    ]);
  });

  test('one kind is switched off, also a row that cannot be read', () async {
    await insert(_first, 'hydration', schedule: '{"everyMinutes": 5}');
    await insert(_second, 'hydration', schedule: '{"everyMinutes": 60}');
    await db
        .update(db.reminders)
        .write(const RemindersCompanion(enabled: Value(true)));
    final redose = await repository.create(
      (id) => RedoseAlert(id: id, enabled: true),
    );
    await repository.disable(ReminderKind.hydration);
    final rows = await db.select(db.reminders).get();
    expect(rows.map((row) => (row.id, row.enabled)), [
      (_first, false),
      (_second, false),
      (redose.id, true),
    ]);
  });
}
