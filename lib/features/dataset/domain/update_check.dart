// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';
import 'package:zadrya/features/dataset/domain/semantic_version.dart';

/// How a dataset update check ended, as the user is told
/// (docs/adr/0046-dataset-update-flow.md). No outcome changes the journal.
enum UpdateCheckOutcome {
  /// The newest release is already in use, or is older.
  upToDate,

  /// A newer release was downloaded, verified and installed: it becomes
  /// active on confirmation or at the next start.
  installed,

  /// No connection, a timeout, or GitHub answered with an error.
  offline,

  /// The release did not verify: signature, hash, schema or consistency.
  notVerified,

  /// This version of the app cannot use the release.
  incompatible,

  /// A file of the release is larger than its cap.
  tooLarge,

  /// GitHub answered in a way the app never accepts (another host, an
  /// unexpected redirect, a tag that is not a dataset release).
  unexpectedResponse,

  /// The check or the download could not be recorded or stored on the
  /// device.
  storageFailed,

  /// The user cancelled the check.
  cancelled;

  /// Whether a new dataset is ready to use: the only outcome that asks for
  /// a confirmation.
  bool get isNewDataset => this == installed;
}

/// Whether the release whose tag names [release] is worth downloading: it
/// is newer than [activeVersion], the version recorded in `dataset_state`,
/// or than [bundledVersion] when that is missing or not a version, as
/// `DatasetRepository.install` compares.
bool isUpdateAvailable({
  required SemanticVersion release,
  required String? activeVersion,
  required SemanticVersion bundledVersion,
}) {
  final active = activeVersion == null
      ? null
      : SemanticVersion.tryParse(activeVersion);
  return release > (active ?? bundledVersion) && release > bundledVersion;
}

/// The outcome for [reason], a refusal while checking, installing or
/// activating a release. Every refusal type maps to one outcome, so a new
/// type cannot be left out.
UpdateCheckOutcome outcomeOfRejection(DatasetRejectedException reason) =>
    switch (reason) {
      SignatureFormatException() ||
      SignatureMismatchException() ||
      NoPinnedKeysException() ||
      TooManyPinnedKeysException() ||
      PinnedKeyRejectedException() ||
      HashMismatchException() ||
      ManifestFormatException() ||
      DatasetFormatException() ||
      SchemaViolationException() ||
      ManifestMismatchException() ||
      ReleaseTagMismatchException() ||
      // Only a tag newer than the active dataset is downloaded, so an older
      // signed dataset contradicts its tag.
      DatasetDowngradeException() => UpdateCheckOutcome.notVerified,
      SchemaMajorUnsupportedException() ||
      SchemaMinorTooNewException() ||
      AppTooOldException() => UpdateCheckOutcome.incompatible,
      StoredDatasetMissingException() ||
      StoredDatasetUnreadableException() => UpdateCheckOutcome.storageFailed,
    };
