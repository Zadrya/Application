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
  });

  /// The details of [row], the `dataset_state` row, if there is one, with
  /// the notice of [fallback], the refusal of this start, if there was one.
  factory of(DatasetStateRow? row, DatasetRejectedException? fallback) {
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

  /// When it became active, UTC; null when not recorded.
  final DateTime? installedAt;

  /// When updates were last checked, UTC; null when never (or not
  /// recorded, see [recorded]).
  final DateTime? lastCheckAt;

  /// Whether a `dataset_state` row exists. Without one, every detail is
  /// unknown, and a missing [lastCheckAt] is not "never".
  final bool recorded;

  /// Why this start set a downloaded dataset aside, if it did.
  final FallbackNotice? fallback;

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
      other.fallback == fallback;

  @override
  int get hashCode => Object.hash(
    version,
    origin,
    installedAt,
    lastCheckAt,
    recorded,
    fallback,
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
    return DatasetDetails.of(await repository.state(), reason);
  }

  /// Makes the bundled dataset active again and deletes downloaded ones,
  /// then puts it in use and refreshes these details. The fallback notice
  /// is cleared only when the restore succeeded; a failure propagates.
  Future<void> restoreBundled() async {
    try {
      final active = await ref.read(datasetRepositoryProvider).restoreBundled();
      ref.read(chosenDatasetProvider.notifier).inUse = active;
      ref.read(_fallbackShownProvider.notifier).reason = null;
      ref.read(datasetUpdateProvider.notifier).clearReady();
    } finally {
      ref
        ..invalidate(activeDatasetProvider)
        ..invalidateSelf();
    }
  }

  /// Starts using the dataset an update check installed: `loadActive`
  /// verifies the stored files again and its result becomes the dataset in
  /// use (docs/adr/0046-dataset-update-flow.md). False when it set the
  /// download aside: the bundled dataset is then in use, and the fallback
  /// notice says why. A failure propagates and changes nothing.
  Future<bool> useInstalled() async {
    try {
      final active = await ref.read(datasetRepositoryProvider).loadActive();
      ref.read(chosenDatasetProvider.notifier).inUse = active;
      ref.read(_fallbackShownProvider.notifier).reason = active.fallbackReason;
      ref.read(datasetUpdateProvider.notifier).clearReady();
      return active.fallbackReason == null;
    } finally {
      ref.invalidateSelf();
    }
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
