# 13. First launch

- Status: accepted (decided on 2026-11-28 by delegation from the owner)
- Date: 2026-11-28

## Context

UC-01 (docs/SPEC.md) asks for a welcome screen with an age confirmation and the harm reduction notice, then the key, the database and the bundled dataset, then a choice between importing from PsychonautWiki Journal and starting fresh. Its edge cases are a Keychain or Keystore failure (clear message and retry, never an unencrypted database) and an app closed mid-initialization (an idempotent process).

ADR 0009 left two cases to this slice. The iOS Keychain keeps the key after an uninstall, so a fresh install can find a key and no database. On Android the key is written with `SharedPreferences.Editor.apply()`, so a process killed right after the first launch can leave a database whose key never reached disk. ADR 0012 leaves to this slice what a caller does when backup exclusion fails, and ADR 0011 the call to `loadActive` at every start.

## Decision

### Layers

`lib/features/onboarding/`:

- `domain/`: `FirstLaunchInitializer`, a state machine over the `InitializationPorts` interface (in the same file: a file holding only an interface has no executable lines, so the coverage gate would count it as untested), and the sealed `InitializationFailure` types. Pure Dart. Its reference cases are in `test/fixtures/onboarding/initialization_cases.json`.
- `data/`: `PlatformInitializationPorts`, over `DatabaseKeyManager`, `BackupExclusion`, `openAppDatabase` and `DatasetRepository`. It turns every platform exception into an `InitializationFailure`.
- `application/`: `LaunchController` (Riverpod), which holds the `LaunchState` the router follows.
- `presentation/`: the welcome, setup (progress and failures) and choice screens.

As in the dataset feature (ADR 0011), the domain is the innermost layer: `data` implements the domain's interface, and `application` wires the platform implementation in.

### Steps and their order

