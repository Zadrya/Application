// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/database/uuid_v7.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/journal/data/custom_substance_repository.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/journal/data/journal_read.dart';
import 'package:zadrya/features/journal/domain/models/custom_substance.dart';
import 'package:zadrya/features/journal/domain/models/custom_unit.dart';

import 'journal_test_support.dart';

final now = DateTime.utc(2026, 12, 1, 12);

void main() {
  late AppDatabase db;
  late CustomSubstanceRepository repository;
  final ids = UuidV7();

  setUp(() {
    db = openTestDatabase();
    repository = CustomSubstanceRepository(db, clock: FixedClock(now));
  });

  tearDown(() => db.close());

  Future<void> useInIngestion({String? substanceRef, String? unitId}) async {
    final experience = ids.next();
    await insertRawExperience(db, experience);
    await db
        .into(db.ingestions)
        .insert(
          IngestionsCompanion.insert(
            id: ids.next(),
            experienceId: experience,
            substanceRef: substanceRef ?? 'MDMA',
            route: 'oral',
            units: 'mg',
            startAt: 0,
            tz: 'UTC',
            customUnitId: Value(unitId),
          ),
        );
  }

  group('custom substances', () {
    test('are created, listed by name, changed and deleted', () async {
      final kratom = await repository.createSubstance(
        name: 'Kratom',
        units: 'g',
      );
      final kava = await repository.createSubstance(
        name: 'Kava',
        units: 'g',
        description: 'Root',
      );
      expect((await repository.watchSubstances().first).items, [kava, kratom]);
      final renamed = CustomSubstance(
        id: kava.id,
        name: 'Kava kava',
        units: 'g',
      );
      await repository.updateSubstance(renamed);
      await repository.deleteSubstance(kratom.id);
      expect((await repository.watchSubstances().first).items, [renamed]);
    });

    test('a blank name or unit is refused', () async {
      await expectLater(
        repository.createSubstance(name: ' ', units: 'g'),
        throwsArgumentError,
      );
      await expectLater(
        repository.createSubstance(name: 'Kava', units: ''),
        throwsArgumentError,
      );
      expect(await countRows(db, 'custom_substance'), 0);
    });

    test('one in use by an ingestion or a unit is kept', () async {
      final used = await repository.createSubstance(name: 'A', units: 'g');
      await useInIngestion(substanceRef: used.id);
      await expectLater(
        repository.deleteSubstance(used.id),
        throwsA(isA<CustomSubstanceInUse>()),
      );
      final withUnit = await repository.createSubstance(name: 'B', units: 'g');
      await repository.createUnit(
        substanceRef: withUnit.id,
        baseUnit: 'g',
        name: 'cup',
        unit: 'cup',
      );
      await expectLater(
        repository.deleteSubstance(withUnit.id),
        throwsA(
          isA<CustomSubstanceInUse>().having((e) => e.id, 'id', withUnit.id),
        ),
      );
      expect(await countRows(db, 'custom_substance'), 2);
    });

    for (final (what, use) in [
      (
        'an ingestion',
        (CustomSubstance s) => useInIngestion(substanceRef: s.id),
      ),
      (
        'a custom unit',
        (CustomSubstance s) => repository.createUnit(
          substanceRef: s.id,
          baseUnit: 'g',
          name: 'cup',
          unit: 'cup',
        ),
      ),
      (
        'an archived custom unit',
        (CustomSubstance s) async {
          final cup = await repository.createUnit(
            substanceRef: s.id,
            baseUnit: 'g',
            name: 'cup',
            unit: 'cup',
            dosePerUnit: 100,
          );
          await repository.updateUnit(
            CustomUnit(
              id: cup.id,
              substanceRef: cup.substanceRef,
              name: cup.name,
              unit: cup.unit,
              dosePerUnit: cup.dosePerUnit,
              isEstimate: cup.isEstimate,
              archived: true,
              createdAt: cup.createdAt,
            ),
          );
        },
      ),
    ]) {
      test('the unit of one used by $what cannot change, its name and '
          'description can', () async {
        final tea = await repository.createSubstance(name: 'Tea', units: 'g');
        await use(tea);
        await expectLater(
          repository.updateSubstance(
            CustomSubstance(id: tea.id, name: 'Kava', units: 'mg'),
          ),
          throwsA(
            isA<CustomSubstanceInUse>().having((e) => e.id, 'id', tea.id),
          ),
        );
        expect((await repository.watchSubstances().first).items, [tea]);

        final renamed = CustomSubstance(
          id: tea.id,
          name: 'Green tea',
          units: 'g',
          description: 'Leaves',
        );
        await repository.updateSubstance(renamed);
        expect((await repository.watchSubstances().first).items, [renamed]);
      });
    }

    test('the unit of one that nothing uses can be corrected', () async {
      final tea = await repository.createSubstance(name: 'Tea', units: 'g');
      final other = await repository.createSubstance(name: 'Kava', units: 'g');
      await useInIngestion(substanceRef: other.id);
      final corrected = CustomSubstance(id: tea.id, name: 'Tea', units: 'ml');
      await repository.updateSubstance(corrected);
      expect((await repository.watchSubstances().first).items, [
        other,
        corrected,
      ]);
    });

    test('its use counts its ingestions and units as they change', () async {
      final tea = await repository.createSubstance(name: 'Tea', units: 'g');
      final use = StreamIterator(repository.watchUse(tea.id));
      addTearDown(use.cancel);
      expect(await use.moveNext(), isTrue);
      expect(use.current, (ingestions: 0, units: 0));

      await useInIngestion(substanceRef: tea.id);
      expect(await use.moveNext(), isTrue);
      expect(use.current, (ingestions: 1, units: 0));

      await repository.createUnit(
        substanceRef: tea.id,
        baseUnit: 'g',
        name: 'cup',
        unit: 'cup',
      );
      expect(await use.moveNext(), isTrue);
      expect(use.current, (ingestions: 1, units: 1));

      // Another substance changes nothing here.
      await useInIngestion();
      expect(await repository.watchUse(tea.id).first, (
        ingestions: 1,
        units: 1,
      ));
    });

    test('deleting one deletes its color, and only its color', () async {
      final kava = await repository.createSubstance(name: 'Kava', units: 'g');
      for (final ref in [kava.id, 'MDMA']) {
        await db
            .into(db.substanceColors)
            .insert(
              SubstanceColorsCompanion.insert(substanceRef: ref, colorArgb: 1),
            );
      }
      await repository.deleteSubstance(kava.id);
      final colors = await db.select(db.substanceColors).get();
      expect(colors.map((c) => c.substanceRef), ['MDMA']);
    });

    test('one that is not stored is refused', () async {
      final missing = CustomSubstance(id: ids.next(), name: 'A', units: 'g');
      await expectLater(
        repository.updateSubstance(missing),
        throwsA(isA<RecordNotFound>()),
      );
      await expectLater(
        repository.deleteSubstance(missing.id),
        throwsA(isA<RecordNotFound>()),
      );
    });

    test('a blank stored name is skipped and reported', () async {
      final id = ids.next();
      await db
          .into(db.customSubstances)
          .insert(
            CustomSubstancesCompanion.insert(id: id, name: '', units: 'g'),
          );
      final read = await repository.watchSubstances().first;
      expect(read.items, isEmpty);
      expect(read.problems, [
        SkippedRow(JournalTable.customSubstance, id, SkipReason.invalidValue),
      ]);
    });
  });

  group('custom units', () {
    test('of a custom substance counted in another unit than the form showed '
        'is refused, also when none was given', () async {
      final kanna = await repository.createSubstance(name: 'Kanna', units: 'g');
      await repository.updateSubstance(
        CustomSubstance(id: kanna.id, name: 'Kanna', units: 'mg'),
      );
      Future<CustomUnit> create(String? baseUnit) => repository.createUnit(
        substanceRef: kanna.id,
        baseUnit: baseUnit,
        name: 'capsule',
        unit: 'capsule',
        dosePerUnit: 2,
      );
      for (final baseUnit in ['g', null]) {
        await expectLater(
          create(baseUnit),
          throwsA(
            isA<CustomSubstanceUnitChanged>().having(
              (e) => e.id,
              'id',
              kanna.id,
            ),
          ),
        );
      }
      expect(await countRows(db, 'custom_unit'), 0);
      expect((await create('mg')).dosePerUnit, 2);
    });

    test('are created now, listed, archived and changed', () async {
      final pill = await repository.createUnit(
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 120,
        isEstimate: true,
      );
      expect(pill.createdAt, now);
      final tab = await repository.createUnit(
        substanceRef: 'LSD',
        name: 'tab',
        unit: 'tab',
      );
      expect((await repository.watchUnits().first).items, [tab, pill]);
      final archived = CustomUnit(
        id: pill.id,
        substanceRef: 'MDMA',
        name: 'blue pill',
        unit: 'pill',
        dosePerUnit: 120,
        isEstimate: true,
        archived: true,
        createdAt: now,
      );
      await repository.updateUnit(archived);
      expect((await repository.watchUnitsFor('MDMA').first).items, isEmpty);
      expect(
        (await repository.watchUnitsFor('MDMA', includeArchived: true).first)
            .items,
        [archived],
      );
      expect((await repository.watchUnits().first).items, [tab, archived]);
    });

    test('of a custom substance need it stored', () async {
      await expectLater(
        repository.createUnit(substanceRef: ids.next(), name: 'a', unit: 'a'),
        throwsA(
          isA<RecordNotFound>().having(
            (e) => e.table,
            'table',
            JournalTable.customSubstance,
          ),
        ),
      );
      expect(await countRows(db, 'custom_unit'), 0);
    });

    test('one in use is kept: archive it instead', () async {
      final unit = await repository.createUnit(
        substanceRef: 'MDMA',
        name: 'pill',
        unit: 'pill',
      );
      await useInIngestion(unitId: unit.id);
      await expectLater(
        repository.deleteUnit(unit.id),
        throwsA(isA<CustomUnitInUse>().having((e) => e.id, 'id', unit.id)),
      );
      final unused = await repository.createUnit(
        substanceRef: 'MDMA',
        name: 'cap',
        unit: 'cap',
      );
      await repository.deleteUnit(unused.id);
      expect(await countRows(db, 'custom_unit'), 1);
    });

    test('the ones in use are told as doses are logged', () async {
      final [pill, cap] = [
        for (final name in ['pill', 'cap'])
          await repository.createUnit(
            substanceRef: 'MDMA',
            name: name,
            unit: name,
          ),
      ];
      final used = StreamIterator(repository.watchUsedUnits());
      addTearDown(used.cancel);
      expect(await used.moveNext(), isTrue);
      expect(used.current, isEmpty);

      await useInIngestion(unitId: pill.id);
      expect(await used.moveNext(), isTrue);
      expect(used.current, {pill.id});

      await useInIngestion();
      await useInIngestion(unitId: pill.id);
      await useInIngestion(unitId: cap.id);
      expect(await repository.watchUsedUnits().first, {pill.id, cap.id});
    });

    group('in use', () {
      late CustomUnit pill;

      CustomUnit changed({
        String? substanceRef,
        String? name,
        String? unit,
        double? dosePerUnit,
        bool? isEstimate,
        bool? archived,
      }) => CustomUnit(
        id: pill.id,
        substanceRef: substanceRef ?? pill.substanceRef,
        name: name ?? pill.name,
        unit: unit ?? pill.unit,
        dosePerUnit: dosePerUnit ?? pill.dosePerUnit,
        isEstimate: isEstimate ?? pill.isEstimate,
        archived: archived ?? pill.archived,
        createdAt: pill.createdAt,
      );

      setUp(() async {
        pill = await repository.createUnit(
          substanceRef: 'MDMA',
          name: 'blue pill',
          unit: 'pill',
          dosePerUnit: 120,
        );
        await useInIngestion(unitId: pill.id);
      });

      final meaningChanges =
          <
            String,
            CustomUnit Function(
              CustomUnit Function({
                String? substanceRef,
                String? name,
                String? unit,
                double? dosePerUnit,
                bool? isEstimate,
                bool? archived,
              }),
            )
          >{
            'its substance': (c) => c(substanceRef: 'LSD'),
            'its unit': (c) => c(unit: 'tablet'),
            'its dose per unit': (c) => c(dosePerUnit: 100),
            'its estimate flag': (c) => c(isEstimate: true),
          };
      for (final MapEntry(key: what, value: change) in meaningChanges.entries) {
        test('keeps $what: archive and create a new one instead', () async {
          await expectLater(
            repository.updateUnit(change(changed)),
            throwsA(isA<CustomUnitInUse>().having((e) => e.id, 'id', pill.id)),
          );
          expect((await repository.watchUnits().first).items, [pill]);
        });
      }

      test('may be renamed and archived', () async {
        final renamed = changed(name: 'old blue pill', archived: true);
        await repository.updateUnit(renamed);
        expect((await repository.watchUnits().first).items, [renamed]);
      });
    });

    test('an unused one may change its dose', () async {
      final pill = await repository.createUnit(
        substanceRef: 'MDMA',
        name: 'pill',
        unit: 'pill',
        dosePerUnit: 120,
      );
      final corrected = CustomUnit(
        id: pill.id,
        substanceRef: 'LSD',
        name: 'tab',
        unit: 'tab',
        dosePerUnit: 100,
        isEstimate: true,
        createdAt: pill.createdAt,
      );
      await repository.updateUnit(corrected);
      expect((await repository.watchUnits().first).items, [corrected]);
    });

    test('one that is not stored is refused', () async {
      await expectLater(
        repository.deleteUnit(ids.next()),
        throwsA(isA<RecordNotFound>()),
      );
      await expectLater(
        repository.updateUnit(
          CustomUnit(
            id: ids.next(),
            substanceRef: 'MDMA',
            name: 'a',
            unit: 'a',
            createdAt: now,
          ),
        ),
        throwsA(isA<RecordNotFound>()),
      );
    });
  });
}
