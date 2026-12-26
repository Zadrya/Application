// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/domain/substance_colors.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/features/backup/data/import_writer.dart';
import 'package:zadrya/features/backup/data/journal_snapshot.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/journal/data/row_mapping.dart';
import 'package:zadrya/features/journal/domain/models/experience.dart';
import 'package:zadrya/features/journal/domain/models/ingestion.dart';
import 'package:zadrya/features/reminders/domain/reminder.dart';

import '../../journal/data/journal_test_support.dart';
import '../domain/pwj/pwj_cases.dart';
import '../merge_cases.dart';

/// The write of an import (UC-12, docs/adr/0049-writing-an-import.md): the
/// journal afterwards is what the plan said, or what it was before.
void main() {
  late AppDatabase db;
  late ImportWriter writer;

  void open([QueryInterceptor? interceptor]) {
    final executor = NativeDatabase.memory(
      setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
    );
    db = AppDatabase(
      interceptor == null ? executor : executor.interceptWith(interceptor),
    );
    writer = ImportWriter(db, run: _here, batchSize: 2);
  }

  setUp(open);
  tearDown(() => db.close());

  Future<ExportDocument> readBack() => readJournalSnapshot(
    db,
    appVersion: '1.0.0',
    datasetVersion: '1.0.0',
    clock: FixedClock(mergeTime(0)),
  );

  Future<ImportPlan> import(
    IncomingJournal file,
    ImportMode mode, [
    Set<String> taken = const {},
  ]) async {
    final preview = await writer.preview(file, mode, taken: taken);
    final outcome = await writer.write(preview, wording: _wording);
    expect(outcome, isA<ImportWritten>());
    expect((outcome as ImportWritten).plan, same(preview.plan));
    return outcome.plan;
  }

  Future<void> expectSound() async {
    expect(
      (await db.customSelect('PRAGMA foreign_keys').getSingle()).data.values,
      [1],
    );
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  }

  Future<void> expectNothingToAdd(IncomingJournal file) async {
    final before = await _dump(db);
    final again = await import(file, ImportMode.merge);
    for (final MapEntry(:key, :value) in again.counts.entries) {
      expect(value.inserted, 0, reason: '${key.name} on a second import');
      expect(value.updated, 0, reason: '${key.name} on a second import');
    }
    expect(await _dump(db), before);
  }

  group('a merge leaves the journal its plan describes', () {
    for (final c in jsonList(mergeCases, 'merge')) {
      test(c['name']! as String, () async {
        final device = mergeDocument(c['device']! as Json);
        await _seed(db, device);
        final plan = await import(
          mergeIncoming(c),
          ImportMode.merge,
          mergeTaken(c),
        );
        expect(planView(plan), c['expect']);
        expect(
          await readBack(),
          _asRead(appliedTo(device, plan), plan, settings: device.settings),
        );
        await expectSound();
        await expectNothingToAdd(mergeIncoming(c, 5000));
      });
    }
  });

  group('a replace leaves the journal of the file', () {
    for (final c in jsonList(mergeCases, 'replace')) {
      test(c['name']! as String, () async {
        final device = mergeDocument(c['device']! as Json);
        await _seed(db, device);
        final file = mergeIncoming(c);
        final plan = await import(file, ImportMode.replace);
        expect(planView(plan), c['expect']);
        expect(
          await readBack(),
          _asRead(
            _journal(
              file,
              reminders:
                  file.reminders ??
                  [
                    for (final m in device.reminders)
                      if (!plan.reminderDeletes.contains(m.id)) m,
                  ],
            ),
            plan,
            settings: switch (file.settings) {
              null => device.settings,
              final settings => {
                ...settings,
                // The device's, whatever the file says.
                datasetUpdatesSetting: device.settings[datasetUpdatesSetting],
              }..removeWhere((_, value) => value == null),
            },
            remindersOff: file.reminders != null,
          ),
        );
        await expectSound();
      });
    }
  });

  group('a PsychonautWiki Journal file', () {
    for (final c in pwjCasesOf('files')) {
      for (final mode in ImportMode.values) {
        test('${c['name']} (${mode.name})', () async {
          final file = _pwj(c);
          final device = mergeDocument(_rich);
          await _seed(db, device);
          final plan = await import(file, mode);
          final expected = mode == ImportMode.merge
              ? appliedTo(device, plan)
              : _journal(file, reminders: device.reminders);
          expect(
            await readBack(),
            _asRead(
              expected,
              plan,
              settings: device.settings,
              remindersOff: false,
            ),
          );
          await expectSound();
          await expectNothingToAdd(file);
        });
      }
    }

    test('values without a field are worded at the end of the notes', () async {
      final file = mergeIncoming({
        'format': 'pwjJson',
        'additions': ['e1', 'i1', 'i2'],
        'file': {
          'experiences': [
            {
              'id': 'e1',
              'text': 'By the sea.',
              'ingestions': [
                {'id': 'i1', 'notes': 'With food.'},
                {'id': 'i2', 'at': 5},
              ],
            },
          ],
        },
      });
      await import(file, ImportMode.merge);
      final experience = await db.select(db.experiences).getSingle();
      expect(experience.notes, 'By the sea.\n\n[PwjOverallRating]');
      final ingestions = await (db.select(
        db.ingestions,
      )..orderBy([(i) => OrderingTerm.asc(i.id)])).get();
      expect(ingestions.map((i) => i.notes), [
        'With food.\n\n[PwjOverallRating]',
        '[PwjOverallRating]',
      ]);
    });
  });

  group('the text of files that merge, one after the other', () {
    for (final c in jsonList(mergeCases, 'texts')) {
      test(c['name']! as String, () async {
        await _seed(db, mergeDocument(c['device']! as Json));
        for (final (i, step) in jsonList(c, 'steps').indexed) {
          final preview = await writer.preview(
            mergeIncoming(step),
            ImportMode.merge,
          );
          await writer.write(
            preview,
            wording: ImportWording(
              addition: _wording.addition,
              titleLabel: 'Label $i',
            ),
          );
          final row = await db.select(db.experiences).getSingle();
          expect([row.title, row.notes], step['text']);
          final edit = step['edit'] as Json?;
          if (edit?.values.single case [
            final String title,
            final String notes,
          ]) {
            await db
                .update(db.experiences)
                .write(
                  ExperiencesCompanion(
                    title: Value(title),
                    notes: Value(notes),
                  ),
                );
          }
        }
      });
    }
  });

  group('a dose planned here and taken in the file', () {
    test('is refused when it is no longer planned', () async {
      await _seed(db, mergeDocument(_rich));
      final asked = await writer.preview(_richFile(), ImportMode.merge);
      final taken = {asked.plan.plannedHereTakenInFile.single.id};
      await db.customStatement('UPDATE ingestion SET is_planned = 0');
      for (final mode in ImportMode.values) {
        await expectLater(
          writer.preview(_richFile(), mode, taken: taken),
          throwsA(
            isA<ImportQuestionOutdated>().having(
              (e) => '$e',
              'text',
              'ImportQuestionOutdated()',
            ),
          ),
        );
      }
    });

    test('is asked about again when the journal changed', () async {
      await _seed(db, mergeDocument(_rich));
      final asked = await writer.preview(_richFile(), ImportMode.merge);
      final taken = {asked.plan.plannedHereTakenInFile.single.id};
      final confirmed = await writer.preview(
        _richFile(),
        ImportMode.merge,
        taken: taken,
      );
      expect(confirmed.plan.ingestionUpdates, hasLength(1));
      await db.customStatement("UPDATE experience SET title = 'Edited'");
      final outcome = await writer.write(confirmed, wording: _wording);
      final plan = (outcome as ImportJournalChanged).preview.plan;
      expect(plan.ingestionUpdates, isEmpty);
      expect(plan.plannedHereTakenInFile.single.id, taken.single);
    });

    test('gets an addition only when its notes lack it', () async {
      final c = jsonList(mergeCases, 'merge').firstWhere(
        (c) => (c['name']! as String).contains('brings its additions'),
      );
      await _seed(db, mergeDocument(c['device']! as Json));
      await db.customStatement(
        "UPDATE ingestion SET notes = 'mine\n\n[PwjOverallRating]'",
      );
      await import(mergeIncoming(c), ImportMode.merge, mergeTaken(c));
      final row = await db.select(db.ingestions).getSingle();
      expect(row.isPlanned, isFalse);
      expect(row.notes, 'mine\n\n[PwjOverallRating]');
    });
  });

  test('a color takes the place of one a deleted substance left', () async {
    final file = mergeIncoming({
      'file': {
        'customSubstances': [
          {'id': 's1', 'name': 'Tea', 'units': 'mg'},
        ],
        'colors': [
          ['s1', 7],
        ],
      },
    });
    final id = file.customSubstances.single.id;
    await db
        .into(db.substanceColors)
        .insert(
          SubstanceColorsCompanion.insert(substanceRef: id, colorArgb: 1),
        );
    await import(file, ImportMode.merge);
    final color = await db.select(db.substanceColors).getSingle();
    expect((color.substanceRef, color.colorArgb), (id, 7));
  });

  group('a frequency alert whose custom substance is gone', () {
    const alert = {
      'customSubstances': [
        {'id': 's1', 'name': 'Tea', 'units': 'mg'},
      ],
      'reminders': [
        {'id': 'm1', 'substance': 's1', 'enabled': true},
        {'id': 'm2', 'substance': 'MDMA', 'enabled': true},
      ],
    };

    test('goes with it, so the journal can be exported and merged', () async {
      await _seed(db, mergeDocument(alert));
      final file = mergeIncoming(const {
        'format': 'pwjJson',
        'file': <String, Object?>{},
      });
      final plan = await import(file, ImportMode.replace);
      expect(plan.canExportFirst, isTrue);
      expect(plan.counts[ImportRecordKind.reminder]!.removed, 1);
      final left = await db.select(db.reminders).getSingle();
      expect((mergeName(left.id), left.enabled), ('m2', true));
      expect((await readBack()).reminders, hasLength(1));
      await expectNothingToAdd(file);
    });

    test('left by an earlier build, refuses nothing', () async {
      await _seed(db, mergeDocument(alert));
      await db.customStatement('DELETE FROM custom_substance');
      final empty = mergeIncoming(const {
        'format': 'pwjJson',
        'file': <String, Object?>{},
      });
      final replace = await writer.preview(empty, ImportMode.replace);
      expect(replace.plan.counts[ImportRecordKind.reminder]!.removed, 1);
      // The file has the same alert: it takes the place of the row, off.
      final plan = await import(
        mergeIncoming(const {'file': alert}),
        ImportMode.merge,
      );
      expect(plan.counts[ImportRecordKind.reminder]!.inserted, 1);
      final journal = await readBack();
      expect(journal.reminders.map((m) => (mergeName(m.id), m.enabled)), [
        ('m1', false),
        ('m2', true),
      ]);
    });
  });

  test('a merge hides substance names only when it is asked to', () async {
    final incoming = mergeIncoming(const {
      'file': {
        'settings': {hideNamesSetting: true},
      },
    });
    Future<Map<String, String>> written({required bool keepNamesHidden}) async {
      final preview = await writer.preview(incoming, ImportMode.merge);
      await writer.write(
        preview,
        wording: _wording,
        keepNamesHidden: keepNamesHidden,
      );
      return {
        for (final s in await db.select(db.settings).get()) s.key: s.value,
      };
    }

    expect(await written(keepNamesHidden: false), isEmpty);
    expect(await written(keepNamesHidden: true), {hideNamesSetting: 'true'});
  });

  test('a merge never shows names the device hides', () async {
    await _setting(db, hideNamesSetting, 'true');
    final preview = await writer.preview(
      mergeIncoming(const {
        'file': {
          'settings': {hideNamesSetting: false},
        },
      }),
      ImportMode.merge,
    );
    await writer.write(preview, wording: _wording, keepNamesHidden: true);
    expect(
      {for (final s in await db.select(db.settings).get()) s.key: s.value},
      {hideNamesSetting: 'true'},
    );
  });

  group('a replace and hidden substance names', () {
    // The stored values by the HideNamesReading they give, null for none. One
    // that is unread is a database error, which "stay as they are when only
    // their setting cannot be read" covers.
    const stored = {
      'absent': <String>[],
      'off': ['false'],
      'on': ['true'],
      'invalid': ['"yes"', '1', 'null'],
    };
    Future<String?> setting() async => (await (db.select(
      db.settings,
    )..where((s) => s.key.equals(hideNamesSetting))).getSingleOrNull())?.value;
    IncomingJournal fileOf(Json c) => mergeIncoming({
      'file': {
        'settings': {
          'journal.view': 'calendar',
          if (c.containsKey('file')) hideNamesSetting: c['file'],
        },
      },
    });

    for (final c in jsonList(mergeCases, 'hiddenNames')) {
      for (final reading in (c['device']! as List<Object?>).cast<String>()) {
        for (final value in switch (stored[reading]) {
          null => const <String?>[],
          [] => const <String?>[null],
          final values => values,
        }) {
          test('${c['name']} ($reading: $value)', () async {
            if (value != null) await _setting(db, hideNamesSetting, value);
            await import(fileOf(c), ImportMode.replace);
            expect(await setting(), switch (c['hidden']! as bool) {
              true => 'true',
              // An absent one shows them too.
              false => c['file'] == false ? 'false' : isNull,
            });
          });
        }
      }
    }

    test('are hidden in the transaction of the replace', () async {
      await _setting(db, hideNamesSetting, '"yes"');
      final preview = await writer.preview(
        fileOf(const {}),
        ImportMode.replace,
      );
      String? within;
      await expectLater(
        writer.write(
          preview,
          wording: _wording,
          alongside: () async {
            within = await setting();
            throw const _Fault();
          },
        ),
        throwsA(isA<ImportFailed>()),
      );
      expect(within, 'true');
      expect(await setting(), '"yes"');
    });

    test('follow the setting as it is when the import is written', () async {
      final preview = await writer.preview(
        fileOf(const {}),
        ImportMode.replace,
      );
      await _setting(db, hideNamesSetting, 'true');
      await writer.write(preview, wording: _wording);
      expect(await setting(), 'true');
    });

    test('stay as they are when only their setting cannot be read', () async {
      await db.close();
      final faults = _Faults();
      open(faults);
      await _seed(db, mergeDocument(_rich));
      await _setting(db, hideNamesSetting, 'true');
      final before = await _dump(db);
      final preview = await writer.preview(
        fileOf(const {}),
        ImportMode.replace,
      );
      faults.failReadsOf = hideNamesSetting;
      await expectLater(
        writer.write(preview, wording: _wording),
        throwsA(
          isA<ImportFailed>().having((e) => '$e', 'text', contains('_Fault')),
        ),
      );
      faults.failReadsOf = null;
      expect(await setting(), 'true');
      expect(await _dump(db), before);
    });

    test('stay as they are with a file without settings', () async {
      await _setting(db, hideNamesSetting, '"yes"');
      await import(_pwj(pwjCasesOf('files').first), ImportMode.replace);
      expect(await setting(), '"yes"');
    });
  });

  test('only a replace bars the undo of an earlier delete', () async {
    await _seed(db, mergeDocument(_rich));
    final before = db.journalGeneration;
    final file = _pwj(pwjCasesOf('files').first);
    await import(file, ImportMode.merge);
    expect(db.journalGeneration, before);
    await import(file, ImportMode.replace);
    expect(db.journalGeneration, isNot(before));
  });

  test('a replace keeps the device state and drops invalid settings', () async {
    await _seed(db, mergeDocument(_rich));
    // Of this device alone (ADR 0062).
    const ofDevice = {
      'onboarding.completed': 'true',
      'liveDisplay.wanted': 'false',
      'liveDisplay.record': '{}',
    };
    for (final MapEntry(:key, :value) in ofDevice.entries) {
      await _setting(db, key, value);
    }
    await db.into(db.datasetStates).insert(_datasetState);
    final file = mergeIncoming({
      'file': {
        'settings': {
          'journal.view': 'calendar',
          'journal.groupingWindowMinutes': 99999999,
          'liveDisplay.wanted': true,
        },
      },
    });
    await import(file, ImportMode.replace);
    expect(
      {for (final s in await db.select(db.settings).get()) s.key: s.value},
      {...ofDevice, 'journal.view': '"calendar"'},
    );
    expect(
      (await db.select(db.datasetStates).getSingle()).activeVersion,
      '1.0.0',
    );
    expect(await countRows(db, 'experience'), 0);
  });

  group('any failure leaves the journal as it was', () {
    for (final mode in ImportMode.values) {
      test('at every statement of a ${mode.name}', () async {
        await db.close();
        final faults = _Faults();
        open(faults);
        await _seed(db, mergeDocument(_rich));
        await _setting(db, 'onboarding.completed', 'true');
        final before = await _dump(db);
        final preview = await writer.preview(
          _richFile(),
          mode,
          taken: {
            if (mode == ImportMode.merge)
              for (final i in mergeDocument(_rich).experiences.last.ingestions)
                i.id,
          },
        );
        if (mode == ImportMode.merge) {
          expect(preview.plan.ingestionUpdates, isNotEmpty);
          expect(preview.plan.experienceTexts, isNotEmpty);
          expect(preview.plan.sortAtUpdates, isNotEmpty);
        }

        final failed = <String>{};
        for (var at = 0; ; at++) {
          faults.failAt(at);
          Object? error;
          try {
            await writer.write(
              preview,
              wording: _wording,
              alongside: () => _setting(db, 'onboarding.completed', '"no"'),
            );
          } on Object catch (e) {
            error = e;
          }
          final kind = faults.disarm();
          if (kind == null) {
            expect(error, isNull);
            break;
          }
          failed.add(kind);
          expect(
            error,
            isA<ImportFailed>().having(
              (e) => '$e',
              'text',
              'ImportFailed(_Fault)',
            ),
            reason: '$kind, statement $at',
          );
          expect(await _dump(db), before, reason: '$kind, statement $at');
          await expectSound();
        }
        // Every kind of statement was made to fail, the commit included.
        expect(
          failed,
          containsAll([
            'read', 'batch', 'insert', 'commit', //
            if (mode == ImportMode.replace) 'delete',
          ]),
        );
        expect(await _dump(db), isNot(before));
      });
    }

    test('a wording that fails, without its message', () async {
      final before = await _dump(db);
      final c = jsonList(mergeCases, 'merge').firstWhere(
        (c) => (c['name']! as String).contains('additions go with added'),
      );
      final preview = await writer.preview(mergeIncoming(c), ImportMode.merge);
      await expectLater(
        writer.write(
          preview,
          wording: ImportWording(
            addition: (_) => throw ArgumentError.value('a private note'),
            titleLabel: '',
          ),
        ),
        throwsA(
          isA<ImportFailed>().having(
            (e) => '$e',
            'text',
            'ImportFailed(ArgumentError)',
          ),
        ),
      );
      expect(await _dump(db), before);
    });

    test('a record that is already there is never written over', () async {
      await _seed(db, mergeDocument(_rich));
      final before = await _dump(db);
      final preview = await writer.preview(_richFile(), ImportMode.merge);
      // Not possible through the plan: a trigger stands for any surprise.
      await db.customStatement(
        'CREATE TEMP TRIGGER taken BEFORE INSERT ON timed_note '
        "BEGIN SELECT RAISE(ABORT, 'private'); END",
      );
      await expectLater(
        writer.write(preview, wording: _wording),
        throwsA(
          isA<ImportFailed>().having(
            (e) => e.errorType,
            'errorType',
            'SqliteException',
          ),
        ),
      );
      expect(await _dump(db), before);
    });
  });

  group('a journal that changed after the preview', () {
    for (final mode in ImportMode.values) {
      test('is not written to; the new preview is (${mode.name})', () async {
        await _seed(db, mergeDocument(_rich));
        final preview = await writer.preview(_richFile(), mode);
        // The same number of rows, so the counts would not tell.
        await db.customStatement("UPDATE ingestion SET notes = 'later'");
        final before = await _dump(db);

        final outcome = await writer.write(preview, wording: _wording);
        expect(await _dump(db), before);
        final changed = outcome as ImportJournalChanged;
        final written = await writer.write(changed.preview, wording: _wording);
        expect(written, isA<ImportWritten>());
        expect((written as ImportWritten).plan, same(changed.preview.plan));
      });
    }

    test('a color that Zadrya chose is no change of the journal', () async {
      final assigned = SubstanceColor.pink.assignedArgb;
      await _seed(db, mergeDocument(_rich));
      final preview = await writer.preview(_richFile(), ImportMode.merge);
      Future<void> color(int argb) => db
          .into(db.substanceColors)
          .insertOnConflictUpdate(
            SubstanceColorsCompanion.insert(
              substanceRef: 'Logged since',
              colorArgb: argb,
            ),
          );
      await color(assigned);
      expect(
        await writer.write(preview, wording: _wording),
        isA<ImportWritten>(),
      );
      final next = await writer.preview(_richFile(), ImportMode.merge);
      // The same color, now the user's.
      await color(SubstanceColor.pink.argb);
      expect(
        await writer.write(next, wording: _wording),
        isA<ImportJournalChanged>(),
      );
    });

    test('a preview is written once', () async {
      final preview = await writer.preview(_richFile(), ImportMode.merge);
      await writer.write(preview, wording: _wording);
      final again = await writer.write(preview, wording: _wording);
      final plan = (again as ImportJournalChanged).preview.plan;
      expect(plan.ingestions, isEmpty);
      expect(plan.experienceTexts, isEmpty);
    });

    test('a setting is not the journal', () async {
      final preview = await writer.preview(_richFile(), ImportMode.merge);
      await _setting(db, 'journal.view', '"calendar"');
      expect(
        await writer.write(preview, wording: _wording),
        isA<ImportWritten>(),
      );
    });
  });

  group('a journal with rows that cannot be read', () {
    Future<void> damage() async {
      await _seed(db, mergeDocument(_rich));
      await db.customStatement(
        "UPDATE ingestion SET tz = 'Mars/Olympus Mons' "
        'WHERE id = (SELECT min(id) FROM ingestion)',
      );
      await db.customStatement("UPDATE reminder SET schedule = '[]'");
    }

    test('refuses a merge, with the counts', () async {
      await damage();
      await expectLater(
        writer.preview(_richFile(), ImportMode.merge),
        throwsA(
          isA<ImportJournalDamaged>()
              .having((e) => e.unreadable, 'unreadable', {
                ImportRecordKind.ingestion: 1,
                ImportRecordKind.reminder: 1,
              })
              .having((e) => '$e', 'text', startsWith('ImportJournalDamaged')),
        ),
      );
    });

    test('takes a replace, which counts what is lost', () async {
      await damage();
      final file = _richFile();
      final plan = await import(file, ImportMode.replace);
      expect(plan.counts[ImportRecordKind.ingestion]!.removed, 3);
      expect(plan.counts[ImportRecordKind.ingestion]!.unreadable, 1);
      expect(plan.counts[ImportRecordKind.reminder]!.unreadable, 1);
      expect(plan.counts[ImportRecordKind.experience]!.unreadable, 0);
      expect(
        await readBack(),
        _asRead(
          _journal(file, reminders: file.reminders!),
          plan,
          settings: file.settings!,
        ),
      );
    });

    test('a database that cannot be read fails, with the type only', () async {
      await db.close();
      final faults = _Faults();
      open(faults);
      for (final mode in ImportMode.values) {
        // The last read of a preview is one of the journal as the export reads
        // it.
        for (final at in [0, 12]) {
          faults.failAt(at);
          await expectLater(
            writer.preview(_richFile(), mode),
            throwsA(
              isA<ImportFailed>().having(
                (e) => e.errorType,
                'errorType',
                '_Fault',
              ),
            ),
          );
          expect(faults.disarm(), 'read');
        }
      }
    });

    group('whose experience does not exist', () {
      // One of the two experiences goes, without its two doses, its rating and
      // its note.
      Future<void> orphan() async {
        await _seed(db, mergeDocument(_rich));
        await db.customStatement('PRAGMA foreign_keys = OFF');
        await db.customStatement(
          "DELETE FROM experience WHERE title = 'Private'",
        );
        await db.customStatement('PRAGMA foreign_keys = ON');
        expect(await countRows(db, 'experience'), 1);
      }

      test('refuses a merge, with the counts and nothing written', () async {
        await orphan();
        final before = await _dump(db);
        await expectLater(
          writer.preview(_richFile(), ImportMode.merge),
          throwsA(
            isA<ImportJournalDamaged>().having(
              (e) => e.unreadable,
              'unreadable',
              {
                ImportRecordKind.ingestion: 2,
                ImportRecordKind.shulginRating: 1,
                ImportRecordKind.timedNote: 1,
              },
            ),
          ),
        );
        expect(await _dump(db), before);
      });

      test('takes a replace, which counts them as unreadable', () async {
        await orphan();
        final file = _richFile();
        final plan = await import(file, ImportMode.replace);
        expect(plan.canExportFirst, isFalse);
        (int, int) lost(ImportRecordKind kind) =>
            (plan.counts[kind]!.removed, plan.counts[kind]!.unreadable);
        expect(lost(ImportRecordKind.experience), (1, 0));
        expect(lost(ImportRecordKind.ingestion), (3, 2));
        expect(lost(ImportRecordKind.shulginRating), (1, 1));
        expect(lost(ImportRecordKind.timedNote), (1, 1));
        await expectSound();
        expect(
          await readBack(),
          _asRead(
            _journal(file, reminders: file.reminders!),
            plan,
            settings: file.settings!,
          ),
        );
      });
    });

    test('a reference to nothing refuses a merge, not a replace', () async {
      await _seed(db, mergeDocument(_rich));
      final sound = await writer.preview(_richFile(), ImportMode.replace);
      expect(sound.plan.canExportFirst, isTrue);
      await db.customStatement('DELETE FROM custom_substance');
      await expectLater(
        writer.preview(_richFile(), ImportMode.merge),
        throwsA(
          isA<ImportJournalDamaged>().having(
            (e) => e.unreadable,
            'unreadable',
            isEmpty,
          ),
        ),
      );
      final plan = await import(_richFile(), ImportMode.replace);
      expect(plan.canExportFirst, isFalse);
      expect(plan.counts.values.map((c) => c.unreadable), everyElement(0));
      await readBack();
    });
  });

  test('a write alongside lands with the import', () async {
    final preview = await writer.preview(_richFile(), ImportMode.merge);
    await writer.write(
      preview,
      wording: _wording,
      // As the first launch writes it, in a transaction of its own.
      alongside: () =>
          db.write(() => _setting(db, 'onboarding.completed', 'true')),
    );
    final done = await (db.select(
      db.settings,
    )..where((s) => s.key.equals('onboarding.completed'))).getSingle();
    expect(done.value, 'true');
    expect(await countRows(db, 'ingestion'), greaterThan(0));
  });

  group('stop', () {
    test('rolls a write back at its next batch and waits for it', () async {
      await db.close();
      final faults = _Faults();
      open(faults);
      await _seed(db, mergeDocument(_rich));
      final before = await _dump(db);
      final preview = await writer.preview(_richFile(), ImportMode.replace);
      Future<void>? stopped;
      faults.onBatch = () => stopped ??= writer.stop();
      await expectLater(
        writer.write(preview, wording: _wording),
        throwsA(isA<ImportStopped>()),
      );
      await stopped;
      expect(await _dump(db), before);

      // The caller lets none start; one that does afterwards runs.
      expect(
        await writer.write(preview, wording: _wording),
        isA<ImportWritten>(),
      );
    });

    test('waits for a write that is past its last batch', () async {
      final preview = await writer.preview(_richFile(), ImportMode.merge);
      final reached = Completer<void>();
      final go = Completer<void>();
      final write = writer.write(
        preview,
        wording: _wording,
        alongside: () {
          reached.complete();
          return go.future;
        },
      );
      await reached.future;
      final stopped = writer.stop().then((_) => countRows(db, 'ingestion'));
      // Refused while the stop waits.
      await expectLater(
        writer.preview(_richFile(), ImportMode.merge),
        throwsA(isA<ImportStopped>()),
      );
      go.complete();
      expect(await stopped, greaterThan(0));
      expect(await write, isA<ImportWritten>());
    });

    test('leaves nothing to start in a journal that changed', () async {
      // A stop at every point of a write that finds another journal and
      // previews the import again.
      final outcomes = <Type>{};
      for (var wait = 0; wait < 80; wait++) {
        await db.close();
        final faults = _Faults();
        open(faults);
        var plannings = 0;
        writer = ImportWriter(
          db,
          run: <R>(computation, {debugName}) {
            plannings++;
            return _here(computation);
          },
        );
        await _seed(db, mergeDocument(_rich));
        final preview = await writer.preview(_richFile(), ImportMode.merge);
        await db.customStatement("UPDATE experience SET title = 'edited'");

        final write = writer
            .write(preview, wording: _wording)
            .then<Object>((o) => o, onError: (Object error) => error);
        for (var i = 0; i < wait; i++) {
          await Future<void>.value();
        }
        await writer.stop();
        final atStop = (plannings, faults.statements);
        outcomes.add((await write).runtimeType);
        await pumpEventQueue();
        expect((plannings, faults.statements), atStop, reason: 'wait $wait');
      }
      expect(outcomes, {ImportStopped, ImportJournalChanged});
    });

    test('does not wait for the planning, whose plan is dropped', () async {
      await _seed(db, mergeDocument(_rich));
      final before = await _dump(db);
      for (final fails in [false, true]) {
        final planning = Completer<void>();
        final go = Completer<void>();
        writer = ImportWriter(
          db,
          run: <R>(computation, {debugName}) async {
            planning.complete();
            await go.future;
            if (fails) throw const _Fault();
            return await computation();
          },
        );
        final preview = expectLater(
          writer.preview(_richFile(), ImportMode.merge),
          throwsA(isA<ImportStopped>()),
        );
        await planning.future;
        await writer.stop();
        await preview;
        // The abandoned planning ends without a trace.
        go.complete();
        await pumpEventQueue();
      }
      expect(await _dump(db), before);
    });

    test('returns at once when nothing runs', () => writer.stop());
  });

  test('the planning runs in an isolate of its own, errors included', () async {
    writer = ImportWriter(db);
    await _seed(db, mergeDocument(_rich));
    final asked = await writer.preview(_richFile(), ImportMode.merge);
    final taken = {asked.plan.plannedHereTakenInFile.single.id};
    final file = _pwj(pwjCasesOf('files').first);
    for (final (incoming, mode, confirmed) in [
      (_richFile(), ImportMode.merge, taken),
      (file, ImportMode.merge, const <String>{}),
      (_richFile(), ImportMode.replace, const <String>{}),
    ]) {
      if (confirmed.isNotEmpty) {
        await expectLater(
          writer.preview(file, mode, taken: confirmed),
          throwsA(isA<ImportQuestionOutdated>()),
        );
      }
      await import(incoming, mode, confirmed);
      await expectSound();
    }
  });
}

