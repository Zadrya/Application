// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/import_replace.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/plan_import.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/settings/data/settings_repository.dart';
import 'package:zadrya/features/surfaces/domain/name_visibility.dart';

import '../merge_cases.dart';

/// The import plan (docs/adr/0041-import-merge-and-replace.md), against
/// merge_cases.json.
void main() {
  group('merge', () {
    for (final c in jsonList(mergeCases, 'merge')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final device = mergeDocument(c['device']! as Json);
        final file = mergeIncoming(c);
        final plan = planImport(
          device,
          file,
          ImportMode.merge,
          taken: mergeTaken(c),
        );
        expect(planView(plan), c['expect']);

        // Every record of the file is counted once.
        int inFile(ImportRecordKind kind) => plan.counts[kind]!.inFile;
        expect(inFile(ImportRecordKind.experience), file.experiences.length);
        expect(
          inFile(ImportRecordKind.ingestion),
          file.experiences.expand((e) => e.ingestions).length,
        );
        expect(inFile(ImportRecordKind.customUnit), file.customUnits.length);
        expect(
          inFile(ImportRecordKind.customSubstance),
          file.customSubstances.length,
        );

        // The result keeps every rule of a journal, and the same file adds
        // nothing to it, imported at another moment.
        final merged = appliedTo(device, plan, titleLabel: 'Título');
        checkExportRules(merged);
        final again = planImport(
          merged,
          mergeIncoming(c, 5000),
          ImportMode.merge,
        );
        for (final MapEntry(:key, :value) in again.counts.entries) {
          expect(value.inserted, 0, reason: '${key.name} on a second import');
          expect(value.updated, 0, reason: '${key.name} on a second import');
          if (plan.counts[key]!.updated > 0) {
            expect(
              value.keptLocal,
              plan.counts[key]!.keptLocal +
                  ((c['conflictsAgain'] as int?) ?? 0),
              reason: 'an updated ${key.name} is already here',
            );
          }
        }
        expect(again.sortAtUpdates, isEmpty);
        expect(again.experienceTexts, isEmpty);
        expect(again.notices[ImportNotice.customUnitCopied], isNull);
      });
    }
  });

  group('the questions about planned doses hold while they are the same', () {
    for (final c in jsonList(mergeCases, 'questions')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        List<PlannedHereTaken> asked(String device) => planImport(
          mergeDocument(c[device]! as Json),
          mergeIncoming(c),
          ImportMode.merge,
        ).plannedHereTakenInFile;
        expect(asked('device'), isNotEmpty);
        expect(asksTheSame(asked('device'), asked('later')), c['same']);
      });
    }
  });

  group('the taken dose each question shows', () {
    for (final c in jsonList(mergeCases, 'takenHere')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final questions = planImport(
          mergeDocument(c['device']! as Json),
          mergeIncoming(c),
          ImportMode.merge,
        ).plannedHereTakenInFile;
        expect([
          for (final question in questions)
            [
              mergeName(question.id),
              if (question.takenHere case final same?) mergeName(same.id),
            ].join(': '),
        ], c['shown']);
      });
    }
  });

  test('a question differs by any of the versions it shows', () {
    final journal = mergeDocument(const {
      'experiences': [
        {
          'id': 'e1',
          'ingestions': [
            {'id': 'i1'},
            {'id': 'i2'},
          ],
        },
      ],
      'customUnits': [
        {'id': 'u1', 'perUnit': 100},
      ],
    });
    final [one, two] = journal.experiences.single.ingestions;
    final unit = journal.customUnits.single;
    final question = PlannedHereTaken(here: one, inFile: one);
    expect(
      asksTheSame([question], [PlannedHereTaken(here: one, inFile: one)]),
      isTrue,
    );
    PlannedHereTaken adding(double dose) => PlannedHereTaken(
      here: one,
      inFile: one,
      noteAdditions: [PwjOriginalDose(dose, 'mg')],
    );
    expect(adding(0), adding(0));
    expect(adding(0).hashCode, adding(0).hashCode);
    expect(adding(0), isNot(adding(-1)));
    for (final other in [
      PlannedHereTaken(here: two, inFile: one),
      PlannedHereTaken(here: one, inFile: two),
      PlannedHereTaken(here: one, inFile: one, unitHere: unit),
      PlannedHereTaken(here: one, inFile: one, unitInFile: unit),
      PlannedHereTaken(here: one, inFile: one, takenHere: two),
      PlannedHereTaken(here: one, inFile: one, unitTakenHere: unit),
      PlannedHereTaken(
        here: one,
        inFile: one,
        noteAdditions: const [PwjOriginalDose(0, 'mg')],
      ),
    ]) {
      expect(asksTheSame([question], [other]), isFalse);
    }
  });

  test('a merge says when it leaves the settings of the file out', () {
    ImportPlan plan(ImportMode mode, {bool isPwj = false}) => planImport(
      mergeDocument(const {}),
      mergeIncoming({
        'file': const <String, Object?>{},
        if (isPwj) 'format': 'pwjJson',
      }),
      mode,
    );
    expect(plan(ImportMode.merge).leavesSettings, isTrue);
    expect(plan(ImportMode.merge, isPwj: true).leavesSettings, isFalse);
    expect(plan(ImportMode.replace).leavesSettings, isFalse);
  });

  test('the setting no import changes is the one of the dataset checks', () {
    expect(datasetUpdatesSetting, SettingKey.datasetUpdatesEnabled.name);
  });

  test('a merge says when the file has substance names hidden', () {
    expect(hideNamesSetting, SettingKey.hideSubstanceNames.name);
    bool hides(Object? value, [ImportMode mode = ImportMode.merge]) =>
        planImport(
          mergeDocument(const {}),
          mergeIncoming({
            'file': {
              'settings': {hideNamesSetting: ?value},
            },
          }),
          mode,
        ).fileHidesNames;
    expect(hides(true), isTrue);
    expect(hides(false), isFalse);
    expect(hides(null), isFalse);
    expect(hides(true, ImportMode.replace), isFalse);
  });

  test('a replace says when no export can save the journal first', () {
    final file = mergeIncoming(const {'file': <String, Object?>{}});
    expect(planReplace(const {}, file).canExportFirst, isTrue);
    expect(
      planReplace(const {}, file, canExportFirst: false).canExportFirst,
      isFalse,
    );
  });

  group('texts', () {
    for (final c in jsonList(mergeCases, 'texts')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        var device = mergeDocument(c['device']! as Json);
        for (final (i, step) in jsonList(c, 'steps').indexed) {
          final plan = planImport(
            device,
            mergeIncoming(step),
            ImportMode.merge,
          );
          expect(
            planView(plan)['counts'],
            step['expect'],
            reason: 'step ${i + 1}',
          );
          // Each import in another language.
          device = appliedTo(device, plan, titleLabel: 'Label $i');
          final experience = device.experiences.first.experience;
          expect(
            [experience.title, experience.notes],
            step['text'],
            reason: 'step ${i + 1}',
          );
          device = mergeEdited(
            device,
            (step['edit'] ?? const <String, Object?>{}) as Json,
          );
        }
      });
    }
  });

  group('imports', () {
    for (final c in jsonList(mergeCases, 'imports')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        var device = mergeDocument(const {});
        for (final step in jsonList(c, 'steps')) {
          final mapped = mapPwjFile(
            utf8.encode(jsonEncode(step['file'])),
            zoneId: 'Europe/Madrid',
            importedAt: mergeTime(step['importedAt']),
            catalog: const MdmaCatalog(),
          );
          final plan = planImport(
            device,
            IncomingJournal.fromPwj((mapped as PwjMapped).journal),
            ImportMode.merge,
          );
          expect(
            planView(plan)['counts'],
            step['expect'],
            reason: 'imported at ${step['importedAt']}',
          );
          device = appliedTo(device, plan);
          checkExportRules(device);
        }
      });
    }
  });

  group('hidden substance names after a replace', () {
    final cases = jsonList(mergeCases, 'hiddenNames');
    for (final c in cases) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        for (final reading in (c['device']! as List<Object?>).cast<String>()) {
          expect(
            hidesNamesAfterReplace(
              HideNamesReading.values.byName(reading),
              c['file'],
            ),
            c['hidden'],
            reason: reading,
          );
        }
      });
    }

    test('every reading has a case with every value in the file', () {
      expect(
        [
          for (final c in cases)
            for (final reading in c['device']! as List<Object?>)
              '$reading, ${c['file']}',
        ],
        unorderedEquals([
          for (final reading in HideNamesReading.values)
            for (final file in [true, false, null, 'no'])
              '${reading.name}, $file',
        ]),
      );
    });
  });

  group('replace', () {
    for (final c in jsonList(mergeCases, 'replace')) {
      test(c['name']! as String, () {
        expect(c['source'], isNotEmpty);
        final plan = planImport(
          mergeDocument(c['device']! as Json),
          mergeIncoming(c),
          ImportMode.replace,
        );
        expect(planView(plan), c['expect']);
      });
    }
  });

  test('only a dose the plan asks about can be confirmed', () {
    final c = jsonList(mergeCases, 'merge').firstWhere(
      (c) => (c['name']! as String).startsWith('planned here, taken'),
    );
    final device = mergeDocument(c['device']! as Json);
    final file = mergeIncoming(c);
    final asked = planImport(
      device,
      file,
      ImportMode.merge,
    ).plannedHereTakenInFile.single.id;
    ImportPlan plan(
      ExportDocument device,
      Set<String> taken,
      ImportMode mode,
    ) => planImport(device, file, mode, taken: taken);
    expect(
      plan(device, {asked}, ImportMode.merge).ingestionUpdates.single.id,
      asked,
    );
    final refused = throwsA(
      isA<NotPlannedHereException>().having(
        (e) => '$e',
        'text',
        'NotPlannedHereException()',
      ),
    );
    final experience = device.experiences.single.experience.id;
    expect(() => plan(device, {asked, experience}, ImportMode.merge), refused);
    // Taken on the device since.
    final taken = appliedTo(device, plan(device, {asked}, ImportMode.merge));
    expect(() => plan(taken, {asked}, ImportMode.merge), refused);
    expect(() => plan(device, {asked}, ImportMode.replace), refused);
  });

  test('a replace counts the rows it deletes that cannot be read', () {
    const stored = {
      ImportRecordKind.ingestion: 5,
      ImportRecordKind.reminder: 2,
    };
    const unreadable = {
      ImportRecordKind.ingestion: 1,
      ImportRecordKind.reminder: 1,
    };
    ImportCounts counts(Json c, ImportRecordKind kind) => planReplace(
      stored,
      mergeIncoming(c),
      unreadable: unreadable,
    ).counts[kind]!;
    const empty = {'file': <String, Object?>{}};
    expect(
      counts(empty, ImportRecordKind.ingestion),
      const ImportCounts(removed: 5, unreadable: 1),
    );
    expect(
      counts(empty, ImportRecordKind.reminder),
      const ImportCounts(removed: 2, unreadable: 1),
    );
    // A PsychonautWiki Journal file leaves the reminders.
    expect(
      counts({...empty, 'format': 'pwjJson'}, ImportRecordKind.reminder),
      const ImportCounts(),
    );
  });

  group('range', () {
    for (final c in jsonList(mergeCases, 'range')) {
      for (final mode in ImportMode.values) {
        test('${c['name']} (${mode.name})', () {
          expect(c['source'], isNotEmpty);
          final plan = planImport(
            mergeDocument(const {}),
            mergeIncoming(c),
            mode,
          );
          int? minutes(DateTime? at) => at == null ? null : mergeMinutes(at);
          expect([minutes(plan.firstAt), minutes(plan.lastAt)], c['expect']);
        });
      }
    }
  });

  test('the issues of the file are counts per kind, in both modes', () {
    final file = IncomingJournal.fromPwj(
      const PwjMappedJournal(
        issues: [
          PwjIssue(PwjIssueKind.zeroDose, 'experiences[0].ingestions[0]'),
          PwjIssue(PwjIssueKind.zoneAssumed, ''),
          PwjIssue(PwjIssueKind.zeroDose, 'experiences[0].ingestions[1]'),
        ],
      ),
    );
    for (final mode in ImportMode.values) {
      expect(planImport(mergeDocument(const {}), file, mode).fileIssues, {
        PwjIssueKind.zeroDose: 2,
        PwjIssueKind.zoneAssumed: 1,
      });
    }
  });

  test('counts compare by value and print', () {
    const counts = ImportCounts(inserted: 1, keptLocal: 2);
    expect(counts, const ImportCounts(inserted: 1, keptLocal: 2));
    expect(counts.hashCode, isNot(const ImportCounts().hashCode));
    expect('$counts', 'ImportCounts(+1, =0, !2, ~0, -0)');
    const lost = ImportCounts(removed: 3, unreadable: 1);
    expect(lost, isNot(const ImportCounts(removed: 3)));
    expect('$lost', 'ImportCounts(+0, =0, !0, ~0, -3, ?1)');
  });

  // A nested scan over equal doses would take minutes here.
  test('a large file of equal doses is planned in linear time', () {
    const count = 60000;
    Json journal(int from) => {
      'experiences': [
        {
          'id': 'e$from',
          'ingestions': [
            for (var i = 0; i < count; i++) {'id': 'i${from + i}'},
          ],
        },
      ],
    };
    final plan = planImport(
      mergeDocument(journal(1)),
      mergeIncoming({'file': journal(count + 1)}),
      ImportMode.merge,
    );
    expect(
      plan.counts[ImportRecordKind.ingestion],
      const ImportCounts(alreadyHere: count),
    );
  }, timeout: const Timeout(Duration(seconds: 30)));
}
