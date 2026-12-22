// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/core/database/app_database.dart';
import 'package:zadrya/features/dataset/application/active_dataset.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';
import 'package:zadrya/features/dataset/data/dataset_repository.dart';
import 'package:zadrya/features/dataset/domain/dataset_fallback.dart';
import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/features/onboarding/data/platform_initialization_ports.dart';

export 'package:zadrya/features/dataset/domain/dataset_fallback.dart'
    show FallbackNotice;

part 'dataset_settings.g.dart';

/// Where the active dataset comes from, as the settings show it.
enum DatasetOrigin {
  /// Shipped inside the app.
  bundled,

  /// Downloaded and verified.
  downloaded,

  /// Not recorded, or recorded with a value this app does not know: never
  /// shown as one of the others.
  unknown,
}

/// What the "Substance data" section of Settings shows
/// (docs/adr/0046-dataset-update-flow.md).
@immutable
final class DatasetDetails {
  /// Creates the details.
  const new({
    required this.version,
    required this.origin,
    required this.installedAt,
    required this.lastCheckAt,
    required this.recorded,
    this.fallback,
    this.waiting = false,
  });

  /// The details of [row], the `dataset_state` row, if there is one, with
  /// the notice of [fallback], the refusal of this start, if there was one.
  ///
  /// [inUse] is the dataset the screens show. An update writes the row
  /// before its dataset is in use, so when both differ the details are those
  /// of [inUse], and [waiting] is true.
  factory of(
    DatasetStateRow? row,
    DatasetRejectedException? fallback, {
    ActiveDataset? inUse,
  }) {
    final notice = fallback == null ? null : fallbackNoticeOf(fallback);
    if (row == null) {
      return DatasetDetails(
        version: null,
        origin: DatasetOrigin.unknown,
        installedAt: null,
        lastCheckAt: null,
        recorded: false,
        fallback: notice,
      );
    }
    final lastCheck = row.lastCheckAt;
    if (inUse != null) {
      final version = '${inUse.loaded.dataset.datasetVersion}';
      if (version != row.activeVersion || inUse.source.name != row.source) {
        return DatasetDetails(
          version: version,
          origin: switch (inUse.source) {
            DatasetSource.bundled => DatasetOrigin.bundled,
            DatasetSource.downloaded => DatasetOrigin.downloaded,
          },
          installedAt: null,
          lastCheckAt: lastCheck == null ? null : _instant(lastCheck),
          recorded: true,
          fallback: notice,
          waiting: true,
        );
      }
    }
    return DatasetDetails(
      version: row.activeVersion,
      origin: switch (row.source) {
        'bundled' => DatasetOrigin.bundled,
        'downloaded' => DatasetOrigin.downloaded,
        _ => DatasetOrigin.unknown,
      },
      installedAt: _instant(row.installedAt),
      lastCheckAt: lastCheck == null ? null : _instant(lastCheck),
      recorded: true,
      fallback: notice,
    );
  }

  /// The dataset version, such as "1.0.0"; null when not recorded.
  final String? version;

  /// Where it comes from.
  final DatasetOrigin origin;

  /// When it became active, UTC; null when not recorded, or no longer
  /// (see [waiting]).
  final DateTime? installedAt;

  /// When updates were last checked, UTC; null when never (or not
  /// recorded, see [recorded]).
  final DateTime? lastCheckAt;

  /// Whether a `dataset_state` row exists. Without one, every detail is
  /// unknown, and a missing [lastCheckAt] is not "never".
  final bool recorded;

  /// Why this start set a downloaded dataset aside, if it did.
  final FallbackNotice? fallback;

  /// Whether another dataset is installed and waits for the next start, or
  /// for a confirmation: the row then describes that one, so when the
  /// dataset in use became active is no longer recorded.
  final bool waiting;

  static DateTime _instant(int milliseconds) =>
      DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);

  @override
  bool operator ==(Object other) =>
      other is DatasetDetails &&
      other.version == version &&
      other.origin == origin &&
      other.installedAt == installedAt &&
      other.lastCheckAt == lastCheckAt &&
      other.recorded == recorded &&
      other.fallback == fallback &&
      other.waiting == waiting;

  @override
  int get hashCode => Object.hash(
    version,
    origin,
    installedAt,
    lastCheckAt,
    recorded,
    fallback,
    waiting,
  );
}

