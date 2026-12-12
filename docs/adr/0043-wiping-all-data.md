# 43. Wiping all data

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

UC-14 (docs/SPEC.md) reads: "Settings → long press → confirm by typing a word → the key is destroyed; database, downloaded dataset, preferences, notifications, widgets and Live Activities are deleted, and the app returns to first launch. Edge case: failure midway (key destruction goes first, so the data stays unreadable even if the rest fails)."

The spec does not say which files count as the user's data, how an interrupted wipe is finished, how it fits the first launch (ADR 0013) and its marker of an unfinished onboarding (ADR 0015), what happens when the key cannot be deleted, or how the typed word is compared. ADR 0013 also names the wipe as the only way out of `KeyMissingForExistingDatabase`, a database whose key is lost.

This record covers the core of the wipe (domain, data and application layers). The screen, its strings and its place in Settings are the next slice.

## Decision

### What is deleted

- **The database key**, from `KeyStore` (the Keychain on iOS, the encrypted shared preferences of the Android Keystore), whatever it holds: a valid key, a malformed value, or nothing.
- **Everything in `database/`**: `zadrya.db` and its `-wal`, `-shm` and `-journal` files, and any other file there. Every app setting lives in the database (`setting`), and so does `dataset_state`, so they go with it.
- **Everything else in Application Support**: `dataset/` (the downloaded datasets, ADR 0011) and any other file or directory, whoever wrote it. The app writes nothing else there today; a later feature or a plugin that does is covered without a change here.
- **The contents of the temporary and cache directories** (`getTemporaryDirectory`, `getApplicationCacheDirectory`, and on iOS also the process temporary directory, `NSTemporaryDirectory`) and of the documents directory: the export staging file and the share and picker copies of ADR 0044 (`share_plus/`, `file_picker/`, `flutter_file_picker/`), and anything else a crash left there. The directories themselves stay; the app writes nothing to the documents directory, so emptying it only removes what a plugin left.
- **The two markers** next to the database, last (see the order below).

Notifications, widgets and Live Activities do not exist yet (Phase 6). Each of them adds its own step to the file deletion step below and to this record when it lands, before the markers are removed.

### What stays

- The bundled dataset, which is part of the app (`assets/dataset/`), read-only and not the user's.
- The empty `database/` directory, which the next start excludes from backups again before writing into it (ADR 0012).
- The Android Keystore entry that `flutter_secure_storage` wraps its values with. It holds no user data, and the plugin creates it again when needed.

### The crash-safe order

The wipe is the state machine `DataWipe` (`lib/features/onboarding/domain/data_wipe.dart`) over `WipePorts`, which `InitializationPorts` extends. Its steps, in order:

1. **Close the database.** The launch leaves the tabs first, so nothing reads or writes the journal from here on.
2. **Write the `wipe-pending` marker**, `database/wipe-pending`, empty, with `flush: true`. From here on the wipe is the user's confirmed request, and the device remembers it.
3. **Delete the key**, then read the key store back and require it to be empty. From here on the data is unreadable: the database is encrypted with a key that no longer exists anywhere.
4. **Delete the files**: `database/` except the markers (SQLite's side files before `zadrya.db`, as ADR 0015 does), the rest of Application Support, then the temporary, cache and documents contents. The data layer checks again that no key is stored and that the database is closed before deleting anything.
5. **Remove the markers**: `onboarding-pending` (ADR 0015: a wipe deletes it together with the database, after it), then `wipe-pending`, last. The data layer checks again that no key is stored and no database file is left.

Every operation is idempotent, so the same steps finish an interrupted wipe.

### The start

`FirstLaunchInitializer` finishes a pending wipe at every start, before anything else (`finishPendingWipe`, also the first thing `initialize` does): with the `wipe-pending` marker, it closes the database, deletes the key, deletes the files and removes the markers, steps 1 and 3 to 5 above. While the marker exists it never creates a key and never opens the database, so no new key can ever meet the old database. A failure stops the start at the new first step, `InitializationStep.wipe`, with the typed failure (`KeyStoreUnavailable`, `StorageFailed`) and a retry; the marker stays. The step is announced only when a wipe is pending, so a normal start announces the same steps as before.

`LaunchController` finishes the pending wipe before it decides between the welcome screen and the check: after a wipe no database exists, so the welcome screen comes, and no key is created before the user confirms their age again (ADR 0013).

This is consistent with ADR 0015. Once the key is gone and while the `wipe-pending` marker exists, a database without its key is always finished as a wipe, whatever the `onboarding-pending` marker says. The `wipe-pending` marker is removed only after the database file is gone, so a database without its key and without either marker (the `KeyMissingForExistingDatabase` dead end) is never left by a wipe that the process survived or was killed in.

### Afterwards

The application action `LaunchController.wipeAllData` leaves the tabs (the launch goes to `LaunchInitializing(InitializationStep.wipe)`, so `appDatabaseProvider`, the dataset providers and every stream provider over them stop serving the old database), runs the wipe, then runs the start again from scratch. A completed wipe therefore ends on the welcome screen, as a first launch does. The action is allowed when the launch is ready (from Settings) and when it failed (so that the screen of `KeyMissingForExistingDatabase` can offer it, the way out ADR 0013 promises).

### Failure handling

The outcome is a `WipeOutcome`:

- **`WipeCompleted`**: everything above is gone.
- **`WipeCancelled`**: closing the database, writing the marker, or deleting the key failed, and the key is still stored, read back as such. Nothing else was deleted and the `wipe-pending` marker was removed again, so the data is intact and readable, and the next start opens it as before. The screen tells the user that nothing was deleted. A key store that reports a failed delete but no longer holds the key is not a cancellation: the wipe goes on.
- **`WipeUnfinished`**: the wipe stopped part way and the `wipe-pending` marker stays, so the next start finishes it. This happens when a file or a marker could not be deleted after the key was gone, and also when the key store failed and could not be read afterwards, or the marker could not be removed again after a failed key delete. In those cases the key may still be stored, and the next start finishes the wipe anyway: the user confirmed it, and finishing it is the conservative side for their privacy. The screen tells the user that the wipe finishes at the next start.

The action runs the start again after any outcome: after `WipeCancelled` the check reopens the database and the tabs come back; after `WipeUnfinished` the start tries to finish the wipe at once, and shows the setup failure with a retry if it cannot.

### The confirmation word

The word is localized ("DELETE" in English, "BORRAR" in Spanish) and belongs to the screen. The domain only compares: `wipeConfirmationMatches(input, expected)` is true when both are equal after Unicode default lower-casing (`String.toLowerCase`, which is not locale-sensitive), and never for an empty word. Nothing is trimmed or normalized: a space, a newline or another spelling is a different word, so the user types exactly the word shown, in any case.

## Consequences

- The deletion relies on destroying the key (a crypto-erase): flash storage does not guarantee that a deleted or overwritten file is gone, so the files are deleted, not overwritten. A copy of the old database without its key is noise.
- The marker writes use `flush: true`, which does not sync the directory entry. After a power loss (not a killed process) right after the key was deleted, the `wipe-pending` marker can be lost while the database survives: the start then stops at `KeyMissingForExistingDatabase`, whose way out is this same wipe, which the failure screen must therefore offer. A power loss can also bring back a removed marker; the next start then finishes a wipe that is already done, which deletes nothing that matters (the new key is only created after the marker is gone).
- A wipe whose key store keeps failing leaves the app on the setup failure screen with a retry until the store works; it never opens the old database or creates a key in the meantime.
- After `WipeUnfinished` caused by a key store that failed and could not be read, the data may still be readable until the next start finishes the wipe.
- Phase 6 adds notifications, widgets and Live Activities to the file deletion step, and their own reference cases.
- The wipe adds steps to the first launch: they are in the fixtures, the crash tests and the fakes, as ADR 0013 requires.