/// Plans in the test's own isolate.
Future<R> _here<R>(FutureOr<R> Function() computation) async =>
    await computation();

final _wording = ImportWording(
  addition: (addition) => '[${addition.runtimeType}]',
  titleLabel: 'Title',
);

final _datasetState = DatasetStatesCompanion.insert(
  activeVersion: '1.0.0',
  schemaVersion: '1.0.0',
  source: 'bundled',
  sha256: '0' * 64,
  installedAt: 0,
);

Future<void> _setting(AppDatabase db, String key, String value) => db
    .into(db.settings)
    .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

/// A journal with every kind of record.
const Json _rich = {
  'experiences': [
    {
      'id': 'e1',
      'title': 'Private',
      'ingestions': [
        {'id': 'i1'},
        {'id': 'i2', 'at': 30, 'substance': 's1', 'units': 'mg', 'unit': 'u1'},
      ],
      'ratings': [
        {'id': 'r1', 'at': 10, 'option': 'plus'},
      ],
      'notes': [
        {'id': 'n1', 'at': 10, 'text': 'music'},
      ],
    },
    {
      'id': 'e9',
      'text': 'mine',
      'ingestions': [
        {'id': 'i10', 'at': 5000, 'planned': true},
      ],
    },
  ],
  'customSubstances': [
    {'id': 's1', 'name': 'Tea', 'units': 'mg'},
  ],
  'customUnits': [
    {'id': 'u1', 'substance': 's1', 'perUnit': 10},
  ],
  'colors': [
    ['LSD', 1],
    ['s1', 2],
  ],
  'reminders': [
    {'id': 'm1', 'enabled': true},
  ],
  'settings': {'journal.view': 'calendar'},
};

