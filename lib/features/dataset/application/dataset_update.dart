// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/time/clock.dart';
import 'package:zadrya/core/time/time_providers.dart';
import 'package:zadrya/core/work/work_in_flight.dart';
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/data/dataset_download_client.dart';
import 'package:zadrya/features/dataset/data/dataset_http_client.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';
import 'package:zadrya/features/dataset/domain/update_check.dart';
import 'package:zadrya/features/dataset/domain/update_schedule.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';

export 'package:zadrya/features/dataset/domain/update_check.dart'
    show UpdateCheckOutcome;

part 'dataset_update.g.dart';

/// What a running check is doing, as the settings show it.
enum UpdatePhase {
  /// Recording the check and asking GitHub for the latest release.
  checking,

  /// Downloading the dataset and its signature.
  downloading,

  /// Verifying and storing the download; it can no longer be cancelled.
  verifying,
}

/// How a check ended, with the version a new dataset has.
@immutable
final class UpdateCheckResult {
  /// Creates the result.
  const new(this.outcome, {this.version});

  /// The outcome.
  final UpdateCheckOutcome outcome;

  /// The version installed, when [outcome] is
  /// [UpdateCheckOutcome.installed].
  final SemanticVersion? version;

  @override
  bool operator ==(Object other) =>
      other is UpdateCheckResult &&
      other.outcome == outcome &&
      other.version == version;

  @override
  int get hashCode => Object.hash(outcome, version);

  @override
  String toString() => 'UpdateCheckResult(${outcome.name}, $version)';
}

/// One dataset update check, start to end (docs/adr/0046-dataset-update-flow.md):
///
/// 1. `last_check_at` is written before the first request; when it cannot
///    be, nothing is sent;
/// 2. the tag of the latest release is read; a release that is not newer
///    than the active dataset ends the check as up to date;
/// 3. its manifest is downloaded and may refuse the release early
///    (`precheckManifest`);
/// 4. the dataset and its signature are downloaded;
/// 5. `install` verifies the three files in full, writes them atomically and
///    records them in `dataset_state`. They become active on confirmation or
///    at the next start.
///
/// Every failure is an outcome, never an exception, and none changes the
/// active dataset or the journal.
final class DatasetUpdater {
  /// Creates the updater.
  const new({
    required this._client,
    required this._repository,
    required this._clock,
  });

  final DatasetDownloadClient _client;
  final DatasetRepository _repository;
  final Clock _clock;

  /// Runs the check; [onPhase] hears each phase as it starts, and
  /// [cancellation] stops it until the verification starts. [onInstalled]
  /// hears the version installed before anything else can replace it.
  Future<UpdateCheckResult> check({
    DownloadCancellation? cancellation,
    void Function(UpdatePhase phase)? onPhase,
    void Function(SemanticVersion version)? onInstalled,
  }) async {
    onPhase?.call(UpdatePhase.checking);
    try {
      await _repository.recordCheck(_clock.now());
    } on Object {
      // No row (a StateError) or a database error: nothing is sent.
      return const UpdateCheckResult(UpdateCheckOutcome.storageFailed);
    }
    try {
      final tag = await _client.resolveLatestTag(cancellation: cancellation);
      final release = SemanticVersion.parse(
        DatasetDownloadClient.versionOfTag(tag),
      );
      final row = await _repository.state();
      final bundled = await _repository.bundled();
      if (!isUpdateAvailable(
        release: release,
        activeVersion: row?.activeVersion,
        bundledVersion: bundled.dataset.datasetVersion,
      )) {
        return const UpdateCheckResult(UpdateCheckOutcome.upToDate);
      }
      final manifest = await _client.downloadManifest(
        tag,
        cancellation: cancellation,
      );
      _repository.precheck(manifest, release: release);
      onPhase?.call(UpdatePhase.downloading);
      final files = await _client.downloadDataset(
        tag,
        manifest: manifest,
        cancellation: cancellation,
      );
      if (cancellation?.isCancelled ?? false) {
        return const UpdateCheckResult(UpdateCheckOutcome.cancelled);
      }
      onPhase?.call(UpdatePhase.verifying);
      final installed = await _repository.install(
        files,
        tag: tag,
        whenInstalled: (release) =>
            onInstalled?.call(release.loaded.dataset.datasetVersion),
      );
      return UpdateCheckResult(
        UpdateCheckOutcome.installed,
        version: installed.loaded.dataset.datasetVersion,
      );
    } on DatasetDownloadException catch (error) {
      return UpdateCheckResult(outcomeOfDownloadFailure(error));
    } on DatasetRejectedException catch (rejection) {
      return UpdateCheckResult(outcomeOfRejection(rejection));
    } on Exception {
      // Reading dataset_state or the bundled dataset, or writing the
      // download: the device's storage.
      return const UpdateCheckResult(UpdateCheckOutcome.storageFailed);
    }
  }
}

