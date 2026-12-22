// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/time/time_zones.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/data/import_file_picker.dart';
import 'package:zadrya/features/backup/data/import_reader.dart';
import 'package:zadrya/features/backup/data/import_writer.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/domain/pwj/pwj_mapping.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/models/substance_dataset.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';

import '../../../core/platform/fake_lost_pick_data.dart';
import '../../journal/data/journal_test_support.dart';
import '../detection_cases.dart';
import '../fake_import_file_picker.dart';
import '../merge_cases.dart';

/// The import flow (docs/adr/0050-import-flow.md) over the real reader, writer
/// and an in-memory database; the isolates run in the test's own, so that a
/// test can hold or fail each one.
void main() {
  final schema = JsonSchema.fromJson(
    parseStrictJson(
      File('docs/export/zadrya-export-v1.schema.json').readAsBytesSync(),
    ),
  );
  final dataset = SubstanceDataset.fromJson(
    parseStrictJson(File('assets/dataset/substances.json').readAsBytesSync()),
  );
  const password = 'correct horse battery';
  final encrypted = containerNamed('the export parameters, an ASCII password');

  late Directory scratch;
  late FakeImportFilePicker picker;
  late FakeLostPickData lostPick;
  late AppDatabase db;
  late _Statements statements;
  late WorkInFlight work;
  late ProviderContainer container;
  late List<ImportFlowState> states;

  /// What the reading, the password and the planning go through.
  late _Gate reading;
  late _Gate decrypting;
  late _Gate planning;
  late DeviceTimeZone zone;

  /// Awaited by the sweep of the start, if set.
  Future<void>? sweep;
  Object? datasetFailure;

  setUp(() {
    scratch = Directory.systemTemp.createTempSync('import_flow_test');
    picker = FakeImportFilePicker(scratch);
    lostPick = FakeLostPickData();
    statements = _Statements();
    db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw.execute('PRAGMA foreign_keys = ON'),
      ).interceptWith(statements),
    );
    work = WorkInFlight();
    reading = _Gate();
    decrypting = _Gate();
    planning = _Gate();
    zone = const _Tokyo();
    sweep = null;
    datasetFailure = null;
    states = [];
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        launchControllerProvider.overrideWith(_ReadyLaunch.new),
        workInFlightProvider.overrideWithValue(work),
        importFilePickerProvider.overrideWithValue(picker),
        lostPickDataProvider.overrideWithValue(lostPick),
        exportStagingProvider.overrideWithValue(
          ExportStaging(
            roots: () async {
              await sweep;
              return [scratch];
            },
          ),
        ),
        importReaderFactoryProvider.overrideWithValue(
          () async => ImportReader(
            schema: schema,
            container: ZadryaContainer(run: decrypting.run),
            run: reading.run,
          ),
        ),
        importWriterFactoryProvider.overrideWithValue(
          () => ImportWriter(db, run: planning.run, batchSize: 1),
        ),
        appDatabaseProvider.overrideWithValue(db),
        activeDatasetProvider.overrideWith((ref) async {
          if (datasetFailure case final failure?) {
            Error.throwWithStackTrace(failure, StackTrace.current);
          }
          return dataset;
        }),
        deviceTimeZoneProvider.overrideWith((ref) => zone),
        clockProvider.overrideWithValue(
          FixedClock(DateTime.utc(2026, 12, 22, 9)),
        ),
      ],
    )..listen(importFlowProvider, (_, next) => states.add(next));
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    scratch.deleteSync(recursive: true);
  });

  ImportFlow flow() => container.read(importFlowProvider.notifier);
  ImportFlowState state() => container.read(importFlowProvider);
  T stateAs<T extends ImportFlowState>() {
    expect(state(), isA<T>());
    return state() as T;
  }

  /// Waits for real files too, which no pump of the event queue does.
  Future<void> until(bool Function() done) async {
    for (var tries = 0; tries < 10000; tries++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('the expected step never came');
  }

  /// The preview on the screen, or the last one there was.
  ImportFlowPreview? seen() => switch (state()) {
    final ImportFlowPreview preview => preview,
    _ => states.whereType<ImportFlowPreview>().lastOrNull,
  };
  Future<void> confirm() async {
    if (seen() case final seen?) await flow().confirm(seen, _wording);
  }

  Future<void> answer(Set<String> taken) async {
    if (seen() case final seen?) await flow().answer(seen, taken);
  }

  List<int> bytesOf(Json journal) =>
      exportDocumentBytes(mergeDocument(journal));

  /// Puts [journal] on the device.
  Future<void> seed(Json journal) async {
    final writer = ImportWriter(db, run: _here);
    await writer.write(
      await writer.preview(mergeIncoming({'file': journal}), ImportMode.merge),
      wording: _wording,
    );
  }

  Future<void> pickFile(List<int>? file) {
    picker.file = file;
    return flow().pick();
  }

  Future<List<Object?>> column(String sql) async => [
    for (final row in await db.customSelect(sql).get()) row.data.values.first,
  ];
  Future<int> ingestions() => countRows(db, 'ingestion');

  /// The import is over: no copy is left, and it takes no more actions.
  Future<void> expectOver() async {
    expect(picker.copies, isEmpty);
    final over = state();
    await flow().submitPassword(password);
    await flow().choose(ImportMode.merge);
    await flow().choose(ImportMode.replace);
    await answer(const {});
    await confirm();
    expect(state(), same(over));
  }

  group('a file', () {
    test(
      'goes from the pick to the summary, and is deleted once in memory',
      () async {
        await seed(_device);
        var copiesWhileParsed = <String>['unknown'];
        reading.before = () async => copiesWhileParsed = picker.copies;
        await pickFile(bytesOf(_file));
        expect(copiesWhileParsed, isEmpty);
        expect(picker.copies, isEmpty);
        final preview = stateAs<ImportFlowPreview>();
        expect(preview.plan.mode, ImportMode.merge);
        expect(preview.plan.counts[ImportRecordKind.ingestion]!.inserted, 1);
        expect(preview.canConfirm, isTrue);
        expect(preview.journalChanged, isFalse);
        expect(await ingestions(), 1, reason: 'nothing is written yet');

        await confirm();
        final summary = stateAs<ImportFlowDone>().summary;
        expect(summary.mode, ImportMode.merge);
        expect(summary.counts, preview.plan.counts);
        expect(summary.notices, preview.plan.notices);
        expect(summary.fileIssues, isEmpty);
        expect(await ingestions(), 2);
        expect(states.map((s) => s.runtimeType), [
          ImportFlowPicking,
          ImportFlowReading,
          ImportFlowPlanning,
          ImportFlowPreview,
          ImportFlowWriting,
          ImportFlowDone,
        ]);
        await expectOver();
        await flow().cancel();
        expect(state(), isA<ImportFlowIdle>());
      },
    );

    test('of PsychonautWiki Journal gets the device zone, the moment of the '
        'import and the active dataset', () async {
      await pickFile(
        File('test/fixtures/backup/pwj/custom-units.json').readAsBytesSync(),
      );
      final plan = stateAs<ImportFlowPreview>().plan;
      expect(plan.ingestions.map((i) => i.zoneId).toSet(), {'Asia/Tokyo'});
      expect(plan.fileIssues[PwjIssueKind.zoneAssumed], 1);
      await confirm();
      expect(stateAs<ImportFlowDone>().summary.fileIssues, plan.fileIssues);
    });

    test(
      'is not given UTC silently when the device zone cannot be read',
      () async {
        zone = const _NoZone();
        await pickFile(
          File('test/fixtures/backup/pwj/custom-units.json').readAsBytesSync(),
        );
        final plan = stateAs<ImportFlowPreview>().plan;
        expect(plan.ingestions.map((i) => i.zoneId).toSet(), {'UTC'});
        expect(plan.fileIssues[PwjIssueKind.zoneUnknown], 1);
        expect(plan.fileIssues, isNot(contains(PwjIssueKind.zoneAssumed)));
        await confirm();
        expect(
          stateAs<ImportFlowDone>().summary.fileIssues[PwjIssueKind
              .zoneUnknown],
          1,
        );
      },
    );

    test(
      'says how many doses are of a name the dataset does not have',
      () async {
        await pickFile(
          File('test/fixtures/backup/pwj/custom-units.json').readAsBytesSync(),
        );
        expect(
          stateAs<ImportFlowPreview>().plan.fileIssues[PwjIssueKind
              .substanceNotInCatalog],
          2,
        );
      },
    );

    test('that is not picked ends the import without an error', () async {
      await pickFile(null);
      expect(state(), isA<ImportFlowIdle>());
      expect(states.map((s) => s.runtimeType), [
        ImportFlowPicking,
        ImportFlowIdle,
      ]);
      await expectOver();
    });

    test('that the system cannot give is a failure of the picker', () async {
      picker.failure = const ImportPickException();
      await pickFile(null);
      final failed = stateAs<ImportFlowFailed>();
      expect(failed.problem, ImportFlowProblem.picking);
      expect(failed.keepsFile, isFalse);
      await expectOver();

      picker.failure = null;
      await pickFile(bytesOf(_file));
      expect(state(), isA<ImportFlowPreview>());
    });

    test('that is not a journal is refused', () async {
      await pickFile('hello'.codeUnits);
      expect(
        stateAs<ImportFlowRefused>().refusal.kind,
        ImportRefusalKind.unknownFormat,
      );
      await expectOver();
    });

    test('over 50,000,000 bytes is refused without being read', () async {
      picker
        ..length = maxContainerFileLength + 1
        ..whileReading = () async => fail('the file was read');
      await pickFile(bytesOf(_file));
      expect(
        stateAs<ImportFlowRefused>().refusal.kind,
        ImportRefusalKind.tooLarge,
      );
      await expectOver();
    });

    test('that is never read is deleted, even when the copies cannot be '
        'looked for', () async {
      picker
        ..length = maxContainerFileLength + 1
        ..failsToDeleteCopies = true;
      await pickFile(bytesOf(_file));
      expect(state(), isA<ImportFlowRefused>());
      expect(picker.copies, isEmpty);
    });

    test(
      'that the storage cannot read is refused, and its copy goes',
      () async {
        picker.whileReading = () async => throw const FileSystemException('x');
        await pickFile(bytesOf(_file));
        expect(
          stateAs<ImportFlowRefused>().refusal.kind,
          ImportRefusalKind.unreadable,
        );
        await expectOver();
      },
    );

    test('the device has no memory for can be picked again', () async {
      reading.failure = const OutOfMemoryError();
      await pickFile(bytesOf(_file));
      expect(
        stateAs<ImportFlowRefused>().refusal.kind,
        ImportRefusalKind.outOfMemory,
      );
      await expectOver();
      reading.failure = null;
      await pickFile(bytesOf(_file));
      expect(state(), isA<ImportFlowPreview>());
    });

    for (final (name, fail) in <(String, void Function())>[
      ('no isolate', () => reading.failure = StateError('secret')),
      ('no dataset', () => datasetFailure = const FormatException('secret')),
    ]) {
      test('is not to blame when the app has $name', () async {
        fail();
        await pickFile(bytesOf(_file));
        final failed = stateAs<ImportFlowFailed>();
        expect(failed.problem, ImportFlowProblem.reading);
        expect(failed.keepsFile, isFalse);
        await expectOver();
      });
    }
  });

  group('picking', () {
    test(
      'waits for the sweep of the start, which deletes the copies',
      () async {
        final swept = Completer<void>();
        sweep = swept.future;
        final picking = pickFile(bytesOf(_file));
        // Long enough for the deletion of real files to end.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(state(), isA<ImportFlowPicking>());
        expect(picker.picks, 0);
        swept.complete();
        await picking;
        expect(picker.picks, 1);
        expect(state(), isA<ImportFlowPreview>());
      },
    );

    test('waits until the system has copied the file of a lost pick, which '
        'the plugin would give to this one', () async {
      final copying = lostPick.copying = Completer<void>();
      final picking = pickFile(bytesOf(_file));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state(), isA<ImportFlowPicking>());
      expect(picker.picks, 0);

      copying.complete();
      await picking;
      expect(picker.picks, 1);
      expect(state(), isA<ImportFlowPreview>());
    });

    test('while the file of a lost pick is copied for too long can be tried '
        'again in a moment', () async {
      final copying = lostPick.copying = Completer<void>();
      flow().lostPickWait = const Duration(milliseconds: 20);
      for (var tries = 0; tries < 2; tries++) {
        await pickFile(bytesOf(_file));
        expect(
          stateAs<ImportFlowFailed>().problem,
          ImportFlowProblem.pickerBusy,
        );
        expect(picker.picks, 0);
      }

      copying.complete();
      await flow().pick();
      expect(picker.picks, 1);
      expect(state(), isA<ImportFlowPreview>());
    });

    test('that was cancelled while it waited for a lost pick leaves the copies '
        'to the pick after it', () async {
      await container.read(exportStartupSweepProvider.future);
      final copying = lostPick.copying = Completer<void>();
      final first = pickFile(bytesOf(_file));
      await pumpEventQueue();
      await flow().cancel();
      final second = flow().pick();
      await pumpEventQueue();
      copying.complete();
      await first;
      await second;
      expect(picker.picks, 1);
      expect(state(), isA<ImportFlowPreview>());
      expect(picker.cleanUps, 2, reason: 'the second, before and after');
    });

    test('is not stopped by data of a lost pick that cannot be '
        'deleted', () async {
      lostPick.fails = true;
      await pickFile(bytesOf(_file));
      expect(state(), isA<ImportFlowPreview>());
    });

    test('deletes what an earlier pick left', () async {
      // After the sweep of the start, which would delete it too.
      await container.read(exportStartupSweepProvider.future);
      File('${scratch.path}/file_picker/lost/a').createSync(recursive: true);
      picker.whileOpen = () async => expect(picker.copies, isEmpty);
      await pickFile(null);
      expect(state(), isA<ImportFlowIdle>());
    });

    test('runs once at a time', () async {
      final open = Completer<void>();
      picker.whileOpen = () => open.future;
      final first = pickFile(bytesOf(_file));
      await until(() => picker.picks == 1);
      await flow().pick();
      open.complete();
      await first;
      expect(picker.picks, 1);
      expect(state(), isA<ImportFlowPreview>());
    });

    test('while the copy of a cancelled pick is written can be tried again in '
        'a moment', () async {
      final hold = Completer<void>();
      picker.whileCopying = () => hold.future;
      final first = pickFile(bytesOf(_file));
      await until(() => picker.copies.isNotEmpty);
      await flow().cancel();
      await flow().pick();
      final failed = stateAs<ImportFlowFailed>();
      expect(failed.problem, ImportFlowProblem.pickerBusy);
      expect(failed.keepsFile, isFalse);

      hold.complete();
      await first;
      expect(state(), same(failed));
      await expectOver();
      await flow().pick();
      expect(state(), isA<ImportFlowPreview>());
    });

    test('again replaces a preview', () async {
      await pickFile(bytesOf(_file));
      await pickFile(null);
      expect(state(), isA<ImportFlowIdle>());
      await expectOver();
    });

    test('does nothing while a wipe holds the work', () async {
      await work.stopAll();
      await pickFile(bytesOf(_file));
      expect(picker.picks, 0);
      expect(state(), isA<ImportFlowIdle>());
      work.release();
      await flow().pick();
      expect(state(), isA<ImportFlowPreview>());
    });
  });

  group('a password', () {
    test('opens an encrypted file after a wrong one', () async {
      await pickFile(encrypted);
      expect(picker.copies, isEmpty);
      expect(stateAs<ImportFlowPassword>().attemptsLeft, 3);
      expect(stateAs<ImportFlowPassword>().problem, isNull);

      await flow().submitPassword('not the password');
      expect(stateAs<ImportFlowPassword>().attemptsLeft, 2);
      expect(
        stateAs<ImportFlowPassword>().problem,
        ImportPasswordProblem.notOpened,
      );

      final opening = flow().submitPassword(password);
      expect(state(), isA<ImportFlowDecrypting>());
      await flow().submitPassword(password); // One at a time.
      await opening;
      expect(state(), isA<ImportFlowPreview>());
    });

    test('that fails three times ends the import', () async {
      await pickFile(encrypted);
      for (var i = 0; i < 3; i++) {
        await flow().submitPassword('not the password');
      }
      expect(
        stateAs<ImportFlowRefused>().refusal.kind,
        ImportRefusalKind.wrongPassword,
      );
      await expectOver();
    });

    test('of a damaged file is not asked again', () async {
      await pickFile(containerNamed('two gzip members'));
      await flow().submitPassword(password);
      expect(
        stateAs<ImportFlowRefused>().refusal.kind,
        ImportRefusalKind.damaged,
      );
      await expectOver();
    });

    for (final (failure, problem) in [
      (const OutOfMemoryError(), ImportPasswordProblem.outOfMemory),
      (StateError('no isolate'), ImportPasswordProblem.failed),
    ]) {
      test('uses no attempt when the device fails: ${problem.name}', () async {
        await pickFile(encrypted);
        decrypting.failure = failure;
        await flow().submitPassword(password);
        expect(stateAs<ImportFlowPassword>().attemptsLeft, 3);
        expect(stateAs<ImportFlowPassword>().problem, problem);
        decrypting.failure = null;
        await flow().submitPassword(password);
        expect(state(), isA<ImportFlowPreview>());
      });
    }
  });

  group('the preview', () {
    test('of a replace comes when it is chosen, and back', () async {
      await seed(_device);
      await pickFile(bytesOf(_file));
      final merge = state();
      await flow().choose(ImportMode.merge);
      expect(state(), same(merge), reason: 'already chosen');

      await flow().choose(ImportMode.replace);
      final plan = stateAs<ImportFlowPreview>().plan;
      expect(plan.mode, ImportMode.replace);
      expect(plan.counts[ImportRecordKind.ingestion]!.removed, 1);
      await flow().choose(ImportMode.merge);
      expect(stateAs<ImportFlowPreview>().plan.mode, ImportMode.merge);

      await flow().choose(ImportMode.replace);
      await confirm();
      expect(stateAs<ImportFlowDone>().summary.mode, ImportMode.replace);
      expect(await ingestions(), 1);
    });

    test('that cannot be made can be asked for again', () async {
      planning.failure = StateError('secret');
      await pickFile(bytesOf(_file));
      final failed = stateAs<ImportFlowFailed>();
      expect(failed.problem, ImportFlowProblem.planning);
      expect(failed.keepsFile, isTrue);
      expect(picker.copies, isEmpty);
      planning.failure = null;
      await flow().choose(ImportMode.merge);
      expect(state(), isA<ImportFlowPreview>());
    });

    test('of a merge into a damaged journal is refused with its counts, and a '
        'replace is offered', () async {
      await seed(_device);
      await db.customStatement("UPDATE ingestion SET route = ''");
      await pickFile(bytesOf(_file));
      expect(stateAs<ImportFlowMergeRefused>().unreadable, {
        ImportRecordKind.ingestion: 1,
      });
      final refused = state();
      await flow().choose(ImportMode.merge);
      expect(state(), same(refused));
      await flow().choose(ImportMode.replace);
      final counts = stateAs<ImportFlowPreview>().plan.counts;
      expect(counts[ImportRecordKind.ingestion]!.unreadable, 1);
      await confirm();
      expect(state(), isA<ImportFlowDone>());
    });
  });

  test('only the preview the user saw is written', () async {
    await seed(_device);
    await pickFile(bytesOf(_file));
    await flow().choose(ImportMode.replace);
    final old = stateAs<ImportFlowPreview>();
    await insertRawExperience(db, '019b0000-0000-7000-8000-000000000001');
    await confirm();
    final preview = stateAs<ImportFlowPreview>();
    expect(preview.journalChanged, isTrue);
    expect(preview.plan.counts[ImportRecordKind.experience]!.removed, 2);

    // The second tap on the button of the old preview.
    await flow().confirm(old, _wording);
    await flow().answer(old, const {});
    expect(state(), same(preview));
    expect(await countRows(db, 'experience'), 2);

    await flow().confirm(preview, _wording);
    expect(state(), isA<ImportFlowDone>());
    expect(await countRows(db, 'experience'), 1);
  });

  group('the questions about planned doses', () {
    Future<String> ask() async {
      await seed(_planned);
      await pickFile(bytesOf(_takenInFile));
      final preview = stateAs<ImportFlowPreview>();
      expect(preview.answered, isFalse);
      return preview.plan.plannedHereTakenInFile.first.id;
    }

    test('are answered before anything is written', () async {
      await ask();
      final asked = state();
      await confirm();
      expect(state(), same(asked));
      expect(
        asked,
        isA<ImportFlowPreview>().having(
          (s) => s.canConfirm,
          'canConfirm',
          isFalse,
        ),
      );
      await expectLater(answer({'other'}), throwsArgumentError);
      expect(state(), same(asked));
    });

    test('a dose that was taken becomes the one of the file', () async {
      final id = await ask();
      await answer({id});
      final preview = stateAs<ImportFlowPreview>();
      expect(preview.taken, {id});
      expect(preview.canConfirm, isTrue);
      expect(preview.journalChanged, isFalse);
      expect(preview.plan.ingestionUpdates.single.id, id);
      await confirm();
      expect(state(), isA<ImportFlowDone>());
      expect(
        await column('SELECT is_planned FROM ingestion ORDER BY start_at'),
        [0, 1],
      );
    });

    test('a dose that was not taken stays planned', () async {
      await ask();
      await answer(const {});
      expect(stateAs<ImportFlowPreview>().answered, isTrue);
      await confirm();
      expect(state(), isA<ImportFlowDone>());
      expect(await column('SELECT is_planned FROM ingestion'), [1, 1]);
    });

    test('are asked again when the dose changed before the answer', () async {
      final id = await ask();
      final old = stateAs<ImportFlowPreview>();
      await db.customStatement(
        "UPDATE ingestion SET dose = 7 WHERE id = '$id'",
      );
      await answer({id});
      final preview = stateAs<ImportFlowPreview>();
      expect(preview.journalChanged, isTrue);
      expect(preview.canConfirm, isFalse);
      expect(preview.taken, isEmpty);
      expect(preview.plan.ingestionUpdates, isEmpty);
      expect(preview.plan.plannedHereTakenInFile.first.here.dose, 7);

      // The second tap on the answer to the old question.
      await flow().answer(old, {id});
      expect(state(), same(preview));
    });

    test('are asked again when the dose is planned no more', () async {
      final id = await ask();
      await db.customStatement(
        "UPDATE ingestion SET is_planned = 0 WHERE id = '$id'",
      );
      await answer({id});
      final preview = stateAs<ImportFlowPreview>();
      expect(preview.journalChanged, isTrue);
      expect(preview.canConfirm, isFalse);
      expect(preview.plan.plannedHereTakenInFile.single.id, isNot(id));
    });

    test(
      'keep their answers when something else changed, which is said',
      () async {
        final id = await ask();
        await insertRawExperience(db, '019b0000-0000-7000-8000-000000000001');
        await answer({id});
        final preview = stateAs<ImportFlowPreview>();
        expect(preview.journalChanged, isTrue);
        expect(preview.answered, isTrue);
        expect(preview.taken, {id});
        expect(preview.canConfirm, isTrue);
      },
    );

    test('are asked again when the journal changed before the write', () async {
      final id = await ask();
      await answer({id});
      await insertRawExperience(db, '019b0000-0000-7000-8000-000000000001');
      await confirm();
      final preview = stateAs<ImportFlowPreview>();
      expect(preview.journalChanged, isTrue);
      expect(preview.taken, isEmpty);
      expect(preview.canConfirm, isFalse);
      expect(await column('SELECT is_planned FROM ingestion'), [1, 1]);

      await answer({id});
      expect(stateAs<ImportFlowPreview>().journalChanged, isFalse);
      await confirm();
      expect(state(), isA<ImportFlowDone>());
    });
  });

  test('a write that fails leaves the journal as it was, and can be tried '
      'again', () async {
    await seed(_device);
    await pickFile(bytesOf(_file));
    await db.customStatement(
      'CREATE TRIGGER refuse BEFORE INSERT ON ingestion '
      "BEGIN SELECT RAISE(ABORT, 'secret'); END",
    );
    await confirm();
    final failed = stateAs<ImportFlowFailed>();
    expect(failed.problem, ImportFlowProblem.writing);
    expect(failed.keepsFile, isTrue);
    expect(await ingestions(), 1);

    await db.customStatement('DROP TRIGGER refuse');
    await flow().choose(ImportMode.merge);
    await confirm();
    expect(state(), isA<ImportFlowDone>());
    expect(await ingestions(), 2);
  });

  group('cancel', () {
    /// Cancels, and checks that nothing that still ran shows or writes
    /// anything once [release] lets it go on.
    Future<void> expectCancelled(
      Future<void> running,
      void Function() release,
    ) async {
      final rows = await ingestions();
      await flow().cancel();
      expect(state(), isA<ImportFlowIdle>());
      final seen = states.length;
      release();
      await running;
      await pumpEventQueue();
      expect(states, hasLength(seen));
      expect(await ingestions(), rows);
      await expectOver();
    }

    test('before the picker opens keeps it closed', () async {
      final swept = Completer<void>();
      sweep = swept.future;
      final picking = pickFile(bytesOf(_file));
      await pumpEventQueue();
      await expectCancelled(picking, swept.complete);
      expect(picker.picks, 0);
    });

    test('while the file of a lost pick is copied ends at once, and keeps the '
        'picker closed', () async {
      final copying = lostPick.copying = Completer<void>();
      final picking = pickFile(bytesOf(_file));
      await pumpEventQueue();
      await expectCancelled(picking, copying.complete);
      expect(picker.picks, 0);
    });

    test('while the picker is open deletes the copy that comes later, and no '
        'copy of the next pick', () async {
      final open = Completer<void>();
      final late = Completer<void>();
      picker
        ..allowsOverlap = true
        ..whileOpen = () => late.future;
      final first = pickFile(bytesOf(_file));
      await until(() => picker.picks == 1);
      await flow().cancel();

      picker
        ..whileOpen = null
        ..whileCopying = () => open.future;
      final second = flow().pick();
      await until(() => picker.copies.isNotEmpty);
      final copy = picker.copies.single;
      // The first answers now, with nothing to hold it.
      picker.whileCopying = null;
      late.complete();
      await first;
      expect(picker.copies, [copy]);
      expect(state(), isA<ImportFlowPicking>());

      open.complete();
      await second;
      expect(state(), isA<ImportFlowPreview>());
      expect(picker.copies, isEmpty);
    });

    test('while the file is read', () async {
      final hold = Completer<void>();
      picker.whileReading = () => hold.future;
      final picking = pickFile(bytesOf(_file));
      await until(() => state() is ImportFlowReading);
      await expectCancelled(picking, hold.complete);
    });

    test('at the password', () async {
      await pickFile(encrypted);
      await expectCancelled(Future.value(), () {});
    });

    test('while a password is tried', () async {
      await pickFile(encrypted);
      final hold = decrypting.hold();
      final trying = flow().submitPassword(password);
      await pumpEventQueue();
      await expectCancelled(trying, hold.complete);
    });

    test('while the preview is made', () async {
      final hold = planning.hold();
      final picking = pickFile(bytesOf(_file));
      await planning.reached;
      expect(state(), isA<ImportFlowPlanning>());
      await expectCancelled(picking, hold.complete);
    });

    test('at the preview', () async {
      await pickFile(bytesOf(_file));
      await expectCancelled(Future.value(), () {});
    });

    test('while it is written takes everything back', () async {
      await seed(_device);
      await pickFile(bytesOf(_file));
      final hold = statements.holdBatch();
      final writing = confirm();
      await statements.reached;
      expect(state(), isA<ImportFlowWriting>());
      final cancelling = flow().cancel();
      hold.complete();
      await cancelling;
      expect(state(), isA<ImportFlowIdle>());
      await writing;
      expect(await ingestions(), 1);
      await expectOver();
    });

    test('ends a write that fails by itself meanwhile', () async {
      await seed(_device);
      await pickFile(bytesOf(_file));
      final hold = statements.holdBatch();
      final writing = confirm();
      await statements.reached;
      final cancelling = flow().cancel();
      hold.completeError(StateError('disk full'));
      await cancelling;
      await writing;
      expect(state(), isA<ImportFlowIdle>());
      expect(await ingestions(), 1);
      await expectOver();
    });

    test('at any point of a write that finds another journal leaves nothing to '
        'confirm', () async {
      await seed(_device);
      var previews = 0;
      for (var wait = 0; wait < 80; wait++) {
        await pickFile(bytesOf(_file));
        await insertRawExperience(
          db,
          '019b0000-0000-7000-8000-0000000001${'$wait'.padLeft(2, '0')}',
        );
        final writing = confirm();
        for (var turn = 0; turn < wait; turn++) {
          await Future<void>.microtask(() {});
        }
        if (state() is ImportFlowPreview) previews++;
        await flow().cancel();
        expect(state(), isA<ImportFlowIdle>(), reason: 'wait $wait');
        await writing;
        expect(state(), isA<ImportFlowIdle>(), reason: 'wait $wait');
      }
      expect(previews, inExclusiveRange(0, 80), reason: 'both sides seen');
      expect(await ingestions(), 1);
    });

    test('while the preview is made does not wait for it', () async {
      final hold = planning.hold();
      final picking = pickFile(bytesOf(_file));
      await planning.reached;
      await flow().cancel();
      await picking;
      expect(hold.isCompleted, isFalse);
      hold.complete();
    });

    test('too late to stop the write says that it is done', () async {
      await seed(_device);
      await pickFile(bytesOf(_file));
      final hold = statements.holdCommit();
      final writing = confirm();
      await statements.reached;
      final cancelling = flow().cancel();
      hold.complete();
      await cancelling;
      expect(state(), isA<ImportFlowDone>());
      await writing;
      expect(await ingestions(), 2);
    });
  });

  test('the stop for a wipe deletes the copy by itself', () async {
    final hold = Completer<void>();
    picker.whileReading = () => hold.future;
    final picking = pickFile(bytesOf(_file));
    await until(() => state() is ImportFlowReading);
    expect(picker.copies, isNotEmpty);
    await work.stopAll();
    expect(picker.copies, isEmpty);
    expect(state(), isA<ImportFlowIdle>());
    hold.complete();
    await picking;
    await expectOver();
  });

  test('nothing is shown or left once the app lets go of the flow', () async {
    final open = Completer<void>();
    picker.whileOpen = () => open.future;
    final picking = pickFile(bytesOf(_file));
    await until(() => picker.picks == 1);
    final gone = flow();
    container.dispose();
    // As a screen does that goes together with the app.
    await gone.cancel();
    open.complete();
    await picking;
    expect(picker.copies, isEmpty);
  });
}

