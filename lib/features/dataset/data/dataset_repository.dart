// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
import 'package:zadrya/features/dataset/data/dataset_file_store.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/models/release_manifest.dart';
import 'package:zadrya/features/dataset/domain/release_verifier.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/signature.dart';

/// Where the active dataset comes from; the values of `dataset_state.source`.
enum DatasetSource {
  /// Shipped inside the app.
  bundled,

  /// Downloaded and verified.
  downloaded,
}

/// The dataset the app uses now.
@immutable
final class ActiveDataset {
  /// Creates the result.
  const new({required this.loaded, required this.source, this.fallbackReason});

  /// The verified catalog.
  final LoadedDataset loaded;

  /// Where it comes from.
  final DatasetSource source;

  /// Why a downloaded dataset was set aside for the bundled one at this
  /// start, if it was: the app tells the user (Zadrya/Data ADR 3).
  final DatasetRejectedException? fallbackReason;
}

/// Chooses, installs and restores the active substance dataset, and records
/// it in the single row of `dataset_state` (docs/SPEC.md, "Substance
/// dataset", "In the app").
///
/// - [loadActive], at every start: the downloaded dataset if it verifies
///   again in full (signature, hash, schemas, versions), otherwise the
///   bundled one, and the reason;
/// - [install]: verify a downloaded release, write it atomically, then point
///   `dataset_state` at it in a transaction. It becomes active at the next
///   [loadActive] (the next start, or a confirmation in UC-13);
/// - [restoreBundled]: always available, the only way back to an older
///   dataset.
///
/// A refusal is a [DatasetRejectedException] and never changes the active
/// dataset or the row.
///
/// These three run one at a time, in the order they were called: each reads
/// the row, then acts on the files it names, so two at once could delete a
/// release the other just recorded. [recordCheck] takes its turn with them, or
/// one that read the row before it would write the earlier time back. Each of
/// the three tells its caller what it decided through a callback that runs
/// before the next one starts, so what the app holds in memory always follows
/// the row.
final class DatasetRepository {
  /// Creates the repository.
  new({
    required this._database,
    required this._store,
    required this._bundledBytes,
    required this._schemas,
    required List<PinnedKey> pinnedKeys,
    required this._appVersion,
    DateTime Function()? clock,
  }) : _pinnedKeys = List.unmodifiable(pinnedKeys),
       _clock = clock ?? DateTime.now;

  final AppDatabase _database;
  final DatasetFileStore _store;
  final Future<Uint8List> Function() _bundledBytes;
  final DatasetSchemas _schemas;
  final List<PinnedKey> _pinnedKeys;
  final SemanticVersion _appVersion;
  final DateTime Function() _clock;

  LoadedDataset? _bundled;

  /// Completes when the last operation queued ends; null when none runs.
  Future<void>? _last;

  /// Runs [action] once every operation queued before it has ended.
  Future<T> _exclusive<T>(Future<T> Function() action) async {
    final previous = _last;
    final done = Completer<void>();
    _last = done.future;
    try {
      if (previous != null) await previous;
      return await action();
    } finally {
      if (identical(_last, done.future)) _last = null;
      done.complete();
    }
  }

  /// Completes when no operation writes files or the row: every one queued
  /// has ended, also those queued while it waits.
  Future<void> whenIdle() async {
    while (_last != null) {
      await _last;
    }
  }

  /// The bundled dataset, read and validated once. A bundled dataset that
  /// fails is a defect of the build, never a reason to trust a download: the
  /// error propagates.
  Future<LoadedDataset> bundled() async =>
      _bundled ??= loadBundledDataset(await _bundledBytes(), _schemas);

  /// The current `dataset_state` row, if any.
  Future<DatasetStateRow?> state() =>
      _database.select(_database.datasetStates).getSingleOrNull();

  /// Chooses the active dataset at start and records it. A stored download
  /// that fails in any way, typed or not, falls back to the bundled dataset
  /// with the reason; only a broken bundled dataset throws.
  ///
  /// [whenChosen] hears the result before another operation starts.
  Future<ActiveDataset> loadActive({
    void Function(ActiveDataset active)? whenChosen,
  }) => _exclusive(() async {
    final active = await _loadActive();
    whenChosen?.call(active);
    return active;
  });

  Future<ActiveDataset> _loadActive() async {
    final bundled = await this.bundled();
    final row = await state();
    if (row != null && row.source == DatasetSource.downloaded.name) {
      final DatasetRejectedException reason;
      try {
        final loaded = await _verifyStored(row, bundled);
        await _cleanUp(keep: row.sha256);
        return ActiveDataset(loaded: loaded, source: DatasetSource.downloaded);
      } on DatasetRejectedException catch (rejection) {
        reason = rejection;
      } on Object catch (problem) {
        // Anything else still means a download that cannot be trusted, and
        // must never stop the app from starting on the bundled dataset.
        reason = StoredDatasetUnreadableException(
          'the downloaded dataset could not be checked: $problem',
        );
      }
      await _activateBundled(bundled, previous: row);
      await _cleanUp();
      return ActiveDataset(
        loaded: bundled,
        source: DatasetSource.bundled,
        fallbackReason: reason,
      );
    }
    if (!_isRecorded(row, bundled, DatasetSource.bundled)) {
      await _activateBundled(bundled, previous: row);
    }
    await _cleanUp();
    return ActiveDataset(loaded: bundled, source: DatasetSource.bundled);
  }