/// The outcome of a failed download. Every type maps to one outcome.
UpdateCheckOutcome outcomeOfDownloadFailure(DatasetDownloadException error) =>
    switch (error) {
      DownloadCancelledException() => UpdateCheckOutcome.cancelled,
      DownloadNetworkException() ||
      DownloadTimeoutException() ||
      DownloadStatusException() => UpdateCheckOutcome.offline,
      DownloadTooLargeException() => UpdateCheckOutcome.tooLarge,
      DisallowedHostException() ||
      DisallowedRedirectException() ||
      ReleaseTagException() => UpdateCheckOutcome.unexpectedResponse,
    };

/// Builds the download client of one check. The app has one way to build
/// an HTTP client, `createDatasetHttpClient`; tests replace this with a
/// spied one.
typedef DownloadClientFactory = DatasetDownloadClient Function();

/// The factory of the download client: nothing builds one until a check
/// runs.
@Riverpod(keepAlive: true)
DownloadClientFactory datasetDownloadClientFactory(Ref ref) =>
    () => DatasetDownloadClient(createDatasetHttpClient());

/// The update checks' state (docs/adr/0046-dataset-update-flow.md).
@immutable
final class DatasetUpdateState {
  /// Creates the state.
  const new({this.phase, this.quiet = false, this.result, this.ready});

  /// What the running check does; null when none runs.
  final UpdatePhase? phase;

  /// Whether the running or last check is the start-up one, whose outcome
  /// is only told when it brought a new dataset.
  final bool quiet;

  /// How the last check ended, until the user dismisses it.
  final UpdateCheckResult? result;

  /// The version of a dataset installed during this run of the app and not
  /// in use yet ("Later"): it becomes active at the next start.
  final SemanticVersion? ready;

  /// Whether a check runs.
  bool get isRunning => phase != null;

  @override
  bool operator ==(Object other) =>
      other is DatasetUpdateState &&
      other.phase == phase &&
      other.quiet == quiet &&
      other.result == result &&
      other.ready == ready;

  @override
  int get hashCode => Object.hash(phase, quiet, result, ready);
}

/// Runs "Check now" and the start-up check, one at a time
/// (docs/adr/0046-dataset-update-flow.md).
@Riverpod(keepAlive: true)
class DatasetUpdate extends _$DatasetUpdate {
  DownloadCancellation? _cancellation;
  Future<UpdateCheckResult?>? _running;
  Future<UpdateCheckResult?>? _startup;

  /// How many callers keep every check from running now.
  int _stops = 0;

  /// The [stop] that has not completed.
  Future<void>? _stopped;

  late WorkInFlight _work;

  /// The restores asked for that have not ended.
  final _replacements = <Future<void>>{};
  bool _startupChecked = false;
  bool _automaticRevoked = false;

  @override
  DatasetUpdateState build() {
    _work = ref.watch(workInFlightProvider);
    ref.onDispose(_work.register(stop));
    return const DatasetUpdateState();
  }

  /// "Check now": always runs when asked, whatever the switch says. Null
  /// when a check already runs, or when a restore stopped this one.
  Future<UpdateCheckResult?> checkNow() => _run(quiet: false);

  /// The start-up check: at most once per run of the app, and only when the
  /// switch reads a stored `true` and a check is due. Anything that cannot
  /// be read means no check. Null when it did not run.
  ///
  /// It holds only while the switch stays on: see [automaticChecksOff].
  Future<UpdateCheckResult?> startupCheck() async {
    if (_startupChecked) return null;
    _startupChecked = true;
    final check = _startup = _startupCheck();
    try {
      return await check;
    } finally {
      _startup = null;
    }
  }

  Future<UpdateCheckResult?> _startupCheck() async {
    try {
      final enabled = await ref
          .read(settingsRepositoryProvider)
          .read(SettingKey.datasetUpdatesEnabled);
      if (enabled.source != SettingSource.stored || !enabled.value) {
        return null;
      }
      final row = await ref.read(datasetRepositoryProvider).state();
      if (row == null) return null;
      final last = row.lastCheckAt;
      if (!isCheckDue(
        last == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(last, isUtc: true),
        ref.read(clockProvider).now(),
      )) {
        return null;
      }
    } on Object {
      return null;
    }
    // Turned off, or stopped, while the settings were read.
    if (_automaticRevoked) return null;
    return await _run(quiet: true);
  }

  /// The user turns the automatic checks off: from this call on, the
  /// start-up check sends no request, whether it is running or still reads
  /// the settings. A "Check now" goes on, as the user asked for it.
  ///
  /// Settings calls it before it stores the choice, so no request can follow
  /// the moment the switch shows off. If storing then fails, the check stays
  /// stopped: the user did not want it.
  void automaticChecksOff() {
    _automaticRevoked = true;
    if (state.isRunning && state.quiet) cancel();
  }

  /// Stops the running check, if it can still stop.
  void cancel() => _cancellation?.cancel();

