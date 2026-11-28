// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:zadrya/core/security/database_key.dart';
import 'package:zadrya/core/security/key_store.dart';

/// The [KeyStore] of the app: the iOS Keychain and the Android Keystore,
/// through flutter_secure_storage (docs/SPEC.md, "Local data model").
final class SecureStorageKeyStore implements KeyStore {
  /// Creates the store over [defaultStorage], or over the storage a test
  /// passes.
  new({this._storage = defaultStorage});

  /// The platform storage configured with [iosOptions] and [androidOptions].
  static const defaultStorage = FlutterSecureStorage(
    iOptions: iosOptions,
    aOptions: androidOptions,
  );

  /// The name of the item that holds the key, versioned so that a future key
  /// format can live next to this one during a migration.
  static const itemName = 'zadrya.database_key.v1';

  /// Keychain options: readable after the first unlock since boot, so
  /// notifications and widgets can work while the device is locked; never
  /// synced to iCloud Keychain and never restored to another device
  /// (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
  static const iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
    // Already the default, stated so a change of default cannot sync the key.
    // ignore: avoid_redundant_argument_values
    synchronizable: false,
  );

  /// Keystore options: the package's default ciphers since version 10, an AES
  /// key wrapped by an RSA key that lives in the Android Keystore
  /// (RSA/ECB/OAEPWithSHA-256AndMGF1Padding) and values encrypted with
  /// AES/GCM/NoPadding; not the deprecated Jetpack EncryptedSharedPreferences.
  ///
  /// `resetOnError` is off: by default the package erases every stored value
  /// when it cannot decrypt one, which would silently replace the key and
  /// leave the database unreadable. A failure is reported instead (fail
  /// closed, docs/SPEC.md UC-01).
  static const androidOptions = AndroidOptions(resetOnError: false);

  final FlutterSecureStorage _storage;

  @override
  Future<DatabaseKey?> read() async {
    final String? value;
    try {
      value = await _storage.read(key: itemName);
    } on Exception catch (error) {
      throw KeyStoreReadException('the platform key store failed', error);
    }
    if (value == null) return null;
    try {
      return DatabaseKey.fromHex(value);
    } on FormatException {
      // The value is not passed on: it may be most of a key.
      throw const KeyStoreReadException('the stored key is malformed');
    }
  }

  @override
  Future<void> write(DatabaseKey key) async {
    try {
      await _storage.write(key: itemName, value: key.toHex());
    } on Exception catch (error) {
      throw KeyStoreWriteException('the platform key store failed', error);
    }
  }

  @override
  Future<void> delete() async {
    try {
      await _storage.delete(key: itemName);
    } on Exception catch (error) {
      throw KeyStoreWriteException('the platform key store failed', error);
    }
  }
}