  /// Verifies [files], the release tagged [tag], against the active and
  /// bundled versions, stores it and records it as the active dataset from
  /// the next [loadActive].
  ///
  /// [whenInstalled] hears the release before another operation starts.
  Future<VerifiedRelease> install(
    ReleaseFiles files, {
    required String tag,
    void Function(VerifiedRelease release)? whenInstalled,
  }) => _exclusive(() async {
    final release = await _install(files, tag: tag);
    whenInstalled?.call(release);
    return release;
  });

  Future<VerifiedRelease> _install(
    ReleaseFiles files, {
    required String tag,
  }) async {
    final bundled = await this.bundled();
    final row = await state();
    final active = row == null
        ? bundled.dataset.datasetVersion
        : SemanticVersion.tryParse(row.activeVersion);
    final release = await verifyRelease(
      files: files,
      pinnedKeys: _pinnedKeys,
      schemas: _schemas,
      appVersion: _appVersion,
      bundledVersion: bundled.dataset.datasetVersion,
      activeVersion: active,
    );
    final version = release.loaded.dataset.datasetVersion;
    if (DatasetDownloadClient.versionOfTag(tag) != '$version') {
      throw ReleaseTagMismatchException(
        'the release $tag holds a signed dataset of version $version',
      );
    }
    final sha256 = release.loaded.sha256;
    await _store.write(sha256, files);
    await _record(
      release.loaded,
      DatasetSource.downloaded,
      lastCheckAt: row?.lastCheckAt,
    );
    await _cleanUp(keep: sha256);
    return release;
  }

  /// Records that an update check starts at [at], before its first request
  /// (docs/adr/0046-dataset-update-flow.md), whatever its outcome will be.
  /// Throws a [StateError] when no `dataset_state` row exists: a check is
  /// then never sent, since it could not be recorded.
  Future<void> recordCheck(DateTime at) => _exclusive(() async {
    final updated = await _database.write(
      () =>
          (_database.update(
            _database.datasetStates,
          )..where((s) => s.id.equals(1))).write(
            DatasetStatesCompanion(
              lastCheckAt: Value(at.toUtc().millisecondsSinceEpoch),
            ),
          ),
    );
    if (updated == 0) {
      throw StateError('no dataset_state row records the check');
    }
  });

  /// Reads the manifest of the release of version [release] before its
  /// dataset is downloaded, with this app's schemas and version: it may only
  /// refuse (`precheckManifest`).
  ReleaseManifest precheck(
    Uint8List manifest, {
    required SemanticVersion release,
  }) => precheckManifest(
    manifest,
    schemas: _schemas,
    releaseVersion: release,
    appVersion: _appVersion,
  );

  /// Makes the bundled dataset active again and deletes downloaded ones.
  ///
  /// [whenChosen] hears the result before another operation starts.
  Future<ActiveDataset> restoreBundled({
    void Function(ActiveDataset active)? whenChosen,
  }) => _exclusive(() async {
    final bundled = await this.bundled();
    await _activateBundled(bundled, previous: await state());
    await _cleanUp();
    final active = ActiveDataset(
      loaded: bundled,
      source: DatasetSource.bundled,
    );
    whenChosen?.call(active);
    return active;
  });

  /// Deletes the stored releases other than [keep], as best it can. It runs
  /// after the row is committed, and the row alone decides which dataset is
  /// active: a file that cannot be deleted is no failure of the operation,
  /// and the next cleanup (at the latest, the next start) tries again.
  Future<void> _cleanUp({String? keep}) async {
    try {
      await _store.deleteAllExcept(keep);
    } on Object {
      // A leftover is never read: no row names it.
    }
  }

  Future<LoadedDataset> _verifyStored(
    DatasetStateRow row,
    LoadedDataset bundled,
  ) async {
    final files = await _store.read(row.sha256);
    if (files == null) {
      throw StoredDatasetMissingException(
        'the downloaded dataset ${row.sha256} is missing or incomplete',
      );
    }
    final actual = sha256Hex(files.substances);
    if (actual != row.sha256) {
      throw HashMismatchException(
        'the stored dataset has SHA-256 $actual, it was installed as '
        '${row.sha256}',
      );
    }
    // The stored files can change after the download: everything is checked
    // again. The version only has to be the bundled one or newer.
    final release = await verifyRelease(
      files: files,
      pinnedKeys: _pinnedKeys,
      schemas: _schemas,
      appVersion: _appVersion,
      bundledVersion: bundled.dataset.datasetVersion,
    );
    return release.loaded;
  }

  bool _isRecorded(
    DatasetStateRow? row,
    LoadedDataset loaded,
    DatasetSource source,
  ) =>
      row != null &&
      row.source == source.name &&
      row.sha256 == loaded.sha256 &&
      row.activeVersion == '${loaded.dataset.datasetVersion}' &&
      row.schemaVersion == '${loaded.dataset.schemaVersion}';

  Future<void> _activateBundled(
    LoadedDataset bundled, {
    required DatasetStateRow? previous,
  }) => _record(
    bundled,
    DatasetSource.bundled,
    lastCheckAt: previous?.lastCheckAt,
  );

  Future<void> _record(
    LoadedDataset loaded,
    DatasetSource source, {
    required int? lastCheckAt,
  }) => _database.write(
    () => _database
        .into(_database.datasetStates)
        .insertOnConflictUpdate(
          DatasetStatesCompanion.insert(
            id: const Value(1),
            activeVersion: '${loaded.dataset.datasetVersion}',
            schemaVersion: '${loaded.dataset.schemaVersion}',
            source: source.name,
            sha256: loaded.sha256,
            installedAt: _clock().toUtc().millisecondsSinceEpoch,
            lastCheckAt: Value(lastCheckAt),
          ),
        ),
  );
}
