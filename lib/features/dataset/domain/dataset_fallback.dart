// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/features/dataset/domain/dataset_rejection.dart';

/// What the app tells the user when a start set the downloaded dataset aside
/// and uses the bundled one (docs/adr/0046-dataset-update-flow.md).
enum FallbackNotice {
  /// An app update brought a bundled dataset newer than the download: the
  /// expected switch, said calmly (docs/adr/0011-dataset-loading.md).
  newerBundled,

  /// The downloaded files are gone or incomplete.
  missing,

  /// The signature, the hash or the pinned keys no longer verify it.
  notVerified,

  /// This version of the app cannot read it.
  incompatible,

  /// It could not be read or checked for another reason.
  unreadable;

  /// Whether this is the normal course of an app update, not a problem.
  bool get isExpected => this == newerBundled;
}

/// The notice for [reason], the refusal `loadActive` returned. Every refusal
/// type maps to one notice, so a new type cannot be left out.
FallbackNotice fallbackNoticeOf(DatasetRejectedException reason) =>
    switch (reason) {
      // At start a download is only compared with the bundled dataset, so
      // an older one means the app update shipped a newer bundled dataset.
      DatasetDowngradeException() => FallbackNotice.newerBundled,
      StoredDatasetMissingException() => FallbackNotice.missing,
      SignatureFormatException() ||
      SignatureMismatchException() ||
      NoPinnedKeysException() ||
      TooManyPinnedKeysException() ||
      PinnedKeyRejectedException() ||
      HashMismatchException() => FallbackNotice.notVerified,
      SchemaMajorUnsupportedException() ||
      SchemaMinorTooNewException() ||
      AppTooOldException() => FallbackNotice.incompatible,
      ManifestFormatException() ||
      DatasetFormatException() ||
      SchemaViolationException() ||
      ManifestMismatchException() ||
      ReleaseTagMismatchException() ||
      StoredDatasetUnreadableException() => FallbackNotice.unreadable,
    };