/// The tabs are open: the import is not the one of the onboarding (ADR 0051).
final class _ReadyLaunch extends LaunchController {
  @override
  LaunchState build() => const LaunchReady();
}

Future<R> _here<R>(FutureOr<R> Function() computation) async =>
    await computation();

final _wording = ImportWording(
  addition: (addition) => '[${addition.runtimeType}]',
  titleLabel: 'Title',
);

/// The journal on the device.
const Json _device = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1'},
      ],
    },
  ],
};

/// A file with one more dose.
const Json _file = {
  'experiences': [
    {
      'id': 'e2',
      'ingestions': [
        {'id': 'i2', 'at': 600},
      ],
    },
  ],
};

const Json _planned = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1', 'planned': true},
        {'id': 'i2', 'at': 60, 'planned': true},
      ],
    },
  ],
};

/// [_planned], with both doses taken.
const Json _takenInFile = {
  'experiences': [
    {
      'id': 'e1',
      'ingestions': [
        {'id': 'i1'},
        {'id': 'i2', 'at': 60},
      ],
    },
  ],
};

/// Runs what would go to another isolate, and holds or fails it.
final class _Gate {
  Object? failure;
  Future<void> Function()? before;
  Completer<void>? _hold;
  Completer<void> _reached = Completer();

  /// Completes when something waits at the gate.
  Future<void> get reached => _reached.future;

