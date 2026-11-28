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

  test('every key store exception has a readable description', () {
    const errors = <KeyStoreException>[
      KeyStoreReadException('read', 'platform'),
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

/// Reads fine until a key is written, then every read fails.
final class _FailReadAfterWrite implements KeyStore {
  final _inner = FakeKeyStore();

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
  Future<void> delete() => _inner.delete();
}
