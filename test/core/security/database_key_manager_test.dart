// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/database_key_manager.dart';
import 'package:zadrya/core/security/key_store.dart';

import 'fake_key_store.dart';

void main() {
  group('DatabaseKeyManager.readKey', () {
    test('returns the stored key', () async {
      final key = DatabaseKey.generate();
      final manager = DatabaseKeyManager(FakeKeyStore(key: key));
      expect(await manager.readKey(), key);
    });

    test('fails closed when no key is stored', () async {
      final store = FakeKeyStore();
      final manager = DatabaseKeyManager(store);
      await expectLater(
        manager.readKey(),
        throwsA(isA<DatabaseKeyMissingException>()),
      );
      expect(store.writes, 0, reason: 'reading never creates a key');
    });

    test('reports a failing store as a read error', () async {
      final manager = DatabaseKeyManager(
        FakeKeyStore(fault: FakeKeyStoreFault.failRead),
      );
      await expectLater(
        manager.readKey(),
        throwsA(isA<KeyStoreReadException>()),
      );
    });
  });

  group('DatabaseKeyManager.createKey', () {
    test('stores a new 256-bit key and returns it', () async {
      final store = FakeKeyStore();
      final key = await DatabaseKeyManager(store).createKey();
      expect(key.bytes, hasLength(32));
      expect(store.storedKey, key);
      expect(store.writes, 1);
    });

    test('creates a different key each time', () async {
      final first = await DatabaseKeyManager(FakeKeyStore()).createKey();
      final second = await DatabaseKeyManager(FakeKeyStore()).createKey();
      expect(first, isNot(second));
    });

    test('reports a missing secure random source as a write error', () async {
      final store = FakeKeyStore();
      await expectLater(
        DatabaseKeyManager(store, random: _NoSecureRandom()).createKey(),
        throwsA(isA<KeyStoreWriteException>()),
      );
      expect(store.writes, 0);
    });

    test('never replaces a stored key', () async {
      final existing = DatabaseKey.generate();
      final store = FakeKeyStore(key: existing);
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(isA<DatabaseKeyExistsException>()),
      );
      expect(store.storedKey, existing);
      expect(store.writes, 0);
    });

    test('raises a typed error when the write fails', () async {
      final store = FakeKeyStore(fault: FakeKeyStoreFault.failWrite);
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(isA<KeyStoreWriteException>()),
      );
      expect(store.storedKey, isNull);
    });

    test('a retry after a failed write succeeds', () async {
      final store = FakeKeyStore(fault: FakeKeyStoreFault.failWrite);
      final manager = DatabaseKeyManager(store);
      await expectLater(manager.createKey(), throwsA(isA<KeyStoreException>()));
      store.fault = FakeKeyStoreFault.none;
      final key = await manager.createKey();
      expect(store.storedKey, key);
    });

    test('removes a key the store kept before failing the write', () async {
      final store = FakeKeyStore(fault: FakeKeyStoreFault.storeThenFailWrite);
      final manager = DatabaseKeyManager(store);
      await expectLater(
        manager.createKey(),
        throwsA(isA<KeyStoreWriteException>()),
      );
      expect(store.storedKey, isNull, reason: 'the unverified key is removed');
      expect(store.deletes, 1);

      store.fault = FakeKeyStoreFault.none;
      final key = await manager.createKey();
      expect(store.storedKey, key);
    });

    test('rejects and removes a key that reads back different', () async {
      final store = FakeKeyStore(fault: FakeKeyStoreFault.readBackMismatch);
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(
          isA<KeyStoreVerificationException>().having(
            (e) => e.message,
            'message',
            contains('differs'),
          ),
        ),
      );
      expect(store.storedKey, isNull, reason: 'a retry starts clean');
      expect(store.deletes, 1);
    });

    test('rejects a key that is missing right after the write', () async {
      final store = FakeKeyStore(fault: FakeKeyStoreFault.dropWrite);
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(
          isA<KeyStoreVerificationException>().having(
            (e) => e.message,
            'message',
            contains('missing'),
          ),
        ),
      );
    });

    test('reports the mismatch even when the cleanup fails', () async {
      final store = _MismatchThenFailDelete();
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(isA<KeyStoreVerificationException>()),
      );
      expect(store.deletes, 1);
      // The unverified key is still stored, so a retry refuses to replace it
      // (UC-01 decides whether it may be reused, ADR 0009).
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(isA<DatabaseKeyExistsException>()),
      );
    });

    test('reports a failed read-back even when the cleanup fails', () async {
      final store = _FailReadAfterWrite(failDelete: true);
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(
          isA<KeyStoreVerificationException>().having(
            (e) => e.message,
            'message',
            contains('could not be read back'),
          ),
        ),
      );
      expect(store.deletes, 1);
      expect(store.storedKey, isNotNull, reason: 'the cleanup failed');
    });

    test('rejects a key that cannot be read back', () async {
      final store = _FailReadAfterWrite();
      await expectLater(
        DatabaseKeyManager(store).createKey(),
        throwsA(
          isA<KeyStoreVerificationException>().having(
            (e) => e.message,
            'message',
            contains('could not be read back'),
          ),
        ),
      );
      expect(store.storedKey, isNull);
    });

    test('error messages never contain key material', () async {
      final store = FakeKeyStore(fault: FakeKeyStoreFault.readBackMismatch);
      try {
        await DatabaseKeyManager(store).createKey();
        fail('createKey should have thrown');
      } on KeyStoreException catch (error) {
        expect(error.toString(), isNot(matches(RegExp('[0-9a-f]{16}'))));
      }
    });
  });

  group('DatabaseKeyManager.discardMalformedKey', () {
    test('deletes a stored value that is not a key', () async {
      final store = FakeKeyStore()..malformed = true;
      final manager = DatabaseKeyManager(store);

      await manager.discardMalformedKey();

      expect(store.deletes, 1);
      await expectLater(
        manager.readKey(),
        throwsA(isA<DatabaseKeyMissingException>()),
      );
    });

    test('never deletes a valid key', () async {
      final key = DatabaseKey.generate();
      final store = FakeKeyStore(key: key);

      await expectLater(
        DatabaseKeyManager(store).discardMalformedKey(),
        throwsA(isA<DatabaseKeyExistsException>()),
      );
      expect(store.storedKey, key);
      expect(store.deletes, 0);
    });

    test('does nothing when no key is stored', () async {
      final store = FakeKeyStore();

      await DatabaseKeyManager(store).discardMalformedKey();

      expect(store.deletes, 0);
    });

    test('never deletes when the store cannot be read', () async {
      final store = FakeKeyStore(
        key: DatabaseKey.generate(),
        fault: FakeKeyStoreFault.failRead,
      );

      await expectLater(
        DatabaseKeyManager(store).discardMalformedKey(),
        throwsA(
          isA<KeyStoreReadException>().having(
            (e) => e,
            'type',
            isNot(isA<StoredKeyMalformedException>()),
          ),
        ),
      );
      expect(store.deletes, 0);
    });

    test('reports a failed delete as a write error', () async {
      await expectLater(
        DatabaseKeyManager(_MalformedFailDelete()).discardMalformedKey(),
        throwsA(isA<KeyStoreWriteException>()),
      );
    });
  });

  group('DatabaseKeyManager.destroyKey', () {
    test('deletes a valid key, a malformed value, or nothing', () async {
      final valid = FakeKeyStore(key: DatabaseKey.generate());
      final malformed = FakeKeyStore()..malformed = true;
      final empty = FakeKeyStore();

      for (final store in [valid, malformed, empty]) {
        await DatabaseKeyManager(store).destroyKey();
        expect(store.storedKey, isNull);
        expect(store.malformed, isFalse);
        expect(store.deletes, 1);
      }
    });

    test('reports a failed delete and keeps the key', () async {
      final key = DatabaseKey.generate();
      final store = FakeKeyStore(key: key, fault: FakeKeyStoreFault.failDelete);

      await expectLater(
        DatabaseKeyManager(store).destroyKey(),
        throwsA(isA<KeyStoreWriteException>()),
      );
      expect(store.storedKey, key);
    });
  });

  test('every key store exception has a readable description', () {
    const errors = <KeyStoreException>[
      KeyStoreReadException('read', 'platform'),
      StoredKeyMalformedException(),
      KeyStoreWriteException('write'),
      KeyStoreVerificationException('verify'),
      DatabaseKeyMissingException(),
      DatabaseKeyExistsException(),
    ];
    for (final error in errors) {
      expect(error.toString(), startsWith('${error.runtimeType}: '));
    }
    expect(errors.first.toString(), endsWith('(platform)'));
  });
}