  /// Holds what comes until the result completes.
  Completer<void> hold() {
    _reached = Completer();
    return _hold = Completer();
  }

  Future<R> run<R>(FutureOr<R> Function() computation) async {
    await before?.call();
    if (_hold case final hold?) {
      _hold = null;
      _reached.complete();
      await hold.future;
    }
    if (failure case final failure?) {
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    return await computation();
  }
}

/// Holds one batch or commit of the database.
final class _Statements extends QueryInterceptor {
  Completer<void>? _batch;
  Completer<void>? _commit;
  Completer<void> _reached = Completer();

  Future<void> get reached => _reached.future;

  Completer<void> holdBatch() {
    _reached = Completer();
    return _batch = Completer();
  }

  Completer<void> holdCommit() {
    _reached = Completer();
    return _commit = Completer();
  }

  Future<void> _wait(Completer<void>? hold) async {
    if (hold == null) return;
    _batch = _commit = null;
    _reached.complete();
    await hold.future;
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) async {
    await _wait(_batch);
    await super.runBatched(executor, statements);
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    await _wait(_commit);
    await super.commitTransaction(inner);
  }
}

final class _Tokyo implements DeviceTimeZone {
  const new();

  @override
  Future<DeviceZone> current() async => const DeviceZone('Asia/Tokyo');
}

final class _NoZone implements DeviceTimeZone {
  const new();

  @override
  Future<DeviceZone> current() async => DeviceZone.utcFallback;
}
