// SPDX-License-Identifier: GPL-3.0-or-later

/// The database could not be opened. The app never falls back to an
/// unencrypted database; the UI shows a message and, where it helps, a retry.
///
/// Messages never contain key material.
sealed class DatabaseOpenException implements Exception {
  const new(this.message, [this.cause]);

  /// What failed, in English, for logs and tests; not shown to the user.
  final String message;

  /// The underlying error, if any.
  final Object? cause;

  String get _kind;

  @override
  String toString() => '$_kind: $message${cause == null ? '' : ' ($cause)'}';
}

/// The key does not decrypt the file: a wrong key, or a file that is not a
/// Zadrya database (a plain SQLite file, another app's file, damage in the
/// first page).
final class DatabaseKeyRejectedException extends DatabaseOpenException {
  /// Creates the exception.
  const new(super.message, [super.cause]);

  @override
  String get _kind => 'DatabaseKeyRejectedException';
}

/// SQLite reports the file as damaged: it is cut short, or what it holds is
/// not what was written with this key.
final class DatabaseDamagedException extends DatabaseOpenException {
  /// Creates the exception.
  const new(super.message, [super.cause]);

  @override
  String get _kind => 'DatabaseDamagedException';
}

/// The SQLite library in use cannot encrypt, or refused a required setting.
/// Opening stops before anything is written.
final class DatabaseEngineException extends DatabaseOpenException {
  /// Creates the exception.
  const new(super.message, [super.cause]);

  @override
  String get _kind => 'DatabaseEngineException';
}

/// The file was written by a newer version of the app, whose schema this
/// version does not know. It is left untouched.
final class DatabaseTooNewException extends DatabaseOpenException {
  /// Creates the exception for a file at schema [fileVersion] opened by an
  /// app that knows up to [supportedVersion].
  new(int fileVersion, int supportedVersion)
    : super(
        'the database is at schema version $fileVersion, '
        'this app supports up to $supportedVersion',
      );

  @override
  String get _kind => 'DatabaseTooNewException';
}
