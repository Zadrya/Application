// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/key_store.dart';
import 'package:zadrya/core/security/secure_storage_key_store.dart';

/// A storage whose every call fails, as a locked or broken Keychain does.
final class _FailingStorage extends FlutterSecureStorage {
  const new();

  static final _failure = PlatformException(
    code: 'errSecInteractionNotAllowed',
  );

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => throw _failure;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => throw _failure;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => throw _failure;
}

void main() {
  late Map<String, String> data;

  setUp(() {
    data = <String, String>{};
    FlutterSecureStorage.setMockInitialValues(data);
  });

  group('options', () {
    test('the default storage uses the configured options', () {
      expect(
        SecureStorageKeyStore.defaultStorage.iOptions,
        same(SecureStorageKeyStore.iosOptions),
      );
      expect(
        SecureStorageKeyStore.defaultStorage.aOptions,
        same(SecureStorageKeyStore.androidOptions),
      );
    });

    test('iOS: after first unlock, this device only, never synchronized', () {
      final map = SecureStorageKeyStore.iosOptions.toMap();
      expect(map['accessibility'], 'first_unlock_this_device');
      expect(map['synchronizable'], 'false');
    });

    test('Android: default Keystore ciphers, no reset on error', () {
      final map = SecureStorageKeyStore.androidOptions.toMap();
      expect(map['resetOnError'], 'false');
      expect(
        map['keyCipherAlgorithm'],
        'RSA_ECB_OAEPwithSHA_256andMGF1Padding',
      );
      expect(map['storageCipherAlgorithm'], 'AES_GCM_NoPadding');
      expect(map['enforceBiometrics'], 'false');
    });
  });

  group('SecureStorageKeyStore', () {
    test('returns null when nothing is stored', () async {
      expect(await SecureStorageKeyStore().read(), isNull);
    });

    test('writes, reads back and deletes the key', () async {
      final store = SecureStorageKeyStore();
      final key = DatabaseKey.generate();
      await store.write(key);
      expect(data[SecureStorageKeyStore.itemName], key.toHex());
      expect(await store.read(), key);
      await store.delete();
      expect(data, isEmpty);
      expect(await store.read(), isNull);
    });

    test('wraps a platform read failure in a typed error', () async {
      await expectLater(
        SecureStorageKeyStore(storage: const _FailingStorage()).read(),
        throwsA(
          isA<KeyStoreReadException>().having(
            (e) => e.cause,
            'cause',
            isA<PlatformException>(),
          ),
        ),
      );
    });

    test('wraps a platform write failure in a typed error', () async {
      await expectLater(
        SecureStorageKeyStore(storage: const _FailingStorage())
            .write(DatabaseKey.generate()),
        throwsA(isA<KeyStoreWriteException>()),
      );
    });

    test('wraps a platform delete failure in a typed error', () async {
      await expectLater(
        SecureStorageKeyStore(storage: const _FailingStorage()).delete(),
        throwsA(isA<KeyStoreWriteException>()),
      );
    });

    test('rejects a malformed stored value without echoing it', () async {
      data[SecureStorageKeyStore.itemName] = 'ab' * 20;
      await expectLater(
        SecureStorageKeyStore().read(),
        throwsA(
          isA<StoredKeyMalformedException>().having(
            (e) => e.toString(),
            'description',
            isNot(contains('abab')),
          ),
        ),
      );
      expect(data, isNotEmpty, reason: 'a bad value is never erased');
    });
  });
}