1. **Key.** No key and no database: generate the key, store it and read it back (`DatabaseKeyManager.createKey`). A stored key: read it back and reuse it. A database without a key: fail closed. The key comes first so that a key store failure stops the app before any file exists.
2. **Backup exclusion** of `database/` and `dataset/` in Application Support (ADR 0012). It runs before the database because nothing private may be written into a directory that is not yet excluded. It runs at every start, because a restore or an OS update can clear the flag.
3. **Database**: `openAppDatabase` creates or opens `database/zadrya.db`. The key must exist first, and no other code path creates the file, so an unencrypted database cannot exist. Drift 2.35 runs `onCreate` and `onUpgrade` outside a transaction and writes `user_version` only after them, and the generated `CREATE INDEX` statements have no `IF NOT EXISTS`. A crash in the middle would therefore leave a half-built schema at version 0 that no later start could create again. `AppDatabase` runs each of them in one SQLite transaction (DDL is transactional in SQLite) that also sets `user_version`, so the schema and its version are committed together or not at all. Creation also tolerates a half-built schema: tables use `IF NOT EXISTS`, and an existing index of the same name is dropped and created again (an index holds no data). Drift's remote protocol opens such a transaction under the `beforeOpen` executor, so this also works on the background isolate; the opener tests cover both isolates, and the migration tests still pass.

   A future migration step that rebuilds a table (drift's `alterTable`, which copies the table, drops the old one and renames the copy) must handle foreign keys explicitly. Inside a transaction SQLite ignores `PRAGMA foreign_keys = OFF`, including the one `alterTable` issues itself, so the `DROP TABLE` runs an implicit `DELETE` with foreign keys enforced. Rebuilding a table that only references others is safe inside the transaction. Rebuilding a table that other tables reference (such as `experience`) is not, and `PRAGMA defer_foreign_keys = ON` does not make it safe: `ON DELETE CASCADE` children are still deleted, and every other reference is counted as a violation at the `DROP`, so the commit fails even though `PRAGMA foreign_key_check` finds nothing afterwards (checked with SQLite 3.50). Such a step must instead follow SQLite's own procedure for other table changes: turn foreign keys off in `onUpgrade` before it opens the transaction (drift calls `onUpgrade` outside any transaction), run `PRAGMA foreign_key_check` inside the transaction before the commit and throw on any row so that everything rolls back, and turn foreign keys back on afterwards, on failure too (`beforeOpen` still checks that they are on). Its migration test must have child rows in every referencing table.
4. **Bundled dataset**: read and validated (`DatasetRepository.bundled`). It runs after the database because the repository works over it. Validation and recording are separate steps so that a defect of the build (`BundledDatasetInvalid`, no retry) is told apart from a write failure (`StorageFailed`, retry).
5. **`dataset_state`**: `loadActive` chooses the active dataset and records it. Its fallback reason is kept for UC-13 to show.
6. **Onboarding**: the `onboarding.completed` row of `setting`, JSON `true`. `initialize` reads it at the end; `completeOnboarding` writes it when the user taps "Start fresh", or `completeOnboardingWith` together with an import (docs/adr/0051-onboarding-import.md), and only after a successful `initialize` in the same run. So "done" always means every earlier step succeeded and the user went through the welcome screen.

Every step is idempotent, and `initialize` decides what to do from what the device holds, not from a stored progress marker. A run killed after any step (or after any operation within a step) resumes correctly. Tests kill a run after each operation, then kill the next run after each operation again, and check that the last run ends ready with a single key that was never replaced. With fakes, this starts from a fresh install, an iOS reinstall and an onboarding left halfway. With the real database and dataset, it starts from a fresh install and an iOS reinstall. A further test leaves a half-built schema at version 0 and checks that the next start completes it. Crashes inside a single SQLite statement are SQLite's to make atomic, and are not simulated.

### Launch flow

- At start, when no database file exists, the welcome screen comes first and nothing else runs, so no key is created before the user confirms their age. This covers a fresh install and an iOS reinstall.
- When the database exists, the full initialization runs as a check at every start. A completed onboarding goes straight to the tabs; an onboarding left halfway shows the welcome screen again.
- After the welcome screen comes the initialization, then the choice screen, then the tabs.
- `routerProvider` redirects every location to the screen of the launch state (`/setup`, `/welcome`, `/start`) until it is `LaunchReady`, so no tab can be reached before the onboarding is done. Once ready, the first-launch locations lead to the Journal. The router is built once and follows the state through `refreshListenable`.

### The cases ADR 0009 left open

- **iOS reinstall (a key and no database):** the stored key is reused, read back and used to create the new database. This is safe: without a database the key protects nothing yet, and it is `ThisDeviceOnly`. A key that a failed `createKey` could not clean up (ADR 0009) is reused the same way when no database exists.
- **A database and no key:** `KeyMissingForExistingDatabase`. No key is created, since a new key would not open the file, and the database is never deleted (amended by `docs/adr/0015-onboarding-recovery.md`: a database whose onboarding never completed is deleted and created again). The screen says that nothing was deleted and offers "Try again", which only checks again (useful if the key store was briefly unavailable). Recovery from a key that is really lost is the wipe of UC-14, which the user chooses and this screen offers (docs/adr/0043-wiping-all-data.md, "The screen").

### Failures

Each failure has a typed state, a localized message and a retry when one can help:

| Failure | Cause | Retry |
| --- | --- | --- |
| `KeyStoreUnavailable` | Keychain or Keystore read, write or read-back | yes |
| `KeyMissingForExistingDatabase` | a database without its key | yes (checks only) |
| `StoredKeyMalformed` | a database whose stored key is damaged (docs/adr/0015-onboarding-recovery.md) | yes (reads it again) |
| `BackupExclusionFailed` | ADR 0012, surfaced and never ignored; the database is not created or opened | yes |
| `DatabaseUnreadable` | the key does not decrypt the file, or the file is damaged (docs/adr/0061-unreadable-database.md); the file is kept | yes (reads it again) |
| `DatabaseFromNewerApp` | the file is from a newer app; it is kept | no |
| `BundledDatasetInvalid` | a defect of the build | no |
| `StorageFailed` | file system or unexpected errors, including any error the controller did not expect, so the start never hangs on the progress screen | yes |
| `WorkStillRunning` | work that did not stop before a wipe (docs/adr/0043-wiping-all-data.md); the message says to close the app completely and open it again | yes |

(Amended 2026-12-23 by docs/adr/0061-unreadable-database.md: `DatabaseUnreadable` can be retried, covers a damaged file, and offers the wipe after the retry, as `KeyMissingForExistingDatabase` and `StoredKeyMalformed` do. No other failure offers it. A file is kept until the user confirms that wipe.)

Messages are in the ARB files and never contain technical details; `detail` stays in English for tests and is never shown or logged.

### Import

(Amended 2026-12-22 by docs/adr/0051-onboarding-import.md: an import can now end the onboarding, in the choice state only. Its data and `onboarding.completed` are written in one transaction, so "done" still means that every earlier step succeeded and the user went through the welcome screen. The button opens the import, for files of Zadrya too.)

"Import from PsychonautWiki Journal" is UC-12, in Phase 5. Its button is shown disabled, with the localized note "Available in a later version." merged into the same semantics node, so screen readers read both together. Hiding the button would hide the option the spec names. An enabled button leading nowhere would mislead the user. "Start fresh" is the primary action and comes first.

### Welcome screen

The age confirmation is a checkbox ("I am 18 or older"), and "Continue" stays disabled until it is checked. It is not stored on its own: a completed onboarding implies it. The harm reduction notice is a card with a heading, an icon and text, so it does not depend on color. The layout builds every child (a scroll view, not a lazy list), so screen readers reach the whole screen at 200 % text.

## Consequences

- An Android process killed in the short window between the key write and the asynchronous flush, after the database was created, leaves a database without its key. The app then stops at the `KeyMissingForExistingDatabase` screen. If the process died, no journal data can be in that database yet, because the onboarding cannot have finished. That holds for process death only: if `apply()` failed silently, for example on a disk error, the app would carry on with the key in memory and the user could log data that the next start cannot open. The owner has since decided this case: `docs/adr/0015-onboarding-recovery.md` deletes and recreates a database whose onboarding never completed, recorded by a marker file outside the database, and still never deletes one whose onboarding completed. A silent `apply()` failure, and a process killed after the marker was removed but before the key reached disk, still stop at `KeyMissingForExistingDatabase`, whose way out is UC-14 (wipe).
- A stored key that cannot be parsed (a corrupted value) is a dead end when no database exists. `hasStoredKey` (since renamed `storedKeyState`, ADR 0015) reports `KeyStoreUnavailable`, and "Try again" fails the same way every time, because the key is never replaced. With no database, replacing it would lose nothing. The owner has since decided this case: `docs/adr/0015-onboarding-recovery.md` deletes and recreates such a key when no database exists, and keeps the behaviour above when a database exists.
- Every start opens the database and validates the bundled dataset before showing the tabs (about 40 ms for the validation). The cold start target of 1.5 s is measured in a later phase.
- The open database is held by the initialization ports for the life of the app. Features that need it will reach it through a provider over `PlatformInitializationPorts.database`.
- A new step goes into `FirstLaunchInitializer`, the fixture, the crash tests and this record.