/// A file that adds every kind of record to [_rich], an earlier dose and the
/// text of another experience to its first one, and has its planned dose as
/// taken.
IncomingJournal _richFile() => mergeIncoming({
  'file': {
    'experiences': [
      {
        'id': 'e1',
        'ingestions': [
          {'id': 'i1'},
          {'id': 'i3', 'at': -60},
        ],
      },
      {
        'id': 'e3',
        'title': 'Other',
        'text': 'theirs',
        'ingestions': [
          {
            'id': 'i20',
            'at': 30,
            'substance': 's1',
            'units': 'mg',
            'unit': 'u1',
          },
        ],
      },
      {
        'id': 'e9',
        'ingestions': [
          {'id': 'i10', 'at': 5010, 'dose': 50},
        ],
      },
      {
        'id': 'e2',
        'ingestions': [
          for (var n = 4; n < 9; n++)
            {
              'id': 'i$n',
              'at': 900 + n,
              'substance': 's2',
              'units': 'g',
              'unit': 'u2',
            },
        ],
        'ratings': [
          {'id': 'r2', 'at': 910, 'option': 'two_plus'},
        ],
        'notes': [
          {'id': 'n2', 'at': 910, 'text': 'walk'},
        ],
      },
    ],
    'customSubstances': [
      {'id': 's1', 'name': 'Tea', 'units': 'mg'},
      {'id': 's2', 'name': 'Cocoa', 'units': 'g'},
    ],
    'customUnits': [
      {'id': 'u1', 'substance': 's1', 'perUnit': 10},
      {'id': 'u2', 'substance': 's2', 'perUnit': 5},
    ],
    'colors': [
      ['s2', 3],
    ],
    'reminders': [
      {'id': 'm2', 'enabled': true},
    ],
    'settings': {'appearance.language': 'es'},
  },
});