/// The dataset repository the start-up used (ADR 0011, ADR 0046). Like
/// `appDatabaseProvider`, it exists only once the launch is ready, and only
/// on the platform's ports: otherwise reading it throws a [StateError].
@Riverpod(keepAlive: true)
DatasetRepository datasetRepository(Ref ref) {
  if (ref.watch(launchControllerProvider) is! LaunchReady) {
    throw StateError('the dataset is not loaded before the launch is ready');
  }
  final ports = ref.watch(initializationPortsProvider);
  final repository = ports is PlatformInitializationPorts
      ? ports.datasetRepository
      : null;
  if (repository == null) throw StateError('the dataset is not loaded');
  return repository;
}

/// Why this start set a downloaded dataset aside, if it did, as the
/// start-up recorded it. Tests override it.
@Riverpod(keepAlive: true)
DatasetRejectedException? startFallbackReason(Ref ref) {
  if (ref.watch(launchControllerProvider) is! LaunchReady) return null;
  final ports = ref.watch(initializationPortsProvider);
  return ports is PlatformInitializationPorts ? ports.fallbackReason : null;
}

/// The "Substance data" section's details, and the restore action
/// (docs/adr/0046-dataset-update-flow.md).
@Riverpod(keepAlive: true)
class DatasetSettings extends _$DatasetSettings {
  @override
  Future<DatasetDetails> build() async {
    final repository = ref.watch(datasetRepositoryProvider);
    final reason = ref.watch(_fallbackShownProvider);
    final inUse = ref.watch(chosenDatasetProvider);
    return DatasetDetails.of(await repository.state(), reason, inUse: inUse);
  }

  /// Makes the bundled dataset active again and deletes downloaded ones,
  /// then puts it in use and refreshes these details. The fallback notice
  /// is cleared only when the restore succeeded; a failure propagates.
  ///
  /// A running update check is stopped first, so it can never install a
  /// download over the dataset the user asked for.
  Future<void> restoreBundled() async {
    // These details may be rebuilt while it runs, which ends this ref.
    final container = ref.container;
    try {
      final update = container.read(datasetUpdateProvider.notifier);
      await update.replaceDataset(
        () => container
            .read(datasetRepositoryProvider)
            .restoreBundled(
              whenChosen: (active) {
                _putInUse(container, active);
                update.dismissResult();
              },
            ),
      );
    } finally {
      container
        ..invalidate(activeDatasetProvider)
        ..invalidate(datasetSettingsProvider);
    }
  }

  /// Starts using the dataset an update check installed: `loadActive`
  /// verifies the stored files again and its result becomes the dataset in
  /// use (docs/adr/0046-dataset-update-flow.md). False when the bundled
  /// dataset is in use instead: the download was set aside, and the fallback
  /// notice says why, or a restore deleted it meanwhile. A failure
  /// propagates and changes nothing.
  Future<bool> useInstalled() async {
    final container = ref.container;
    // Also builds the notifier, whose stop waits for this operation.
    container.read(datasetUpdateProvider.notifier).refuseWhileHeld();
    try {
      final active = await container
          .read(datasetRepositoryProvider)
          .loadActive(whenChosen: (active) => _putInUse(container, active));
      return active.source == DatasetSource.downloaded;
    } finally {
      container.invalidate(datasetSettingsProvider);
    }
  }

  /// Makes [active], which the row now names, the dataset in use. It runs
  /// before the repository starts another operation, so the row and what the
  /// app shows always agree, and the last operation decides both.
  static void _putInUse(ProviderContainer container, ActiveDataset active) {
    container.read(chosenDatasetProvider.notifier).inUse = active;
    container.read(_fallbackShownProvider.notifier).reason =
        active.fallbackReason;
    container.read(datasetUpdateProvider.notifier).clearReady();
  }
}

/// The fallback reason the section still shows: the start's, until a
/// restore clears it.
@Riverpod(keepAlive: true)
class _FallbackShown extends _$FallbackShown {
  @override
  DatasetRejectedException? build() => ref.watch(startFallbackReasonProvider);

  DatasetRejectedException? get reason => state;

  set reason(DatasetRejectedException? reason) => state = reason;
}
