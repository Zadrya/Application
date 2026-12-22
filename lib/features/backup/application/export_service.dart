// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/app_version.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/backup/data/export_schema_asset.dart';
import 'package:zadrya/features/backup/data/export_staging.dart';
import 'package:zadrya/features/backup/data/journal_snapshot.dart';
import 'package:zadrya/features/backup/data/share_sheet.dart';
import 'package:zadrya/features/backup/data/zadrya_container.dart';
import 'package:zadrya/features/backup/domain/container_header.dart';
import 'package:zadrya/features/backup/domain/export_document.dart';
import 'package:zadrya/features/backup/domain/export_document_codec.dart';
import 'package:zadrya/features/backup/domain/export_flow.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/data/dataset_assets.dart';
import 'package:zadrya/features/dataset/domain/json_schema.dart';
import 'package:zadrya/features/dataset/domain/strict_json.dart';
import 'package:zadrya/features/journal/data/journal_exception.dart';
import 'package:zadrya/features/onboarding/application/app_database_provider.dart';

export 'package:zadrya/features/backup/domain/export_flow.dart';

part 'export_service.g.dart';

/// The export's temporary files. Kept alive, so an export waits for the
/// sweep of the start (ADR 0044).
@Riverpod(keepAlive: true)
ExportStaging exportStaging(Ref ref) => ExportStaging();

/// The system share sheet; tests override it.
@Riverpod(keepAlive: true)
ShareSheet shareSheet(Ref ref) => const SharePlusSheet();

/// Sweeps the temporary files a crash or a share left, once per start
/// (ADR 0044). Nothing waits for it and it never fails.
@Riverpod(keepAlive: true)
Future<void> exportStartupSweep(Ref ref) =>
    ref.watch(exportStagingProvider).sweep();

/// The app's [ExportService], which every export goes through. Kept alive:
/// an export left behind by its screen still has to delete its file.
///
/// Its stop is registered with [WorkInFlight] for the wipe (ADR 0043), and
/// stays registered: a service this provider ever replaced could still have
/// an export under way.
@Riverpod(keepAlive: true)
ExportService exportService(Ref ref) {
  final work = ref.watch(workInFlightProvider);
  final service = ExportService(
    journal: () async => await readJournalSnapshot(
      ref.read(appDatabaseProvider),
      appVersion: appVersion,
      datasetVersion: await _datasetVersion(ref),
      clock: ref.read(clockProvider),
    ),
    schema: () => loadAssetBytes(rootBundle, exportSchemaAsset),
    staging: ref.watch(exportStagingProvider),
    share: ref.watch(shareSheetProvider),
    clock: ref.watch(clockProvider),
    work: work,
  );
  work.register(service.stop);
  return service;
}

/// The version of the active dataset as the start recorded it
/// (`dataset_state`, ADR 0040), or else the one the screens show. Throws a
/// [JournalStorageException] with only the error's type when the database
/// fails, as [readJournalSnapshot] does.
Future<String> _datasetVersion(Ref ref) async {
  final db = ref.read(appDatabaseProvider);
  final String? version;
  try {
    final row = await db.select(db.datasetStates).getSingleOrNull();
    version = row?.activeVersion;
  } on Exception catch (error) {
    throw JournalStorageException('${error.runtimeType}');
  }
  if (version != null) return version;
  return '${(await ref.read(activeDatasetProvider.future)).datasetVersion}';
}

/// Lets the caller abandon a running export.
final class ExportCancellation {
  bool _cancelled = false;

  /// Whether [cancel] was called.
  bool get isCancelled => _cancelled;

  /// Abandons the export: a derivation under way runs to its end in its
  /// isolate and is thrown away, and no share sheet opens (ADR 0045).
  void cancel() => _cancelled = true;
}

/// One export under way.
final class _Running {
  new(this.cancellation);

  final ExportCancellation cancellation;

  /// Whether the share sheet was given the file: nothing more is written.
  bool isSharing = false;

  /// Completes when the export ended and its file is gone.
  final Completer<void> ended = Completer();
}

/// Makes one export and hands it to the share sheet (UC-11).
///
/// Writing, checking and sealing the JSON run in other isolates. The
/// password and the JSON are only passed along the call, never kept in the
/// service, logged or put in an error.
interface class ExportService {
  /// Creates the service over its parts: `journal` reads the document to
  /// export and `schema` the bytes of its schema.
  new({
    required this._journal,
    required this._schema,
    required this._staging,
    required this._share,
    required this._clock,
    required this._work,
    ZadryaContainer? container,
    this._run = Isolate.run,
  }) : _container = container ?? ZadryaContainer();

  final Future<ExportDocument> Function() _journal;
  final Future<Uint8List> Function() _schema;
  final ExportStaging _staging;
  final ShareSheet _share;
  final Clock _clock;
  final WorkInFlight _work;
  final ZadryaContainer _container;
  final ContainerRunner _run;
  final Set<_Running> _running = {};
  int _stops = 0;