  /// Stops every check and waits until nothing writes the dataset's files or
  /// its row any more. The wipe of all data (UC-14) calls it through
  /// [WorkInFlight], before it closes the database and deletes the files.
  ///
  /// - A running check, and a start-up check that still reads the settings,
  ///   send no request from this call on. One that already verifies its
  ///   download finishes first, and is not reported.
  /// - A "Use now" or a restore asked for before it completes ends first.
  /// - No check starts until it completes, and nothing at all while
  ///   [WorkInFlight.isHeld].
  ///
  /// It is safe to call at any time, also when nothing runs. A call while
  /// another one waits, waits for the same work: after the launch left the
  /// tabs the repository can no longer be read.
  Future<void> stop() =>
      _stopped ??= _stop().whenComplete(() => _stopped = null);

  Future<void> _stop() {
    DatasetRepository? repository;
    try {
      // Now: once the launch leaves the tabs it cannot be read.
      repository = ref.read(datasetRepositoryProvider);
    } on Object {
      // The launch is not ready: no check, "Use now" or restore can run.
    }
    return _withoutChecks(() async {
      do {
        await Future.wait(_replacements.toList());
        await repository?.whenIdle();
      } while (_replacements.isNotEmpty);
      // The next start chooses the dataset again, or there is none.
      if (ref.mounted) state = const DatasetUpdateState();
    });
  }

  /// Throws a [StateError] while a wipe is under way: nothing may put
  /// another dataset in use, or write its files or its row.
  void refuseWhileHeld() {
    if (_work.isHeld) throw StateError('all data is being wiped');
  }

  /// Runs [action], which replaces the dataset (a restore), once every check
  /// has ended, so that none can install a download over its result. No
  /// check starts until it completes, and [stop] waits for it.
  ///
  /// Throws a [StateError] while a wipe is under way.
  Future<T> replaceDataset<T>(Future<T> Function() action) async {
    refuseWhileHeld();
    final done = Completer<void>();
    _replacements.add(done.future);
    try {
      return await _withoutChecks(action);
    } finally {
      _replacements.remove(done.future);
      done.complete();
    }
  }

  Future<T> _withoutChecks<T>(Future<T> Function() action) async {
    _stops++;
    _automaticRevoked = true;
    cancel();
    try {
      await _startup;
      await _running;
      return await action();
    } finally {
      _stops--;
    }
  }

  /// Forgets the last outcome once it has been told.
  void dismissResult() {
    if (state.result != null) {
      state = DatasetUpdateState(
        phase: state.phase,
        quiet: state.quiet,
        ready: state.ready,
      );
    }
  }

  /// The ready dataset is in use now, or was replaced by a restore.
  void clearReady() {
    if (state.ready != null) {
      state = DatasetUpdateState(
        phase: state.phase,
        quiet: state.quiet,
        result: state.result,
      );
    }
  }

  Future<UpdateCheckResult?> _run({required bool quiet}) async {
    if (state.isRunning || _stops > 0 || _work.isHeld) return null;
    final running = _running = _check(quiet: quiet);
    try {
      return await running;
    } finally {
      if (identical(_running, running)) _running = null;
    }
  }

  Future<UpdateCheckResult?> _check({required bool quiet}) async {
    final cancellation = _cancellation = DownloadCancellation();
    final ready = state.ready;
    state = DatasetUpdateState(
      phase: UpdatePhase.checking,
      quiet: quiet,
      ready: ready,
    );
    UpdateCheckResult result;
    DatasetDownloadClient? client;
    // Settings calls automaticChecksOff itself; this also hears a switch
    // turned off in any other way, or that can no longer be read.
    final enabled = quiet
        ? ref.listen(datasetUpdatesEnabledSettingProvider, (_, next) {
            final read = next.value;
            final on =
                !next.hasError &&
                (read == null ||
                    read.source == SettingSource.stored && read.value);
            if (!on) automaticChecksOff();
          })
        : null;
    try {
      client = ref.read(datasetDownloadClientFactoryProvider)();
      result =
          await DatasetUpdater(
            client: client,
            repository: ref.read(datasetRepositoryProvider),
            clock: ref.read(clockProvider),
          ).check(
            cancellation: cancellation,
            onPhase: (phase) {
              if (ref.mounted) {
                state = DatasetUpdateState(
                  phase: phase,
                  quiet: quiet,
                  ready: state.ready,
                );
              }
            },
            // Not when the check ends: a "Use now" or a restore that waited
            // for the installation may have run by then.
            onInstalled: (version) {
              if (ref.mounted) {
                state = DatasetUpdateState(
                  phase: state.phase,
                  quiet: quiet,
                  ready: version,
                );
              }
            },
          );
    } on Object {
      // A check must never take the app down.
      result = const UpdateCheckResult(UpdateCheckOutcome.storageFailed);
    } finally {
      client?.close();
      enabled?.close();
      _cancellation = null;
    }
    if (!ref.mounted) return result;
    if (_stops > 0) {
      state = const DatasetUpdateState();
      ref.invalidate(datasetSettingsProvider);
      return null;
    }
    state = DatasetUpdateState(
      quiet: quiet,
      result: result,
      ready: state.ready,
    );
    // The last check time, and maybe the dataset, changed.
    ref.invalidate(datasetSettingsProvider);
    return result;
  }
}
