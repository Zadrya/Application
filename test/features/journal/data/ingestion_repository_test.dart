// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/experience_repository.dart';
import 'package:zadrya/features/journal/data/ingestion_repository.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/experience_grouping.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/journal/domain/models/ingestion_route.dart';
import 'package:zadrya/features/journal/domain/models/shulgin_rating.dart';

import 'journal_test_support.dart';

final now = DateTime.utc(2026, 12, 1, 12);

const oral = DatasetRoute(AdministrationRoute.oral);

IngestionDraft draft({
  DateTime? startAt,
  DateTime? endAt,
  bool isPlanned = false,
  String substanceRef = 'MDMA',
  String? consumerName,
  String? customUnitId,
  double? dose = 100,
}) => IngestionDraft(
  substanceRef: substanceRef,
  route: oral,
  units: 'mg',
  startAt: startAt ?? now,
  endAt: endAt,
  zoneId: 'Europe/Madrid',
  dose: dose,
  isPlanned: isPlanned,
  consumerName: consumerName,
  customUnitId: customUnitId,
);

Ingestion withChanges(
  Ingestion source, {
  DateTime? startAt,
  bool? isPlanned,
  String? consumerName,
  String? experienceId,
}) => Ingestion(
  id: source.id,
  experienceId: experienceId ?? source.experienceId,
  substanceRef: source.substanceRef,
  route: source.route,
  units: source.units,
  startAt: startAt ?? source.startAt,
  zoneId: source.zoneId,
  dose: source.dose,
  isPlanned: isPlanned ?? source.isPlanned,
  consumerName: consumerName ?? source.consumerName,
);

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late Duration window;
  late IngestionRepository repository;
  late ExperienceRepository experiences;

  setUp(() {
    db = openTestDatabase();
    clock = FixedClock(now);
    window = defaultGroupingWindow;
    repository = IngestionRepository(
      database: db,
      clock: clock,
      groupingWindow: () async => window,
    );
    experiences = ExperienceRepository(db);
  });

  tearDown(() => db.close());

  Future<List<Ingestion>> stored() async =>
      (await repository.watchAll().first).items;

  Future<Experience> experienceOf(String id) async =>
      (await experiences.watchOne(id).first).items.single;

  group('log', () {
    test('the first ingestion creates its experience', () async {
      final start = now.subtract(const Duration(hours: 1));
      final logged = await repository.log(draft(startAt: start));
      expect(logged.createdExperience, isTrue);
      expect(await stored(), [logged.ingestion]);
      final experience = await experienceOf(logged.ingestion.experienceId);
      expect(experience.createdAt, now);
      expect(experience.sortAt, start);
      expect(experience.title, '');
    });

    test('an ingestion within the window joins the experience', () async {
      final first = await repository.log(
        draft(startAt: now.subtract(const Duration(hours: 12))),
      );
      final second = await repository.log(draft());
      expect(second.createdExperience, isFalse);
      expect(second.ingestion.experienceId, first.ingestion.experienceId);
      expect(await countRows(db, 'experience'), 1);
    });

    test('an ingestion beyond the window starts a new experience', () async {
      final first = await repository.log(
        draft(
          startAt: now.subtract(const Duration(hours: 12, milliseconds: 1)),
        ),
      );
      final second = await repository.log(draft());
      expect(second.createdExperience, isTrue);
      expect(
        second.ingestion.experienceId,
        isNot(first.ingestion.experienceId),
      );
    });

    test('the user window is read at each log', () async {
      await repository.log(
        draft(startAt: now.subtract(const Duration(hours: 2))),
      );
      window = const Duration(hours: 1);
      final second = await repository.log(draft());
      expect(second.createdExperience, isTrue);
    });

    test('a long time range far back still anchors by its end', () async {
      final first = await repository.log(
        draft(
          startAt: now.subtract(const Duration(days: 3)),
          endAt: now.subtract(const Duration(hours: 1)),
        ),
      );
      final second = await repository.log(draft());
      expect(second.ingestion.experienceId, first.ingestion.experienceId);
    });

    test('a retroactive ingestion moves the sort time earlier', () async {
      final first = await repository.log(draft());
      final earlier = now.subtract(const Duration(hours: 3));
      await repository.log(draft(startAt: earlier));
      expect(
        (await experienceOf(first.ingestion.experienceId)).sortAt,
        earlier,
      );
    });

    test('a planned ingestion does not anchor a new one', () async {
      final planned = await repository.log(
        draft(startAt: now.add(const Duration(hours: 2)), isPlanned: true),
      );
      expect(
        (await experienceOf(planned.ingestion.experienceId)).sortAt,
        now.add(const Duration(hours: 2)),
      );
      final real = await repository.log(draft());
      expect(real.createdExperience, isTrue);
    });

    test('the user can choose an experience outside the window', () async {
      final old = await repository.log(
        draft(startAt: now.subtract(const Duration(days: 2))),
      );
      final chosen = await repository.log(
        draft(),
        override: ChooseExperience(old.ingestion.experienceId),
      );
      expect(chosen.ingestion.experienceId, old.ingestion.experienceId);
      expect(chosen.createdExperience, isFalse);
    });

    test('the user can force a new experience inside the window', () async {
      final first = await repository.log(draft());
      final forced = await repository.log(
        draft(),
        override: const ForceNewExperience(),
      );
      expect(forced.createdExperience, isTrue);
      expect(
        forced.ingestion.experienceId,
        isNot(first.ingestion.experienceId),
      );
    });

    test('a chosen experience that does not exist is refused', () async {
      final missing = UuidV7().next();
      await expectLater(
        repository.log(draft(), override: ChooseExperience(missing)),
        throwsA(
          isA<RecordNotFound>()
              .having((e) => e.table, 'table', JournalTable.experience)
              .having((e) => e.id, 'id', missing),
        ),
      );
      expect(await countRows(db, 'ingestion'), 0);
    });

    test('a future time is refused unless planned', () async {
      final ahead = now.add(const Duration(milliseconds: 1));
      await expectLater(
        repository.log(draft(startAt: ahead)),
        throwsA(isA<FutureIngestionNotPlanned>()),
      );
      await expectLater(
        repository.log(draft(startAt: now, endAt: ahead)),
        throwsA(isA<FutureIngestionNotPlanned>()),
      );
      expect(await countRows(db, 'ingestion'), 0);
      expect(await countRows(db, 'experience'), 0);
      await repository.log(draft(startAt: ahead, isPlanned: true));
      await repository.log(draft());
      expect(await countRows(db, 'ingestion'), 2);
    });

    test('a companion name joins the stored spelling', () async {
      await repository.log(draft(consumerName: 'Alex'));
      final second = await repository.log(draft(consumerName: ' alex '));
      final me = await repository.log(draft(consumerName: '  '));
      expect(second.ingestion.consumerName, 'Alex');
      expect(me.ingestion.consumerName, isNull);
      expect(await repository.watchCompanionNames().first, ['Alex']);
    });

    test(
      'companions are listed once per person, whatever was stored',
      () async {
        final logged = await repository.log(draft(consumerName: 'Sam'));
        final experienceId = logged.ingestion.experienceId;
        // Rows from before names were normalized, or from an import.
        for (final (index, name) in ['alex', ' Alex ', '   ', 'ALEX'].indexed) {
          await insertRawIngestion(
            db,
            id: '019ad2a0-0000-7000-8000-00000000009$index',
            experienceId: experienceId,
            consumerName: name,
          );
        }
        expect(await repository.watchCompanionNames().first, ['ALEX', 'Sam']);
        final next = await repository.log(draft(consumerName: 'aLeX'));
        expect(next.ingestion.consumerName, 'ALEX');
      },
    );

    test('a companion is spelled as most rows of the journal spell them, '
        'counted per row', () async {
      final logged = await repository.log(draft(consumerName: 'Alex'));
      final experienceId = logged.ingestion.experienceId;
      for (var i = 0; i < 9; i++) {
        await insertRawIngestion(
          db,
          id: '019ad2a0-0000-7000-8000-0000000001a$i',
          experienceId: experienceId,
          consumerName: 'Alex',
        );
      }
      await insertRawIngestion(
        db,
        id: '019ad2a0-0000-7000-8000-0000000001b0',
        experienceId: experienceId,
        consumerName: 'ALEX',
      );
      // Ten rows of "Alex" and one of "ALEX": "Alex", not the smallest.
      expect(await repository.watchCompanionNames().first, ['Alex']);
      final next = await repository.log(draft(consumerName: 'alex'));
      expect(next.ingestion.consumerName, 'Alex');
    });

    test('a custom substance must exist', () async {
      final missing = UuidV7().next();
      await expectLater(
        repository.log(draft(substanceRef: missing)),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.customSubstance,
          ),
        ),
      );
      final substance = await CustomSubstanceRepository(
        db,
        clock: clock,
      ).createSubstance(name: 'Kava', units: 'g');
      final logged = await repository.log(draft(substanceRef: substance.id));
      expect(logged.ingestion.substanceRef, substance.id);
    });

    test('a custom unit must exist', () async {
      final missing = UuidV7().next();
      await expectLater(
        repository.log(draft(customUnitId: missing)),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.customUnit,
          ),
        ),
      );
      final unit = await CustomSubstanceRepository(
        db,
        clock: clock,
      ).createUnit(substanceRef: 'MDMA', name: 'blue pill', unit: 'pill');
      final logged = await repository.log(draft(customUnitId: unit.id));
      expect(logged.ingestion.customUnitId, unit.id);
    });

    test('a custom unit of another substance is refused', () async {
      final units = CustomSubstanceRepository(db, clock: clock);
      final tab = await units.createUnit(
        substanceRef: 'LSD',
        name: 'tab',
        unit: 'tab',
      );
      final pill = await units.createUnit(
        substanceRef: 'MDMA',
        name: 'pill',
        unit: 'pill',
      );
      await expectLater(
        repository.log(draft(customUnitId: tab.id)),
        throwsA(
          isA<CustomUnitOfAnotherSubstance>().having(
            (e) => e.unitId,
            'unitId',
            tab.id,
          ),
        ),
      );
      await expectLater(
        repository.log(draft(substanceRef: 'LSD', customUnitId: pill.id)),
        throwsA(isA<CustomUnitOfAnotherSubstance>()),
      );
      expect(await countRows(db, 'ingestion'), 0);
      expect(await countRows(db, 'experience'), 0);
    });

    test('stores the substance color with the ingestion', () async {
      await repository.log(draft(), colorArgb: 0xFF00AA00);
      expect(await repository.watchSubstanceColors().first, {
        'MDMA': 0xFF00AA00,
      });
      await repository.setSubstanceColor('MDMA', 0xFF0000AA);
      expect(await repository.watchSubstanceColors().first, {
        'MDMA': 0xFF0000AA,
      });
    });

    test(
      'a color of a custom substance that is not stored is refused',
      () async {
        const missing = '019ad2a0-0000-7000-8000-0000000000c6';
        await expectLater(
          repository.setSubstanceColor(missing, 0xFF00AA00),
          throwsA(
            isA<RecordNotFound>().having(
              (e) => e.table,
              'table',
              JournalTable.customSubstance,
            ),
          ),
        );
        expect(await countRows(db, 'substance_color'), 0);
        await db
            .into(db.customSubstances)
            .insert(
              CustomSubstancesCompanion.insert(
                id: missing,
                name: 'Kava',
                units: 'g',
              ),
            );
        await repository.setSubstanceColor(missing, 0xFF00AA00);
        expect(await repository.watchSubstanceColors().first, {
          missing: 0xFF00AA00,
        });
      },
    );

    test('a color that is not 32 bits writes nothing', () async {
      await expectLater(
        repository.log(draft(), colorArgb: 0x100000000),
        throwsArgumentError,
      );
      expect(await countRows(db, 'ingestion'), 0);
      expect(await countRows(db, 'experience'), 0);
      await expectLater(
        repository.setSubstanceColor('MDMA', -1),
        throwsArgumentError,
      );
    });

    test('a value the value types refuse writes nothing', () async {
      await expectLater(
        repository.log(draft(substanceRef: ' ')),
        throwsArgumentError,
      );
      expect(await countRows(db, 'experience'), 0);
    });

    test('a failure after the experience is created rolls it back', () async {
      // Two generators with the same seed: the second one predicts the ids
      // the repository will use (the experience's, then the ingestion's).
      UuidV7 seeded() => UuidV7(clock: () => now, random: Random(7));
      final predict = seeded();
      final experienceId = predict.next();
      final ingestionId = predict.next();
      final other = UuidV7().next();
      await insertRawExperience(db, other);
      await insertRawIngestion(db, id: ingestionId, experienceId: other);
      final colliding = IngestionRepository(
        database: db,
        clock: clock,
        ids: seeded(),
      );
      await expectLater(
        colliding.log(draft(startAt: now.subtract(const Duration(days: 9)))),
        throwsA(
          isA<JournalStorageException>().having(
            (e) => e.toString(),
            'message',
            'JournalStorageException(SqliteException)',
          ),
        ),
      );
      expect(
        await experiences.watchOne(experienceId).first,
        isA<JournalRead<Experience>>().having((r) => r.items, 'items', isEmpty),
      );
      expect(await countRows(db, 'experience'), 1);
    });
  });

  group('tells the doses just logged', () {
    late List<String> told;

    setUp(() {
      told = [];
      repository.logged.listen(told.add);
    });

    test('once they are stored, not a planned or a refused one', () async {
      final logged = await repository.log(draft());
      await repository.log(draft(isPlanned: true));
      await expectLater(
        repository.log(draft(startAt: now.add(const Duration(hours: 1)))),
        throwsA(isA<FutureIngestionNotPlanned>()),
      );
      await pumpEventQueue();
      expect(told, [logged.ingestion.id]);
    });

    test('and one marked as taken, but no other edit', () async {
      final planned = (await repository.log(draft(isPlanned: true))).ingestion;
      final taken = withChanges(planned, isPlanned: false);
      await repository.edit(taken);
      await repository.edit(taken);
      await repository.edit(planned);
      await pumpEventQueue();
      expect(told, [planned.id]);
    });

    test('but not one whose edit waits for an answer', () async {
      final planned = (await repository.log(draft(isPlanned: true))).ingestion;
      final change = await repository.edit(
        withChanges(planned, isPlanned: false),
        override: const ForceNewExperience(),
      );
      expect(change, isA<NeedsEmptiedExperienceConfirmation>());
      await pumpEventQueue();
      expect(told, isEmpty);
    });
  });

  group('edit', () {
    test('a new time keeps the experience and its sort time follows', () async {
      final logged = await repository.log(draft());
      final later = now.subtract(const Duration(days: 3));
      final change = await repository.edit(
        withChanges(logged.ingestion, startAt: later),
      );
      expect(change, isA<IngestionChangeApplied>());
      final edited = (change as IngestionChangeApplied).ingestion!;
      expect(edited.experienceId, logged.ingestion.experienceId);
      expect(await stored(), [edited]);
      expect((await experienceOf(edited.experienceId)).sortAt, later);
    });

    test('normalizes the companion name', () async {
      await repository.log(draft(consumerName: 'Sam'));
      final logged = await repository.log(draft());
      final change = await repository.edit(
        withChanges(logged.ingestion, consumerName: 'SAM'),
      ) as IngestionChangeApplied;
      expect(change.ingestion!.consumerName, 'Sam');
    });

    test('an ingestion that is not stored is refused', () async {
      final logged = await repository.log(draft());
      await repository.delete(
        logged.ingestion.id,
        deleteEmptiedExperience: true,
      );
      await expectLater(
        repository.edit(logged.ingestion),
        throwsA(isA<RecordNotFound>()),
      );
    });

    test('a custom unit of another substance is refused', () async {
      final units = CustomSubstanceRepository(db, clock: clock);
      final pill = await units.createUnit(
        substanceRef: 'MDMA',
        name: 'pill',
        unit: 'pill',
      );
      final logged = await repository.log(draft(customUnitId: pill.id));
      final source = logged.ingestion;
      Ingestion asSubstance(String substanceRef) => Ingestion(
        id: source.id,
        experienceId: source.experienceId,
        substanceRef: substanceRef,
        route: source.route,
        units: source.units,
        startAt: source.startAt,
        zoneId: source.zoneId,
        dose: source.dose,
        customUnitId: pill.id,
      );
      await expectLater(
        repository.edit(asSubstance('LSD')),
        throwsA(isA<CustomUnitOfAnotherSubstance>()),
      );
      expect(await stored(), [source]);
      final change =
          await repository.edit(asSubstance('MDMA')) as IngestionChangeApplied;
      expect(change.ingestion!.customUnitId, pill.id);
    });

    test('a row now stored in another experience is refused', () async {
      final logged = await repository.log(draft());
      final stale = withChanges(
        logged.ingestion,
        experienceId: UuidV7().next(),
      );
      await expectLater(
        repository.edit(stale),
        throwsA(
          isA<IngestionMoved>().having((e) => e.id, 'id', logged.ingestion.id),
        ),
      );
    });

    test('a planned ingestion turned real must not be in the future', () async {
      final planned = await repository.log(
        draft(startAt: now.add(const Duration(hours: 1)), isPlanned: true),
      );
      await expectLater(
        repository.edit(withChanges(planned.ingestion, isPlanned: false)),
        throwsA(isA<FutureIngestionNotPlanned>()),
      );
      expect((await stored()).single.isPlanned, isTrue);
      final real = await repository.edit(
        withChanges(planned.ingestion, isPlanned: false, startAt: now),
      ) as IngestionChangeApplied;
      expect(real.ingestion!.isPlanned, isFalse);
      expect((await experienceOf(real.ingestion!.experienceId)).sortAt, now);
    });

    test('a move of one of several updates both sort times', () async {
      final target = await repository.log(
        draft(startAt: now.subtract(const Duration(days: 5))),
      );
      final first = await repository.log(
        draft(startAt: now.subtract(const Duration(hours: 2))),
      );
      final second = await repository.log(draft());
      final change = await repository.edit(
        first.ingestion,
        override: ChooseExperience(target.ingestion.experienceId),
      ) as IngestionChangeApplied;
      expect(change.deletedExperienceId, isNull);
      expect(change.ingestion!.experienceId, target.ingestion.experienceId);
      expect((await experienceOf(second.ingestion.experienceId)).sortAt, now);
      expect(
        (await experienceOf(target.ingestion.experienceId)).sortAt,
        now.subtract(const Duration(days: 5)),
      );
    });

    test('moving the last ingestion asks first, then deletes', () async {
      final target = await repository.log(
        draft(startAt: now.subtract(const Duration(days: 5))),
      );
      final alone = await repository.log(draft());
      final old = alone.ingestion.experienceId;
      await experiences.addRating(old, at: now, option: ShulginOption.plus);
      final override = ChooseExperience(target.ingestion.experienceId);
      final asked = await repository.edit(alone.ingestion, override: override);
      expect(
        asked,
        isA<NeedsEmptiedExperienceConfirmation>().having(
          (c) => c.experienceId,
          'experienceId',
          old,
        ),
      );
      expect((await stored()).map((i) => i.experienceId), contains(old));
      final done = await repository.edit(
        alone.ingestion,
        override: override,
        deleteEmptiedExperience: true,
      ) as IngestionChangeApplied;
      expect(done.deletedExperienceId, old);
      expect(
        await experiences.watchOne(old).first,
        isA<JournalRead<Experience>>().having((r) => r.items, 'items', isEmpty),
      );
      expect(await countRows(db, 'shulgin_rating'), 0);
      expect((await stored()).map((i) => i.experienceId).toSet(), {
        target.ingestion.experienceId,
      });
    });

    test('forcing a new experience creates it', () async {
      final first = await repository.log(
        draft(startAt: now.subtract(const Duration(hours: 1))),
      );
      final second = await repository.log(draft());
      final change = await repository.edit(
        second.ingestion,
        override: const ForceNewExperience(),
      ) as IngestionChangeApplied;
      final moved = change.ingestion!;
      expect(moved.experienceId, isNot(first.ingestion.experienceId));
      final created = await experienceOf(moved.experienceId);
      expect((created.createdAt, created.sortAt), (now, now));
    });

    test('a chosen experience that does not exist is refused', () async {
      final logged = await repository.log(draft());
      await expectLater(
        repository.edit(
          logged.ingestion,
          override: ChooseExperience(UuidV7().next()),
          deleteEmptiedExperience: true,
        ),
        throwsA(isA<RecordNotFound>()),
      );
      expect(await stored(), [logged.ingestion]);
    });
  });

  group('delete', () {
    test('one of several updates the sort time', () async {
      final first = await repository.log(
        draft(startAt: now.subtract(const Duration(hours: 2))),
      );
      final second = await repository.log(draft());
      final change =
          await repository.delete(first.ingestion.id) as IngestionChangeApplied;
      expect((change.ingestion, change.deletedExperienceId), (null, null));
      expect(await stored(), [second.ingestion]);
      expect((await experienceOf(second.ingestion.experienceId)).sortAt, now);
    });

    test('the last one asks first, then deletes the experience', () async {
      final logged = await repository.log(draft());
      final id = logged.ingestion.experienceId;
      await experiences.addTimedNote(id, at: now, text: 'water', colorArgb: 0);
      final asked = await repository.delete(logged.ingestion.id);
      expect(asked, isA<NeedsEmptiedExperienceConfirmation>());
      expect(await stored(), [logged.ingestion]);
      final done = await repository.delete(
        logged.ingestion.id,
        deleteEmptiedExperience: true,
      ) as IngestionChangeApplied;
      expect(done.deletedExperienceId, id);
      expect(await countRows(db, 'experience'), 0);
      expect(await countRows(db, 'timed_note'), 0);
    });

    test('a row the mapper skips still keeps its experience', () async {
      final logged = await repository.log(draft());
      final id = logged.ingestion.experienceId;
      await insertRawIngestion(
        db,
        id: UuidV7().next(),
        experienceId: id,
        route: ' ',
        startAt: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      final change = await repository.delete(
        logged.ingestion.id,
      ) as IngestionChangeApplied;
      expect(change.deletedExperienceId, isNull);
      // No readable ingestion is left, so the sort time stays as it was.
      expect((await experienceOf(id)).sortAt, now);
      expect(await countRows(db, 'ingestion'), 1);
    });

    test('an ingestion that is not stored is refused', () async {
      await expectLater(
        repository.delete(UuidV7().next()),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.ingestion,
          ),
        ),
      );
    });
  });

  group('reads', () {
    test(
      'what is stored reads as the stream does, problems included',
      () async {
        final late = (await repository.log(draft())).ingestion;
        await repository.log(
          draft(
            startAt: now.subtract(const Duration(hours: 1)),
            substanceRef: 'Caffeine',
          ),
        );
        await insertRawIngestion(
          db,
          id: '019ad2a0-0000-7000-8000-000000000001',
          experienceId: late.experienceId,
          substanceRef: ' ',
        );
        final stored = await repository.stored();
        final streamed = await repository.watchAll().first;
        expect(stored.read().items, streamed.items);
        expect(stored.read().items, hasLength(2));
        expect(stored.read().problems, streamed.problems);
        expect(stored.read().problems.single, isA<SkippedRow>());
        expect(stored.substanceRefs, {'MDMA', 'Caffeine', ' '});

        await db.customStatement('ALTER TABLE ingestion RENAME TO away');
        await expectLater(
          repository.stored(),
          throwsA(isA<JournalStorageException>()),
        );
      },
    );

    test('report rows they skip or change', () async {
      final experience = UuidV7().next();
      await insertRawExperience(db, experience);
      final blank = UuidV7().next();
      final utc = UuidV7().next();
      await insertRawIngestion(
        db,
        id: blank,
        experienceId: experience,
        substanceRef: ' ',
      );
      await insertRawIngestion(
        db,
        id: utc,
        experienceId: experience,
        tz: '+01:00',
        startAt: 5,
      );
      final read = await repository.watchForExperience(experience).first;
      expect(read.items.single.zoneId, 'UTC');
      expect(read.problems, [
        SkippedRow(JournalTable.ingestion, blank, SkipReason.blankSubstance),
        ZoneReadAsUtc(utc),
      ]);
    });

    test('between two instants, by interval', () async {
      const day = Duration(days: 1);
      final a = await repository.log(
        draft(startAt: now.subtract(day * 3), endAt: now.subtract(day * 2)),
      );
      final b = await repository.log(draft(startAt: now.subtract(day)));
      final c = await repository.log(draft());
      final read = await repository
          .watchBetween(now.subtract(day * 2), now)
          .first;
      expect(read.items, [a.ingestion, b.ingestion]);
      expect(c.ingestion.startAt, now);
    });

    test('streams emit again after a write', () async {
      final events = repository.watchAll().map((r) => r.items.length);
      final expectation = expectLater(events, emitsInOrder([0, 1]));
      await pumpEventQueue();
      await repository.log(draft());
      await expectation;
    });
  });
}
