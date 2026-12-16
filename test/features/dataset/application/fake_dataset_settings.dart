// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:zadrya/features/dataset/application/dataset_settings.dart';
import 'package:zadrya/features/dataset/application/dataset_update.dart';

/// The details of a fresh install: the bundled dataset 1.0.0, never
/// checked.
final bundledDetails = DatasetDetails(
  version: '1.0.0',
  origin: DatasetOrigin.bundled,
  installedAt: DateTime.utc(2026, 11, 2, 8),
  lastCheckAt: null,
  recorded: true,
);

/// The bundled dataset in use while a download waits for the next start.
final waitingDetails = DatasetDetails(
  version: '1.0.0',
  origin: DatasetOrigin.bundled,
  installedAt: null,
  lastCheckAt: DateTime.utc(2026, 12, 12, 9),
  recorded: true,
  waiting: true,
);

/// What a [FakeDatasetSettings] shows and does; it outlives the notifier,
/// which Riverpod may create again on a rebuild.
final class FakeDatasetState {
  /// Creates the state.
  new([DatasetDetails? details]) : details = details ?? bundledDetails;

  /// The details the section reads.
  DatasetDetails details;

  /// Whether reading the details fails.
  bool failRead = false;

  /// Whether a restore fails.
  bool failRestore = false;

  /// How many restores ran.
  int restores = 0;

  /// How a "Use now" ends: in use, set aside (false) or failed (null).
  bool? useResult = true;

  /// How many times "Use now" ran.
  int uses = 0;

  /// The override of `datasetSettingsProvider` over this state.
  Override get override =>
      datasetSettingsProvider.overrideWith(() => FakeDatasetSettings(this));
}

/// The section's controller without a repository: tests set what it
/// reads, and a restore records itself and shows the bundled dataset.
class FakeDatasetSettings extends DatasetSettings {
  /// Creates the fake over [state].
  new(this.fake);

  /// What it shows and does.
  final FakeDatasetState fake;

  @override
  Future<DatasetDetails> build() async {
    if (fake.failRead) throw StateError('the details could not be read');
    return fake.details;
  }

  @override
  Future<void> restoreBundled() async {
    fake.restores++;
    if (fake.failRestore) {
      throw StateError('the bundled dataset could not be restored');
    }
    fake.details = bundledDetails;
    ref.invalidateSelf();
  }

  @override
  Future<bool> useInstalled() async {
    fake.uses++;
    final result = fake.useResult;
    if (result == null) throw StateError('the dataset could not be loaded');
    ref.read(datasetUpdateProvider.notifier).clearReady();
    return result;
  }
}
