// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/incoming_journal.dart';
import 'package:zadrya/features/backup/domain/plan_import.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';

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
        final plan = planImport(device, file, ImportMode.merge);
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
        final merged = appliedTo(device, plan);
        checkExportRules(merged);
        final again = planImport(
          merged,
          mergeIncoming(c, 5000),
          ImportMode.merge,
        );
        for (final MapEntry(:key, :value) in again.counts.entries) {
          expect(value.inserted, 0, reason: '${key.name} on a second import');
        }
        expect(again.sortAtUpdates, isEmpty);
        expect(again.notices[ImportNotice.customUnitCopied], isNull);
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
    expect('$counts', 'ImportCounts(+1, =0, !2, -0)');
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
