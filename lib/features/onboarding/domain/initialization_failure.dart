// SPDX-License-Identifier: GPL-3.0-or-later

/// What the app would need to open the journal and cannot get, when the wipe
/// of all data is the way out it offers (docs/adr/0061-unreadable-database.md).
enum JournalLoss {
  /// The key: none is stored, or the stored value is not a key.
  key,

  /// The database: the stored key does not open the file, or the file is
  /// damaged. The app cannot tell which.
  database,
}

/// Why the first-launch initialization stopped (docs/SPEC.md, UC-01;
/// docs/adr/0013-first-launch.md).
///
/// No failure replaces a valid key, deletes a database whose onboarding
/// completed, or creates an unencrypted database (ADR 0015 describes the
/// only deletions: a malformed key with no database, and a database whose
/// onboarding never completed). The UI shows a message
/// for each subtype, with a retry where [canRetry] is true.
sealed class InitializationFailure implements Exception {
  const new(this.detail);

  /// What failed, in English, for logs and tests; never shown to the user and
  /// never holding key material.
  final String detail;

  /// Whether running the initialization again may succeed. A retry is always
  /// safe: it never creates a key over an existing database and never
  /// deletes a database whose onboarding completed.
  bool get canRetry;

  /// What is lost when the journal cannot be read, or null when it may still
  /// open: only a loss offers the wipe, so a failure that is not certain is
  /// never one (ADR 0061).
  JournalLoss? get journalLoss => null;

  /// Whether the wipe of all data is a way out the screen offers, after the
  /// retry (ADR 0043, ADR 0061).
  bool get offersWipe => journalLoss != null;

  /// A stable name for logs and tests (runtime type names are not stable in
  /// release builds).
  String get kind;

  @override
  String toString() => 'InitializationFailure.$kind: $detail';
}

/// The Keychain or the Keystore could not read, write or read back the key.
final class KeyStoreUnavailable extends InitializationFailure {
  /// Creates the failure.
  const new(super.detail);

  @override
  bool get canRetry => true;

  @override
  String get kind => 'keyStoreUnavailable';
}

/// A database exists but no key is stored, and its onboarding completed (or
/// it predates the marker of ADR 0015). A new key would not open it, so none
/// is created and the database is kept (fail closed). A retry only checks
/// again.
final class KeyMissingForExistingDatabase extends InitializationFailure {
  /// Creates the failure.
  const new()
    : super('a database exists but no key is stored; nothing is created');

  @override
  bool get canRetry => true;

  @override
  JournalLoss get journalLoss => JournalLoss.key;

  @override
  String get kind => 'keyMissingForExistingDatabase';
}

/// A database exists, but the stored value is not a key (a damaged item). It
/// may be a damaged copy of the right key, so it is kept, and the database
/// too (ADR 0015). A retry only reads it again.
final class StoredKeyMalformed extends InitializationFailure {
  /// Creates the failure.
  const new() : super('the stored key is malformed; nothing is created');

  @override
  bool get canRetry => true;

  @override
  JournalLoss get journalLoss => JournalLoss.key;

  @override
  String get kind => 'storedKeyMalformed';
}

/// A private directory could not be excluded from cloud backups, so nothing
/// is written into it (ADR 0012).
final class BackupExclusionFailed extends InitializationFailure {
  /// Creates the failure.
  const new(super.detail);

  @override
  bool get canRetry => true;

  @override
  String get kind => 'backupExclusionFailed';
}

/// The stored key does not open the database, or the file is damaged: SQLite
/// said so, on opening it or on reading what the start needs (ADR 0061). The
/// file is kept. A retry reads it again.
final class DatabaseUnreadable extends InitializationFailure {
  /// Creates the failure.
  const new(super.detail);

  @override
  bool get canRetry => true;

  @override
  JournalLoss get journalLoss => JournalLoss.database;

  @override
  String get kind => 'databaseUnreadable';
}

/// The database was written by a newer version of the app. The file is kept
/// untouched; an app update opens it.
final class DatabaseFromNewerApp extends InitializationFailure {
  /// Creates the failure.
  const new(super.detail);

  @override
  bool get canRetry => false;

  @override
  String get kind => 'databaseFromNewerApp';
}

/// The dataset shipped in the app does not validate: a defect of the build,
/// which a retry cannot fix.
final class BundledDatasetInvalid extends InitializationFailure {
  /// Creates the failure.
  const new(super.detail);

  @override
  bool get canRetry => false;

  @override
  String get kind => 'bundledDatasetInvalid';
}

/// Reading or writing local storage failed in a way that may pass (a full
/// disk, a file system error, an unexpected platform error).
final class StorageFailed extends InitializationFailure {
  /// Creates the failure.
  const new(super.detail);

  @override
  bool get canRetry => true;

  @override
  String get kind => 'storageFailed';
}

/// Work in flight (an export, a dataset install) was not known to have ended
/// when a wipe reached its end, so it may still write a file and the wipe
/// stays pending; or the database did not close in time (ADR 0043). Closing
/// the app ends that work for certain; a retry helps only if it has ended
/// meanwhile.
final class WorkStillRunning extends InitializationFailure {
  /// Creates the failure.
  const new([
    super.detail = 'work in flight did not end, so it may still write a file',
  ]);

  @override
  bool get canRetry => true;

  @override
  String get kind => 'workStillRunning';
}

/// The file of the iOS widgets may exist, and the system gave no container to
/// delete it from, so the wipe stays pending (ADR 0057). Only a new process
/// can settle it: closing the app is the way on, a retry rarely is.
final class WidgetFileOutOfReach extends InitializationFailure {
  /// Creates the failure.
  const new([super.detail = 'no container for the file of the widgets']);

  @override
  bool get canRetry => true;

  @override
  String get kind => 'widgetFileOutOfReach';
}
