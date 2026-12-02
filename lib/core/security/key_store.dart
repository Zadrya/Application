// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/core/security/database_key.dart';

/// Where the database key lives: the Keychain on iOS and the Keystore on
/// Android in the app, a fake in tests.
///
/// Implementations wrap every platform failure in a [KeyStoreException], so
/// callers handle one error type.
abstract interface class KeyStore {
  /// Returns the stored key, or null when none has been stored.
  ///
  /// Throws [KeyStoreReadException] when the platform store fails, and its
  /// subtype [StoredKeyMalformedException] when the stored value is not a
  /// valid key.
  Future<DatabaseKey?> read();

  /// Stores [key], replacing any stored key.
  ///
  /// Throws [KeyStoreWriteException] when the platform store fails.
  Future<void> write(DatabaseKey key);

  /// Removes the stored key, if any.
  ///
  /// Throws [KeyStoreWriteException] when the platform store fails.
  Future<void> delete();
}

/// A failure of the key store. The UI turns each subtype into a clear message
/// with a retry (docs/SPEC.md, UC-01), and none of them ever leads to an
/// unencrypted database.
///
/// Messages never contain key material.
sealed class KeyStoreException implements Exception {
  const new(this.message, [this.cause]);

  /// What failed, in English, for logs and tests; not shown to the user.
  final String message;

  /// The underlying platform error, if any.
  final Object? cause;

  /// The exception's class name, spelled out because runtime type names are
  /// not stable in release builds.
  String get _kind;

  @override
  String toString() => '$_kind: $message${cause == null ? '' : ' ($cause)'}';
}

/// The platform store could not be read, or held a value that is not a key
/// ([StoredKeyMalformedException]).
base class KeyStoreReadException extends KeyStoreException {
  /// Creates the exception.
  const new(super.message, [super.cause]);

  @override
  String get _kind => 'KeyStoreReadException';
}

/// The platform store was read, but the stored value is not a key (a
/// corrupted item). The value is never part of the message: it may be most
/// of a key.
final class StoredKeyMalformedException extends KeyStoreReadException {
  /// Creates the exception.
  const new() : super('the stored key is malformed');

  @override
  String get _kind => 'StoredKeyMalformedException';
}

/// The platform store could not write or delete the key.
final class KeyStoreWriteException extends KeyStoreException {
  /// Creates the exception.
  const new(super.message, [super.cause]);

  @override
  String get _kind => 'KeyStoreWriteException';
}

/// A key was written but reading it back returned nothing or another key.
final class KeyStoreVerificationException extends KeyStoreException {
  /// Creates the exception.
  const new(super.message);

  @override
  String get _kind => 'KeyStoreVerificationException';
}

/// There is no stored key, so the database cannot be opened (fail closed).
final class DatabaseKeyMissingException extends KeyStoreException {
  /// Creates the exception.
  const new() : super('no database key is stored, the database stays closed');

  @override
  String get _kind => 'DatabaseKeyMissingException';
}

/// A key is already stored, and replacing it would make the database
/// unreadable.
final class DatabaseKeyExistsException extends KeyStoreException {
  /// Creates the exception.
  const new() : super('a database key is already stored and is never replaced');

  @override
  String get _kind => 'DatabaseKeyExistsException';
}