/// The file of a `files` case of pwj_mapping.json.
IncomingJournal _pwj(Json c) {
  final context = pwjCases['context']! as Json;
  final mapped = mapPwjFile(
    pwjBytesOf(c),
    zoneId: context['zoneId']! as String,
    importedAt: DateTime.parse(context['importedAt']! as String),
    catalog: _Catalog(context['catalog']! as Json),
  );
  return IncomingJournal.fromPwj((mapped as PwjMapped).journal);
}

final class _Catalog implements PwjCatalog {
  const new(this._units);

  final Json _units;

  @override
  String? canonicalName(String name) => _units.containsKey(name) ? name : null;

  @override
  Iterable<String> doseUnits(String canonicalName) =>
      (_units[canonicalName]! as List<Object?>).cast();
}

/// Stores [journal] without the writer.
Future<void> _seed(AppDatabase db, ExportDocument journal) =>
    db.write(() async {
      for (final s in journal.customSubstances) {
        await db.into(db.customSubstances).insert(customSubstanceToRow(s));
      }
      for (final u in journal.customUnits) {
        await db.into(db.customUnits).insert(customUnitToRow(u));
      }
      for (final e in journal.experiences) {
        await db.into(db.experiences).insert(experienceToRow(e.experience));
        for (final i in e.ingestions) {
          await db.into(db.ingestions).insert(ingestionToRow(i));
        }
        for (final r in e.ratings) {
          await db.into(db.shulginRatings).insert(ratingToRow(r));
        }
        for (final n in e.timedNotes) {
          await db.into(db.timedNotes).insert(timedNoteToRow(n));
        }
      }
      for (final c in journal.substanceColors) {
        await db
            .into(db.substanceColors)
            .insert(
              SubstanceColorsCompanion.insert(
                substanceRef: c.substanceRef,
                colorArgb: c.colorArgb,
              ),
            );
      }
      for (final m in journal.reminders) {
        await db
            .into(db.reminders)
            .insert(
              RemindersCompanion.insert(
                id: m.id,
                kind: m.kind.name,
                enabled: Value(m.enabled),
                schedule: jsonEncode(m.schedule),
                params: jsonEncode(m.params),
              ),
            );
      }
      for (final MapEntry(:key, :value) in journal.settings.entries) {
        await _setting(db, key, jsonEncode(value));
      }
    });

