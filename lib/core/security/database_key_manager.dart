// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/key_store.dart';

/// Creates and reads the database key, and fails closed: without a stored key
/// there is no database (docs/SPEC.md, "Non-functional requirements",
/// Security).
///
/// Every failure is a [KeyStoreException].
final class DatabaseKeyManager {
  /// Creates a manager over a key store. The random generator is for tests
  /// only; the app uses the platform's secure generator.
  new(this._store, {this._random});

  final KeyStore _store;
  final Random? _random;

  /// Returns the stored key.
  ///
  /// Throws [DatabaseKeyMissingException] when none is stored: the caller
  /// must not open or create the database then.
  Future<DatabaseKey> readKey() async {
    final key = await _store.read();
    if (key == null) throw const DatabaseKeyMissingException();
    return key;
  }

  /// Generates a new key, stores it and checks that it reads back unchanged.
  ///
  /// The read-back proves that the platform store can encrypt and decrypt
  /// the key and holds the value. It does not prove the value reached disk:
  /// on Android the plugin saves with `SharedPreferences.Editor.apply()`,
  /// which writes asynchronously, so the value read back may still be only in
  /// memory (docs/adr/0009-database-key-storage.md).
  ///
  /// Refuses with [DatabaseKeyExistsException] when a key is already stored,
  /// because replacing it would make an existing database unreadable.
  /// Throws [KeyStoreWriteException] when the store cannot write, and
  /// [KeyStoreVerificationException] when the key does not read back. In both
  /// cases whatever the store may have kept is deleted, best effort, so a
  /// retry starts clean; if that cleanup also fails, a retry raises
  /// [DatabaseKeyExistsException].
  Future<DatabaseKey> createKey() async {
    if (await _store.read() != null) {
      throw const DatabaseKeyExistsException();
    }
    final DatabaseKey key;
    try {
      key = DatabaseKey.generate(_random);
    }
    // Random.secure() reports a missing secure source with an Error, not an
    // Exception, and it must still become a typed key store failure.
    // ignore: avoid_catching_errors
    on UnsupportedError catch (error) {
      throw KeyStoreWriteException('no secure random source', error);
    }
    try {
      await _store.write(key);
    } on KeyStoreWriteException {
      // A store can fail after keeping the value; remove it so a retry does
      // not find a key that was never verified.
      await _deleteQuietly();
      rethrow;
    }

    final DatabaseKey? readBack;
    try {
      readBack = await _store.read();
    } on KeyStoreReadException catch (error) {
      await _deleteQuietly();
      throw KeyStoreVerificationException(
        'the key could not be read back after writing it: ${error.message}',
      );
    }
    if (readBack != key) {
      await _deleteQuietly();
      throw KeyStoreVerificationException(
        readBack == null
            ? 'the key was missing right after writing it'
            : 'the key read back differs from the key written',
      );
    }
    return key;
  }

  /// Deletes the stored value when it is not a valid key (a corrupted item),
  /// so that [createKey] can store a new one. Does nothing when no key is
  /// stored.
  ///
  /// Only for a device that holds no database: a malformed value cannot
  /// open anything, but deleting it is irreversible, so the caller must have
  /// checked that no database exists (docs/adr/0015-onboarding-recovery.md).
  ///
  /// Refuses with [DatabaseKeyExistsException] when the stored value is a
  /// valid key, which is never deleted here. Any other read failure is
  /// rethrown and nothing is deleted, since the value may be a valid key the
  /// store cannot reach right now. Throws [KeyStoreWriteException] when the
  /// delete fails.
  Future<void> discardMalformedKey() async {
    final DatabaseKey? key;
    try {
      key = await _store.read();
    } on StoredKeyMalformedException {
      await _store.delete();
      return;
    }
    if (key != null) throw const DatabaseKeyExistsException();
  }

  /// Deletes the stored key, whatever the store holds: a valid key, a
  /// malformed value, or nothing. Irreversible: it makes the database
  /// unreadable for good.
  ///
  /// Only for the wipe of UC-14, after it has recorded that it is under way
  /// (docs/adr/0043-wiping-all-data.md). Throws [KeyStoreWriteException]
  /// when the delete fails; the key may or may not be gone then, so the
  /// caller reads the store back.
  Future<void> destroyKey() => _store.delete();

  Future<void> _deleteQuietly() async {
    try {
      await _store.delete();
    } on KeyStoreException {
      // The original error is the one to report.
    }
  }
}