  /// Stops every export under way and completes once none can write a file
  /// any more. The wipe (UC-14) calls it through [WorkInFlight] before it
  /// deletes anything.
  ///
  /// An export that has not opened the share sheet yet is abandoned and
  /// awaited, up to the end of its key derivation. One whose sheet is open
  /// only loses its file: the sheet belongs to the system, which may never
  /// answer (ADR 0045). An export asked for meanwhile, or while
  /// [WorkInFlight.isHeld], is cancelled at once.
  ///
  /// It deletes the export files that are left, the share plugin's copies of
  /// earlier exports included. Throws an [ExportStagingException] only when a
  /// staging file stays while a share sheet is open, because the plugin may
  /// still copy it. Anything else it cannot delete is the wipe's to delete
  /// and to report: no work follows it.
  Future<void> stop() async {
    _stops++;
    try {
      await Future.wait([
        for (final running in _running.toList()) _abandon(running),
      ]);
      final sourcesGone = await _staging.clear();
      // Only exports with an open sheet are left here.
      if (!sourcesGone && _running.isNotEmpty) {
        throw const ExportStagingException(diskFull: false);
      }
    } finally {
      _stops--;
    }
  }

  /// Completes when [running] can no longer write its file.
  Future<void> _abandon(_Running running) async {
    running.cancellation.cancel();
    if (!running.isSharing) await running.ended.future;
  }

  /// Exports as [request] asks and returns how it ended; it never throws.
  /// [onStage] hears each stage as it starts. The staging file is deleted
  /// before this returns, whatever the result.
  Future<ExportResult> export(
    ExportRequest request, {
    required ExportCancellation cancellation,
    void Function(ExportStage stage)? onStage,
  }) {
    if (_stops > 0 || _work.isHeld) {
      return Future.syncValue(const ExportCancelled());
    }
    final running = _Running(cancellation);
    _running.add(running);
    // Not async, so that nothing here holds the password while the share
    // sheet is open: only `_stage` gets it, and it ends before that.
    return _finish(
      running,
      _stage(request, cancellation, onStage),
      mimeType: switch (request) {
        EncryptedExport() => 'application/octet-stream',
        PlainExport() => 'application/json',
      },
      onStage: onStage,
    );
  }

  /// Shares the file of [staging] as [mimeType], deletes it and ends
  /// [running].
  Future<ExportResult> _finish(
    _Running running,
    Future<StagedExport?> staging, {
    required String mimeType,
    required void Function(ExportStage stage)? onStage,
  }) async {
    StagedExport? staged;
    try {
      staged = await staging;
      if (staged == null || running.cancellation.isCancelled) {
        return const ExportCancelled();
      }
      running.isSharing = true;
      onStage?.call(ExportStage.sharing);
      final outcome = await _share.share(staged.file, mimeType: mimeType);
      return switch (outcome) {
        ShareOutcome.shared => const ExportShared(),
        ShareOutcome.dismissed => const ExportNotShared(),
        ShareOutcome.unknown => const ExportUnconfirmed(),
      };
    } on JournalSnapshotException catch (error) {
      return ExportFailed(
        ExportProblem.unreadableRows,
        unreadableRows: error.unreadableRows,
      );
    } on ExportDocumentException {
      return ExportFailed(ExportProblem.invalidDocument);
    } on JournalStorageException {
      return ExportFailed(ExportProblem.journalUnavailable);
    } on ContainerException catch (error) {
      return ExportFailed(
        error.refusal == ContainerRefusal.tooLarge
            ? ExportProblem.tooLarge
            : ExportProblem.unexpected,
      );
    } on ExportStagingException catch (error) {
      return ExportFailed(
        error.diskFull ? ExportProblem.diskFull : ExportProblem.fileFailed,
      );
    } on ShareSheetException catch (error) {
      await _staging.deleteShareCopies();
      return ExportFailed(
        error.diskFull ? ExportProblem.diskFull : ExportProblem.shareFailed,
      );
    } on Object {
      // Not even the type is kept: an arbitrary error could quote the
      // journal.
      return ExportFailed(ExportProblem.unexpected);
    } finally {
      await staged?.delete();
      _running.remove(running);
      running.ended.complete();
    }
  }

  /// The staged file, or null when cancelled before writing it. The JSON
  /// and the sealed bytes live only in here, not while the sheet is open.
  Future<StagedExport?> _stage(
    ExportRequest request,
    ExportCancellation cancellation,
    void Function(ExportStage stage)? onStage,
  ) async {
    onStage?.call(ExportStage.reading);
    final encrypted = request is EncryptedExport;
    var bytes = await _exportJson(_run, await _journal(), await _schema());
    if (cancellation.isCancelled) return null;
    switch (request) {
      case EncryptedExport(:final password):
        onStage?.call(ExportStage.encrypting);
        bytes = await _container.seal(bytes, password);
        if (cancellation.isCancelled) return null;
      case PlainExport():
        // The sealed file has the same cap (ADR 0040, The document).
        if (bytes.length > maxContainerFileLength) {
          throw const ContainerException(ContainerRefusal.tooLarge);
        }
    }
    return await _staging.stage(
      exportFileName(_clock.now().toLocal(), encrypted: encrypted),
      bytes,
    );
  }
}

/// The UTF-8 JSON of [document], read back as the import would read it
/// against [schema], so the app never writes a file its own reader refuses
/// (ADR 0040, The document). A function of its own, so what it sends to the
/// isolate holds nothing else.
Future<Uint8List> _exportJson(
  ContainerRunner run,
  ExportDocument document,
  Uint8List schema,
) => run(() {
  final json = Uint8List.fromList(exportDocumentBytes(document));
  decodeExportDocument(
    json,
    schema: JsonSchema.fromJson(parseStrictJson(schema)),
  );
  return json;
});