/// Every row of every table, as stored.
Future<Map<String, List<String>>> _dump(AppDatabase db) async => {
  for (final table in db.allTables)
    table.actualTableName: [
      for (final row
          in await db
              .customSelect('SELECT * FROM ${table.actualTableName}')
              .get())
        '${row.data}',
    ]..sort(),
};

ExportDocument _journal(
  IncomingJournal file, {
  required List<Reminder> reminders,
}) => ExportDocument(
  exportedAt: mergeTime(0),
  appVersion: '1.0.0',
  datasetVersion: '1.0.0',
  experiences: file.experiences,
  customSubstances: file.customSubstances,
  customUnits: file.customUnits,
  substanceColors: file.substanceColors,
  reminders: reminders,
);

/// [journal] in the order the database is read, with the notes additions of
/// [plan], and the reminders [plan] brings switched off.
ExportDocument _asRead(
  ExportDocument journal,
  ImportPlan plan, {
  required Json settings,
  bool remindersOff = true,
}) {
  List<T> sorted<T>(
    Iterable<T> items,
    String Function(T) id, [
    DateTime Function(T)? at,
  ]) => items.toList()
    ..sort((a, b) {
      final byTime = at == null ? 0 : at(a).compareTo(at(b));
      return byTime != 0 ? byTime : id(a).compareTo(id(b));
    });
  String notes(String id, String notes) {
    final additions = plan.noteAdditions[id];
    if (additions == null) return notes;
    final worded = additions.map(_wording.addition).join('\n');
    return notes.isEmpty ? worded : '$notes\n\n$worded';
  }

  final added = {for (final m in plan.reminders) m.id};
  return ExportDocument(
    exportedAt: journal.exportedAt,
    appVersion: journal.appVersion,
    datasetVersion: journal.datasetVersion,
    experiences: sorted(
      [
        for (final record in journal.experiences)
          ExportedExperience(
            _experienceWith(
              record.experience,
              notes(record.experience.id, record.experience.notes),
            ),
            ingestions: sorted(
              record.ingestions.map(
                (i) => _ingestionWith(i, notes(i.id, i.notes)),
              ),
              (i) => i.id,
              (i) => i.startAt,
            ),
            ratings: sorted(record.ratings, (r) => r.id, (r) => r.at),
            timedNotes: sorted(record.timedNotes, (n) => n.id, (n) => n.at),
          ),
      ],
      (record) => record.experience.id,
      (record) => record.experience.sortAt,
    ),
    customSubstances: sorted(journal.customSubstances, (s) => s.id),
    customUnits: sorted(journal.customUnits, (u) => u.id),
    substanceColors: sorted(journal.substanceColors, (c) => c.substanceRef),
    reminders: sorted([
      for (final m in journal.reminders)
        m.withEnabled(
          enabled: m.enabled && !(remindersOff && added.contains(m.id)),
        ),
    ], (m) => m.id),
    settings: settings,
  );
}

