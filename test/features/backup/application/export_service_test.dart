// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/data/journal_snapshot.dart';
import 'package:zadrya/features/backup/data/share_sheet.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';

import '../../journal/data/journal_test_support.dart';
import '../../substances/presentation/screen_dataset.dart';
import '../fake_share_sheet.dart';

/// One export from the journal to the share sheet (UC-11, ADR 0044,
/// ADR 0045): what is shared, what is left on disk and every way it ends.
void main() {
  const password = 'correct horse battery';
  final now = DateTime(2026, 12, 16, 10);
  final schema = File('docs/export/zadrya-export-v1.schema.json');

  late Directory root;
  late FakeShareSheet sheet;
  late WorkInFlight work;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('export_service_test');
    sheet = FakeShareSheet();
    work = WorkInFlight();
  });
  tearDown(() => root.delete(recursive: true));

  List<FileSystemEntity> staged() {
    final directory = Directory('${root.path}/export-staging');
    return directory.existsSync() ? directory.listSync() : const [];
  }

  ExportDocument document({Map<String, Object?> settings = const {}}) =>
      ExportDocument(
        exportedAt: now.toUtc(),
        appVersion: '0.1.0',
        datasetVersion: '1.2.3',
        settings: settings,
      );

  ExportService service({
    Future<ExportDocument> Function()? journal,
    Future<List<Directory>> Function()? roots,
    ZadryaContainer? container,
    ContainerRunner? run,
  }) {
    final parts = (
      journal: journal ?? () async => document(),
      staging: ExportStaging(roots: roots ?? () async => [root]),
    );
    return run == null
        ? ExportService(
            journal: parts.journal,
            schema: schema.readAsBytes,
            staging: parts.staging,
            share: sheet,
            clock: FixedClock(now),
            work: work,
            container: container,
          )
        : ExportService(
            journal: parts.journal,
            schema: schema.readAsBytes,
            staging: parts.staging,
            share: sheet,
            clock: FixedClock(now),
            work: work,
            container: container,
            run: run,
          );
  }

  Future<ExportResult> export(
    ExportService service, {
    ExportRequest request = const PlainExport(),
    ExportCancellation? cancellation,
    void Function(ExportStage)? onStage,
  }) => service.export(
    request,
    cancellation: cancellation ?? ExportCancellation(),
    onStage: onStage,
  );

  Matcher failed(ExportProblem problem) =>
      isA<ExportFailed>().having((e) => e.problem, 'problem', problem);

  test('an encrypted export opens with its password, then is gone', () async {
    final stages = <ExportStage>[];
    final result = await export(
      service(),
      request: const EncryptedExport(password),
      onStage: stages.add,
    );

    expect(result, isA<ExportShared>());
    expect(stages, ExportStage.values);
    final shared = sheet.shared.single;
    expect(shared.file.uri.pathSegments.last, 'zadrya-2026-12-16.zadrya');
    expect(shared.mimeType, 'application/octet-stream');
    expect(ascii.decode(shared.bytes.sublist(0, 4)), 'ZDRY');
    final json = await ZadryaContainer().open(shared.bytes, password);
    expect(jsonDecode(utf8.decode(json)), encodeExportDocument(document()));
    expect(staged(), isEmpty);
  });

  test('a plain export is the JSON itself, then is gone', () async {
    final stages = <ExportStage>[];
    final result = await export(service(), onStage: stages.add);

    expect(result, isA<ExportShared>());
    expect(stages, [ExportStage.reading, ExportStage.sharing]);
    final shared = sheet.shared.single;
    expect(
      shared.file.uri.pathSegments.last,
      'zadrya-2026-12-16-unencrypted.json',
    );
    expect(shared.mimeType, 'application/json');
    expect(
      jsonDecode(utf8.decode(shared.bytes)),
      encodeExportDocument(document()),
    );
    expect(staged(), isEmpty);
  });

  for (final (outcome, type) in [
    (ShareOutcome.dismissed, isA<ExportNotShared>()),
    (ShareOutcome.unknown, isA<ExportUnconfirmed>()),
  ]) {
    test('the sheet answers ${outcome.name}: the file is gone too', () async {
      sheet.outcome = outcome;
      expect(await export(service()), type);
      expect(staged(), isEmpty);
    });
  }

  for (final (failure, problem) in [
    (const ShareSheetException(), ExportProblem.shareFailed),
    (const ShareSheetException(diskFull: true), ExportProblem.diskFull),
    (StateError('x'), ExportProblem.unexpected),
  ]) {
    test('a share that throws $failure: the file is gone too', () async {
      sheet.failure = failure;
      final copy = File('${root.path}/share_plus/copy')
        ..createSync(recursive: true);
      expect(await export(service()), failed(problem));
      expect(staged(), isEmpty);
      expect(copy.existsSync(), failure is! ShareSheetException);
    });
  }

  test('rows that cannot be read refuse the export, with counts', () async {
    final result = await export(
      service(
        journal: () async =>
            throw JournalSnapshotException(const {'ingestion': 2}),
      ),
    );
    expect(result, failed(ExportProblem.unreadableRows));
    expect((result as ExportFailed).unreadableRows, {'ingestion': 2});
    expect(sheet.shared, isEmpty);
    expect(staged(), isEmpty);
  });

  for (final (error, problem) in <(Object, ExportProblem)>[
    (
      const ExportDocumentException(ExportRefusal.duplicateId),
      ExportProblem.invalidDocument,
    ),
    (
      const JournalStorageException('SqliteException'),
      ExportProblem.journalUnavailable,
    ),
    (StateError('private text'), ExportProblem.unexpected),
  ]) {
    test('reading fails with ${error.runtimeType}: ${problem.name}', () async {
      final result = await export(
        service(
          journal: () async =>
              Error.throwWithStackTrace(error, StackTrace.current),
        ),
      );
      expect(result, failed(problem));
      expect('$result', isNot(contains('private')));
      expect(sheet.shared, isEmpty);
    });
  }

  test('a document its own reader refuses is never shared', () async {
    final result = await export(
      service(journal: () async => document(settings: const {'unknown': 1})),
    );
    expect(result, failed(ExportProblem.invalidDocument));
    expect(sheet.shared, isEmpty);
    expect(staged(), isEmpty);
  });

  test('a full disk', () async {
    final result = await export(
      service(
        roots: () async => throw const FileSystemException(
          'write failed',
          '/x',
          OSError('No space left on device', 28),
        ),
      ),
    );
    expect(result, failed(ExportProblem.diskFull));
    expect(sheet.shared, isEmpty);
  });

  test('a temporary directory that cannot be used', () async {
    final result = await export(
      service(roots: () async => throw const FileSystemException('denied')),
    );
    expect(result, failed(ExportProblem.fileFailed));
  });

  /// A runner that does the work, then swaps the bytes it returns.
  ContainerRunner returning(Uint8List bytes) => <R>(computation) async {
    await computation();
    return bytes as R;
  };

  test('a plain file over the 50 MB the import reads is refused', () async {
    final result = await export(
      service(run: returning(Uint8List(maxContainerFileLength + 1))),
    );
    expect(result, failed(ExportProblem.tooLarge));
    expect(sheet.shared, isEmpty);
    expect(staged(), isEmpty);
  });

  test('a plain file of exactly 50 MB is shared', () async {
    final result = await export(
      service(run: returning(Uint8List(maxContainerFileLength))),
    );
    expect(result, isA<ExportShared>());
  });

  test('an encrypted export over the document cap is refused', () async {
    final result = await export(
      service(run: returning(Uint8List(maxPlaintextLength + 1))),
      request: const EncryptedExport(password),
    );
    expect(result, failed(ExportProblem.tooLarge));
    expect(sheet.shared, isEmpty);
  });

  group('cancelled', () {
    for (final stage in [ExportStage.reading, ExportStage.encrypting]) {
      test('while ${stage.name}: no file and no share sheet', () async {
        final cancellation = ExportCancellation();
        final result = await export(
          service(),
          request: const EncryptedExport(password),
          cancellation: cancellation,
          onStage: (s) {
            if (s == stage) cancellation.cancel();
          },
        );
        expect(result, isA<ExportCancelled>());
        expect(sheet.shared, isEmpty);
        expect(staged(), isEmpty);
      });
    }

    test('during the encryption: no file is even started', () async {
      final cancellation = ExportCancellation();
      var asked = 0;
      final result = await export(
        service(
          container: ZadryaContainer(
            run: <R>(computation) async {
              cancellation.cancel();
              return await computation();
            },
          ),
          roots: () async {
            asked++;
            return [root];
          },
        ),
        request: const EncryptedExport(password),
        cancellation: cancellation,
      );
      expect(result, isA<ExportCancelled>());
      expect(asked, 0);
    });

    test('while writing the file: it is deleted', () async {
      final cancellation = ExportCancellation();
      final result = await export(
        service(
          roots: () async {
            cancellation.cancel();
            return [root];
          },
        ),
        cancellation: cancellation,
      );
      expect(result, isA<ExportCancelled>());
      expect(sheet.shared, isEmpty);
      expect(staged(), isEmpty);
    });

    test('while the sheet is open: the share ends as it ends', () async {
      final cancellation = ExportCancellation();
      sheet.whileOpen = () async => cancellation.cancel();
      expect(
        await export(service(), cancellation: cancellation),
        isA<ExportShared>(),
      );
      expect(staged(), isEmpty);
    });
  });

  group('stop, before a wipe', () {
    test('with nothing under way ends at once', () => service().stop());

    test('waits for an export that is encrypting: no file, no sheet', () async {
      final sealing = Completer<void>();
      final reached = Completer<void>();
      final exports = service(
        container: ZadryaContainer(
          run: <R>(computation) async {
            reached.complete();
            await sealing.future;
            return await computation();
          },
        ),
      );
      final result = export(exports, request: const EncryptedExport(password));
      await reached.future;

      var stopped = false;
      final stopping = exports.stop().then((_) => stopped = true);
      await pumpEventQueue();
      expect(stopped, isFalse, reason: 'the export still runs');

      sealing.complete();
      await stopping;
      expect(staged(), isEmpty);
      expect(await result, isA<ExportCancelled>());
      expect(sheet.shared, isEmpty);
    });

    test('waits for a file being written, which is deleted', () async {
      final writing = Completer<void>();
      final reached = Completer<void>();
      final exports = service(
        roots: () async {
          if (!reached.isCompleted) reached.complete();
          await writing.future;
          return [root];
        },
      );
      final result = export(exports);
      await reached.future;
      final stopping = exports.stop();
      writing.complete();
      await stopping;
      expect(staged(), isEmpty);
      expect(await result, isA<ExportCancelled>());
      expect(sheet.shared, isEmpty);
    });

    test('deletes the file of an open sheet without waiting for it', () async {
      final open = Completer<void>();
      final reached = Completer<void>();
      sheet.whileOpen = () {
        reached.complete();
        return open.future;
      };
      final exports = service();
      final result = export(exports);
      await reached.future;
      expect(staged(), isNotEmpty);

      await exports.stop();
      expect(staged(), isEmpty);

      open.complete();
      expect(await result, isA<ExportShared>());
      await exports.stop(); // Nothing under way any more.
    });

    test("deletes the share plugin's copies, earlier ones too", () async {
      final copy = File('${root.path}/share_plus/zadrya.json');
      sheet.whileOpen = () async {
        await copy.create(recursive: true);
        await copy.writeAsString('{}');
      };
      final exports = service();
      expect(await export(exports), isA<ExportShared>());
      expect(copy.existsSync(), isTrue, reason: 'another app may read it');

      await exports.stop();
      expect(root.listSync(), isEmpty);
    });

    test('an export asked for meanwhile is cancelled at once', () async {
      final reading = Completer<void>();
      var reads = 0;
      final exports = service(
        journal: () async {
          reads++;
          await reading.future;
          return document();
        },
      );
      final first = export(exports);
      final stopping = exports.stop();
      expect(await export(exports), isA<ExportCancelled>());
      expect(reads, 1);

      reading.complete();
      await stopping;
      expect(await first, isA<ExportCancelled>());
      expect(root.listSync(), isEmpty);

      expect(await export(exports), isA<ExportShared>(), reason: 'after it');
    });

    test('two at once: none starts until both have ended', () async {
      final second = Completer<void>();
      var asked = 0;
      final exports = service(
        roots: () async {
          if (++asked == 2) await second.future;
          return [root];
        },
      );
      final stopping = [exports.stop(), exports.stop()];
      await stopping.first;
      expect(await export(exports), isA<ExportCancelled>());

      second.complete();
      await stopping.last;
      expect(await export(exports), isA<ExportShared>());
    });

    test('what it cannot delete with no sheet open is left to the wipe', () {
      final exports = service(
        roots: () async => throw const FileSystemException('secret'),
      );
      final result = export(exports);
      expect(exports.stop(), completes);
      expect(result, completion(isA<ExportCancelled>()));
    });

    test('fails when a staging file stays while a sheet is open', () async {
      final open = Completer<void>();
      final reached = Completer<void>();
      sheet.whileOpen = () {
        reached.complete();
        return open.future;
      };
      final exports = service();
      final result = export(exports);
      await reached.future;
      final locked = staged().single.path;
      await Process.run('chmod', ['500', locked]);

      await expectLater(exports.stop(), throwsA(isA<ExportStagingException>()));

      await Process.run('chmod', ['700', locked]);
      await exports.stop();
      expect(root.listSync(), isEmpty);
      open.complete();
      await result;
    });

    test('no export starts from the stop to the release', () async {
      final exports = service();
      work.register(exports.stop);
      expect(await work.stopAll(), isTrue);
      expect(await export(exports), isA<ExportCancelled>());
      expect(sheet.shared, isEmpty);

      work.release();
      expect(await export(exports), isA<ExportShared>());
    });

    test('stops two exports at once', () async {
      final exports = service();
      final results = [export(exports), export(exports)];
      await exports.stop();
      expect(staged(), isEmpty);
      expect(await Future.wait(results), everyElement(isA<ExportCancelled>()));
      expect(sheet.shared, isEmpty);
    });
  });

  test('the app service exports its database and dataset version', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final db = openTestDatabase();
    addTearDown(db.close);
    const id = '019b0000-0000-7000-8000-000000000001';
    await insertRawExperience(db, id);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeDatasetProvider.overrideWith((ref) async => screenDataset),
        clockProvider.overrideWithValue(FixedClock(now)),
        shareSheetProvider.overrideWithValue(sheet),
        exportStagingProvider.overrideWithValue(
          ExportStaging(roots: () async => [root]),
        ),
      ],
    );
    addTearDown(container.dispose);

    Future<Map<String, Object?>> exported() async {
      final result = await export(container.read(exportServiceProvider));
      expect(result, isA<ExportShared>());
      return jsonDecode(utf8.decode(sheet.shared.last.bytes))
          as Map<String, Object?>;
    }

    // Without a recorded dataset, the one on screen.
    final first = await exported();
    expect(first['datasetVersion'], '${screenDataset.datasetVersion}');
    expect((first['experiences']! as List).single, containsPair('id', id));

    await db
        .into(db.datasetStates)
        .insert(
          DatasetStatesCompanion.insert(
            activeVersion: '9.8.7',
            schemaVersion: '1.0.0',
            source: 'downloaded',
            sha256: '0' * 64,
            installedAt: 0,
          ),
        );
    expect((await exported())['datasetVersion'], '9.8.7');
  });

  test('a database that fails on the dataset version is said to', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final db = openTestDatabase();
    addTearDown(db.close);
    await db.customStatement('DROP TABLE dataset_state');
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeDatasetProvider.overrideWith((ref) async => screenDataset),
        clockProvider.overrideWithValue(FixedClock(now)),
        shareSheetProvider.overrideWithValue(sheet),
        exportStagingProvider.overrideWithValue(
          ExportStaging(roots: () async => [root]),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(
      await export(container.read(exportServiceProvider)),
      failed(ExportProblem.journalUnavailable),
    );
    expect(sheet.shared, isEmpty);
  });
}
