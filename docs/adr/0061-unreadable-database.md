# 61. A way out when the database cannot be read

- Status: accepted (decided on 2026-12-23 by the owner)
- Date: 2026-12-23
- Amends: docs/adr/0013-first-launch.md (Failures), docs/adr/0015-onboarding-recovery.md (Decision, a completed database is never deleted), docs/adr/0043-wiping-all-data.md (The screen)

## Context

When the app cannot read its database at start, the user sees a failure screen. For a missing or a damaged key that screen already offers the wipe of UC-14 (ADR 0043). For a database that the stored key does not open (`DatabaseUnreadable`) it offered nothing, not even a retry, and a file damaged after its first page was reported as `StorageFailed`, with the advice to free some space. Both were dead ends: the only way out was to clear the app's data in the system settings or to uninstall it.

The owner decided that the app offers to erase and start again whenever it cannot read the database at start, with a clear warning and a typed confirmation. The difficulty is not the erasing, which ADR 0043 already does, but never offering it for a journal that could still open.

## Decision

### Which failures offer it

| What happened | Failure | Retry | Offers the wipe |
| --- | --- | --- | --- |
| no key is stored, and a completed database exists | `KeyMissingForExistingDatabase` | yes | yes (unchanged) |
| the stored value is not a key, and a database exists | `StoredKeyMalformed` | yes | yes (unchanged) |
| SQLite says that the file is not a database under this key (code 26): another key, or damage in the first page | `DatabaseUnreadable` | yes (was no) | yes (new) |
| SQLite says that the file is malformed (code 11), on opening it or on one of the start's own statements: a file cut short, or damage in a later page | `DatabaseUnreadable` (was `StorageFailed`) | yes | yes (new) |
| the key store does not answer, or cannot decrypt what it holds | `KeyStoreUnavailable` | yes | no |
| the file cannot be opened, read or written: no storage left, no permission, an I/O error, a busy file | `StorageFailed` | yes | no |
| a migration fails, whatever the error | `StorageFailed` | yes | no |
| the SQLite library has no cipher, or refuses a setting | `StorageFailed` | yes | no |
| the file is from a newer app | `DatabaseFromNewerApp` | no | no |
| the bundled dataset is invalid | `BundledDatasetInvalid` | no | no |
| a directory cannot be excluded from backups | `BackupExclusionFailed` | yes | no |
| work in flight did not end | `WorkStillRunning` | yes | no |

Only those two SQLite result codes count, never the text of an error, an unknown error or a timeout. A failure that is not in the first four rows never offers the wipe.

- **Why damage is certain enough.** Every page carries an HMAC (SQLCipher 4, ADR 0010), so SQLite only reports one of these codes when what it read is not what was written with this key. A read that the system refuses has another code.
- **A failed migration stays out** even when SQLite reports damage in it: it runs in one transaction (ADR 0013), so the file is as it was, and an app update may open it.
- **The app must not blame a healthy file.** A build whose SQLite library lacks the cipher reads every encrypted file as "not a database". `openEncryptedSqlite` therefore checks the cipher before it reads the file, and that failure is `StorageFailed`. A library that has the cipher but reads the format differently cannot be told apart at run time, so a small database written by an earlier build is a test fixture (`test/fixtures/database/encrypted_file.json`) that every later build must open.

### The erase is the wipe of ADR 0043

There is no second way to delete the journal. The failure screen opens `WipeScreen`, and `LaunchController.wipeAllData` runs `DataWipe` with its rules: the marker, the key first, the files, the markers last, and a wipe killed at any step finished by the next start.

`DataWipe` never needed an open database or a finished launch: closing a database that is not open does nothing, `wipeAllData` is already allowed from a failed launch, and no step reads the journal. One thing did assume that the key was the problem: the last check before the marker.

**The last check looks at what failed.** ADR 0043 reads the key once more right before the marker is written, because the first reading may be out of date, and does not start the wipe when a valid key is back. After `DatabaseUnreadable` the key is valid, so that check would always stop the wipe. `InitializationFailure.journalLoss` now says what is lost, the key or the database, and for the database the check is:

1. the key store must still hold a valid key. If it holds none, or does not answer, something else is wrong now, and the start says what;
2. the file is opened again with that key and checked in full (`PRAGMA quick_check`), on a background isolate, because the damage may be in a page that opening does not read. It must fail with one of the two codes, or the check must report damage. It is opened without creating it.

In any other case, an unknown error included, the outcome is `WipeNotStarted`: nothing was written or deleted, the start runs again, and the user is told that the app could not confirm that the journal is unreadable.

### The screen

- **Retry comes first**, as the main button, on every failure that offers the wipe. The message of `DatabaseUnreadable` says that the journal cannot be opened and names both possible causes, since the app cannot tell a wrong key from a damaged file. The message of a missing key says that the app cannot find it, not that it is gone.
- **The offer comes second**, under its own heading, and says before its button that nobody can recover the journal without its key, that erasing cannot be undone, and that an exported file can be imported afterwards. The three failures share it.
- **The confirmation is the existing one**: a button that must be held, then the word, on `WipeScreen`. Opened from a failure it also says that an exported file can be imported afterwards, next to the last decision.
- **When the wipe is cancelled** (`WipeCancelled`, the key could not be deleted), nothing changed: the start stops at the same failure again, and says that nothing was deleted.
- **Afterwards** the welcome screen says that everything was deleted, as after any wipe.

### Privacy

Nothing about the failure is logged, stored or sent. The typed failure keeps no error text of SQLite, because a statement can hold the key (ADR 0009).

## Consequences

- ADR 0013's "never deleted" and ADR 0015's "a database whose onboarding completed is never deleted" now read: never without the typed confirmation of the user. No start deletes one by itself, except to finish a wipe that the user confirmed.
- A journal that is only partly damaged is offered the wipe too, once the damage stops the start. Pages that are intact could in theory be saved by a tool the app does not have. The offer therefore never says that everything in the file is lost, only that the app cannot open it.
- Damage that does not stop the start (a page of the journal that no step of it reads) is not found at start: the tabs open, and the wipe is in Settings.
- A file cut to zero bytes is an empty database for SQLite, not a damaged one: the start creates the schema in it and shows the welcome screen. Nothing was left to erase. This is unchanged.
- A key store that never answers still offers only the retry, as ADR 0043 decided: the app cannot tell a lost key from a locked device.
- `quick_check` reads the whole file. It runs only after the user confirmed a wipe, never at a normal start.