Experience _experienceWith(Experience e, String notes) => Experience(
  id: e.id,
  createdAt: e.createdAt,
  sortAt: e.sortAt,
  title: e.title,
  locationText: e.locationText,
  notes: notes,
  isFavorite: e.isFavorite,
);

Ingestion _ingestionWith(Ingestion i, String notes) => Ingestion(
  id: i.id,
  experienceId: i.experienceId,
  substanceRef: i.substanceRef,
  route: i.route,
  units: i.units,
  startAt: i.startAt,
  zoneId: i.zoneId,
  dose: i.dose,
  isEstimate: i.isEstimate,
  estimateDeviation: i.estimateDeviation,
  endAt: i.endAt,
  stomach: i.stomach,
  consumerName: i.consumerName,
  notes: notes,
  isPlanned: i.isPlanned,
  customUnitId: i.customUnitId,
);

/// An error whose message quotes the journal.
final class _Fault implements Exception {
  const new();

  @override
  String toString() => 'a private note';
}

/// Fails one statement of a transaction, counted from the last [failAt].
final class _Faults extends QueryInterceptor {
  int? _left;
  String? _failed;

  /// How many statements ran.
  int statements = 0;

  /// Called before each batch.
  void Function()? onBatch;

  /// Every read that asks for this value fails, such as the key of a setting.
  String? failReadsOf;

  void failAt(int statement) {
    _left = statement;
    _failed = null;
  }

  /// The kind of the statement that failed; null when none did.
  String? disarm() {
    _left = null;
    return _failed;
  }

  void _statement(String kind) {
    statements++;
    final left = _left;
    if (left == null) return;
    if (left > 0) {
      _left = left - 1;
      return;
    }
    _left = null;
    _failed = kind;
    throw const _Fault();
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _statement('read');
    if (failReadsOf case final value? when args.contains(value)) {
      throw const _Fault();
    }
    return await super.runSelect(executor, statement, args);
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _statement('insert');
    return await super.runInsert(executor, statement, args);
  }

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _statement('delete');
    return await super.runDelete(executor, statement, args);
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) async {
    onBatch?.call();
    _statement('batch');
    await super.runBatched(executor, statements);
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    _statement('commit');
    await super.commitTransaction(inner);
  }
}
