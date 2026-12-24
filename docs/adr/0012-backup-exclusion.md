# 12. Backup exclusion

- Status: accepted (decided on 2026-11-28 by delegation from the owner)
- Date: 2026-11-28

## Context

The spec ("Non-functional requirements", Privacy; "Local data model") excludes the database and the key from iCloud Backup and Android Auto Backup: with no sync, a cloud copy would contradict the privacy promise, and the manual export is the only copy. The database and the downloaded datasets will live in Application Support. Key storage, the encrypted database and dataset loading are built in other branches, so this slice provides a self-contained platform layer that they call.

## Decision

- **Android**: the `<application>` sets `android:allowBackup="false"` and `android:fullBackupContent="false"` (Android 11 and earlier, and `adb backup`), and `android:dataExtractionRules="@xml/data_extraction_rules"` (Android 12 and later). The rules file excludes all nine domains whole (`path="."`) from both `<cloud-backup>` and `<device-transfer>`, with no `<include>`. Device-to-device transfer is excluded too: `allowBackup="false"` does not stop it on Android 12 and later, and a phone handed over to a new device should not carry the journal without the user exporting it.
- `tool/check-backup.sh` checks the merged debug and release manifests (what the build ships, plugins included) and the rules file they point to, in `make ci` and the `android-build` job, with passing and failing fixtures in `tool/test-tools.sh`.
- **iOS**: the `io.github.zadrya.app/backup` method channel (`ios/Runner/BackupExclusion.swift`) creates a directory under Application Support with its missing parents, sets `URLResourceValues.isExcludedFromBackup`, and reads the flag back from a new `URL`, so a cached value cannot answer. It refuses relative paths, `.` and `..` components, paths outside Application Support, and symbolic links that resolve outside it. An existing link that resolves outside is refused before anything is created. A dangling link (one whose target does not exist yet) cannot be resolved by that first check: `createDirectory` refuses to create through it, and the path is checked again once the directory exists and before the flag is set, so nothing is created or flagged outside Application Support. The flag is set on the directory, which excludes everything in it. The channel accepts Application Support only. Native code can give `BackupExclusion` another base: `SurfaceStore` alone does, with the container of the app group, for the file the widgets read (ADR 0057).
- **Dart**: `lib/core/platform/backup_exclusion.dart` defines `BackupExclusion` with `ensureExcluded(Directory)` and `isExcluded(Directory)`: the method channel on iOS, a no-op on Android (it only creates the directory, since the manifest covers every file), and a fake for tests. Callers run `ensureExcluded` when they create the directory and again at every start, because a restore, a migration or an OS update could clear the flag. Every failure is a `BackupExclusionException` with a `BackupExclusionFailure` code; a missing channel is `unavailable`, never a silent pass. What a caller does on failure (stop before writing private data) belongs to the first-launch flow.
- **Key**: the database key is stored in the Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, which is never in an iCloud or iTunes backup and never moves to another device, and in the Android Keystore, which is not backed up. Key storage is implemented in its own branch; this decision only relies on that attribute.
- **Tests**: the Swift handler has XCTest cases in `ios/RunnerTests`, run by `tool/ios-native-test.sh` in the `ios` job (formerly `ios-build`, ADR 0024) after the simulator build (ADR 0003: there is no local Xcode). A Dart test keeps the Swift error codes and the Dart failure names in step.

## Deferred

- Nothing calls `ensureExcluded` yet: the database, dataset loading and first-launch (UC-01) slices call it when they land.
- The `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` Keychain attribute this decision relies on comes with key storage (PR #22).

## Consequences

- Nothing the app stores reaches Google's or Apple's cloud backups, or a new device by transfer. Users who lose or replace their phone lose their journal unless they exported it, as the spec intends.
- Every new private directory on iOS must go through `ensureExcluded`, the one in the container of the app group included (ADR 0057); a file written directly to Application Support outside those directories is backed up. Files in `Library/Caches` and `tmp` are not backed up anyway.
- The checks read the merged manifests, so a plugin that turned backups back on would fail CI rather than ship.
