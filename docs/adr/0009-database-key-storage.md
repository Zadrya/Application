# 9. Database key storage

- Status: accepted
- Date: 2026-11-28

## Context

The spec ("Local data model", "Outside the database") keeps the 256-bit database key in the iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synced) and in the Android Keystore through flutter\_secure\_storage, and UC-01 asks for a clear message and a retry when the key cannot be written, never an unencrypted database. It does not say how the plugin is configured on Android, how the key is encoded, or what happens when a key is already stored or does not read back.

flutter\_secure\_storage 11.2.0 has three relevant behaviours:

- On Android its default ciphers are an AES key wrapped by an RSA key held in the Android Keystore (RSA/ECB/OAEPWithSHA-256AndMGF1Padding) and AES/GCM/NoPadding for the values. The older Jetpack `EncryptedSharedPreferences` backend is deprecated and no longer used.
- `AndroidOptions.resetOnError` is `true` by default: when a value cannot be decrypted, the plugin erases every stored value and carries on.
- On iOS the default accessibility is `unlocked` and `synchronizable` defaults to `false`.

## Decision

- iOS: `KeychainAccessibility.first_unlock_this_device` and `synchronizable: false`, both stated explicitly.
- Android: the default constructor `AndroidOptions(resetOnError: false)`, so the default Keystore-backed ciphers, no biometrics, and no silent reset. With a reset, a transient decryption failure would delete the key, the next start would create a new one, and the existing database would become unreadable without any message. A failure is reported instead.
- The key is 32 bytes from `Random.secure()`, stored as 64 lowercase hexadecimal characters under the item `zadrya.database_key.v1`. Hexadecimal is also the raw-key form the database takes, so the stored value needs no other conversion.
- `DatabaseKeyManager` fails closed and never replaces a key:
  - reading with no stored key raises `DatabaseKeyMissingException`, and the caller must not open or create the database;
  - creating a key when one is stored raises `DatabaseKeyExistsException`;
  - after writing, the key is read back and compared; a mismatch or a missing value raises `KeyStoreVerificationException`, and the written value is deleted (best effort) so a retry starts clean;
  - every platform failure becomes a subtype of the sealed `KeyStoreException`, which the UC-01 screen turns into a message with a retry.
- `DatabaseKey` never prints its bytes, and no error message contains key material.

## Consequences

- A Keystore or Keychain failure stops the app at a retry screen rather than losing the journal. Recovering from a key that is permanently unreadable is a wipe (UC-14), which the user chooses.
- If the read-back cleanup itself fails, a key that did not verify stays stored, and a new `createKey` refuses to overwrite it. The UC-01 initialization (Phase 2, slice 8) decides whether such a key may be reused, since only it knows whether a database already exists.
- Backup exclusion of the Android preferences file that holds the wrapped key is part of the platform settings slice (`allowBackup="false"` and `dataExtractionRules`).