/// Behaves like Random.secure() on a platform without a secure source.
final class _NoSecureRandom implements Random {
  @override
  int nextInt(int max) => throw UnsupportedError('no secure random source');

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

/// Holds a malformed value and cannot delete it.
final class _MalformedFailDelete implements KeyStore {
  @override
  Future<DatabaseKey?> read() async =>
      throw const StoredKeyMalformedException();

  @override
  Future<void> write(DatabaseKey key) async {}

  @override
  Future<void> delete() async =>
      throw const KeyStoreWriteException('injected delete failure');
}

/// Writes a different key, then fails to delete it.
final class _MismatchThenFailDelete implements KeyStore {
  final _inner = FakeKeyStore(fault: FakeKeyStoreFault.readBackMismatch);
  int deletes = 0;

  @override
  Future<DatabaseKey?> read() => _inner.read();

  @override
  Future<void> write(DatabaseKey key) => _inner.write(key);

  @override
  Future<void> delete() async {
    deletes++;
    throw const KeyStoreWriteException('injected delete failure');
  }
}

/// Reads fine until a key is written, then every read fails; deletes fail
/// too when [failDelete] is set.
final class _FailReadAfterWrite implements KeyStore {
  new({this.failDelete = false});

  final bool failDelete;
  final _inner = FakeKeyStore();
  int deletes = 0;

  DatabaseKey? get storedKey => _inner.storedKey;

  @override
  Future<DatabaseKey?> read() async {
    if (_inner.storedKey != null) {
      throw const KeyStoreReadException('injected read failure');
    }
    return null;
  }

  @override
  Future<void> write(DatabaseKey key) => _inner.write(key);

  @override
  Future<void> delete() async {
    deletes++;
    if (failDelete) {
      throw const KeyStoreWriteException('injected delete failure');
    }
    await _inner.delete();
  }
}
