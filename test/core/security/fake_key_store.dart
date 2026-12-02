// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/key_store.dart';

/// How a [FakeKeyStore] misbehaves.
enum FakeKeyStoreFault {
  /// Works like a real store.
  none,

  /// Every write throws [KeyStoreWriteException], as when the Keychain or the
  /// Keystore refuses the item.
  failWrite,

  /// Every read throws [KeyStoreReadException].
  failRead,

  /// Writes succeed but the store keeps another key, so a read after a write
  /// returns a different value.
  readBackMismatch,

  /// Writes report success but store nothing.
  dropWrite,

  /// Writes keep the key, then throw [KeyStoreWriteException], as a store
  /// that fails after persisting the item does.
  storeThenFailWrite,

  /// Every delete throws [KeyStoreWriteException]; writes work.
  failDelete,
}

/// An in-memory [KeyStore] for tests, with injectable faults.
final class FakeKeyStore implements KeyStore {
  /// Creates a store holding [_key], misbehaving as [fault] says.
  new({this._key, this.fault = FakeKeyStoreFault.none});

  /// The fault to inject; can change between calls.
  FakeKeyStoreFault fault;

  DatabaseKey? _key;

  /// Whether the store holds a value that is not a key, as a corrupted item
  /// would: [read] then throws [StoredKeyMalformedException]. A write or a
  /// delete replaces the value.
  bool malformed = false;

  /// The stored key, read without going through [read] or its faults.
  DatabaseKey? get storedKey => _key;

  /// How many times [write] was called.
  int writes = 0;

  /// How many times [delete] was called.
  int deletes = 0;

  @override
  Future<DatabaseKey?> read() async {
    if (fault == FakeKeyStoreFault.failRead) {
      throw const KeyStoreReadException('injected read failure');
    }
    if (malformed) throw const StoredKeyMalformedException();
    return _key;
  }

  @override
  Future<void> write(DatabaseKey key) async {
    writes++;
    if (fault != FakeKeyStoreFault.failWrite) malformed = false;
    switch (fault) {
      case FakeKeyStoreFault.failWrite:
        throw const KeyStoreWriteException('injected write failure');
      case FakeKeyStoreFault.readBackMismatch:
        final flipped = key.bytes..[0] ^= 0xff;
        _key = DatabaseKey(flipped);
      case FakeKeyStoreFault.dropWrite:
        break;
      case FakeKeyStoreFault.storeThenFailWrite:
        _key = key;
        throw const KeyStoreWriteException('injected failure after storing');
      case FakeKeyStoreFault.none:
      case FakeKeyStoreFault.failRead:
      case FakeKeyStoreFault.failDelete:
        _key = key;
    }
  }

  @override
  Future<void> delete() async {
    deletes++;
    if (fault == FakeKeyStoreFault.failDelete) {
      throw const KeyStoreWriteException('injected delete failure');
    }
    malformed = false;
    _key = null;
  }
}
