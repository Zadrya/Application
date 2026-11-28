# 9. Database key storage

- Status: accepted
- Date: 2026-11-28

## Context

The spec ("Local data model", "Outside the database") keeps the 256-bit database key in the iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synced) and in the Android Keystore through flutter\_secure\_storage, and UC-01 asks for a clear message and a retry when the key cannot be written, never an unencrypted database. It does not say how the plugin is configured on Android, how the key is encoded, or what happens when a key is already stored or does not read back.

flutter\_secure\_storage 11.2.0 has these relevant behaviours:

- On Android its default ciphers are an AES key wrapped by an RSA key held in the Android Keystore (RSA/ECB/OAEPWithSHA-256AndMGF1Padding) and AES/GCM/NoPadding for the values. The older Jetpack `EncryptedSharedPreferences` backend is deprecated and no longer used.
- `AndroidOptions.resetOnError` is `true` by default: when a value cannot be decrypted, the plugin erases every stored value and carries on.
- On iOS the default accessibility is `unlocked` and `synchronizable` defaults to `false`.
- On Android a write is saved with `SharedPreferences.Editor.apply()`, which updates the in-memory copy at once and writes the file asynchronously.
- Its Android `build.gradle` still declares `com.google.crypto.tink:tink-android:1.23.0`, although its sources no longer use it (it was the backend of the deprecated EncryptedSharedPreferences). Tink therefore ships in the APK and brings `com.google.code.gson:gson` 2.13.2, `com.google.code.findbugs:jsr305` 3.0.2, `com.google.errorprone:error_prone_annotations` 2.41.0 and `androidx.annotation:annotation-jvm` 1.8.2 (already in the app through the Flutter embedding). All five are Apache-2.0, as their POMs declare. The classes of tink-android and gson, read from the Gradle cache, reference no `java.net` socket or URL class and no `javax.net.ssl` class, and contain no analytics or telemetry; the other three are annotations only. The release build's code shrinking can drop the unused classes, but the dependency itself stays.
- On iOS the Keychain item survives an uninstall of the app; the app's files, including the database, do not.

## Decision

- iOS: `KeychainAccessibility.first_unlock_this_device` and `synchronizable: false`, both stated explicitly.
- Android: the default constructor `AndroidOptions(resetOnError: false)`, so the default Keystore-backed ciphers, no biometrics, and no silent reset. With a reset, a transient decryption failure would delete the key, the next start would create a new one, and the existing database would become unreadable without any message. A failure is reported instead.
- The key is 32 bytes from `Random.secure()`, stored as 64 lowercase hexadecimal characters under the item `zadrya.database_key.v1`. Hexadecimal is also the raw-key form the database takes, so the stored value needs no other conversion.
- `DatabaseKeyManager` fails closed and never replaces a key:
  - reading with no stored key raises `DatabaseKeyMissingException`, and the caller must not open or create the database;
  - creating a key when one is stored raises `DatabaseKeyExistsException`;
  - when the write fails, whatever the store may have kept is deleted (best effort) before the error is raised, so a retry starts clean;
  - after writing, the key is read back and compared; a mismatch or a missing value raises `KeyStoreVerificationException`, and the written value is deleted (best effort) so a retry starts clean;
  - every platform failure becomes a subtype of the sealed `KeyStoreException`, which the UC-01 screen turns into a message with a retry.
- `DatabaseKey` never prints its bytes, and no error message contains key material. Its `hashCode` is a constant rather than a function of the bytes, so the secret never feeds a hash table or a log of hash values; keys are never kept in large hashed collections, so the collisions cost nothing.

## Consequences

- A Keystore or Keychain failure stops the app at a retry screen rather than losing the journal. Recovering from a key that is permanently unreadable is a wipe (UC-14), which the user chooses.
- If the cleanup after a failed write or read-back itself fails, a key that did not verify stays stored, and a new `createKey` refuses to overwrite it (`DatabaseKeyExistsException`). The UC-01 initialization (Phase 2, slice 8) decides whether such a key may be reused, since only it knows whether a database already exists.
- On Android the read-back proves that the Keystore can encrypt and decrypt the key and that the plugin holds the value, not that the value reached disk: `apply()` writes asynchronously, and a process killed in that window loses the write. Slice 8 must account for it: its idempotent initialization has to handle a start where the database file exists but the key is missing, because the process died right after first launch.
- iOS reinstall: the Keychain item outlives an uninstall, so on a fresh install there is a stored key but no database, and `createKey` throws `DatabaseKeyExistsException`. Slice 8 must then reuse the stored key (read it with `readKey`) when no database exists, rather than fail. From a privacy view the key left behind after an uninstall is harmless: it only decrypts the database, which the uninstall deletes, and it is `ThisDeviceOnly`, so it is never in a backup or on another device. UC-14 deletes it explicitly.
- Tink and its four dependencies ship in the Android app until flutter\_secure\_storage drops them. They are covered by the license review of the release (Phase 7, `NOTICE`), and a plugin upgrade that removes them should be taken.
- Android CI is slower: jni, which path\_provider\_android brings in, builds a native library with CMake in its Android Gradle build (`ndkVersion = flutter.ndkVersion`), so every Android CI job downloads NDK r28c and CMake 3.22.1, about 1.5 minutes per job. objective\_c's native build hook targets only iOS and macOS.
- Backup exclusion of the Android preferences file that holds the wrapped key is part of the platform settings slice (`allowBackup="false"` and `dataExtractionRules`).
