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
| the file cannot be opened, read or written: no storage left, no permission, an I/O error, a busy file, or damage that a second reading does not confirm | `StorageFailed` | yes | no |
| a migration fails, whatever the error | `StorageFailed` | yes | no |
| the SQLite library has no cipher, refuses a setting, or cannot parse an intact schema | `StorageFailed` | yes | no |
| the file is from a newer app | `DatabaseFromNewerApp` | no | no |
| the bundled dataset is invalid | `BundledDatasetInvalid` | no | no |
| a directory cannot be excluded from backups | `BackupExclusionFailed` | yes | no |
| work in flight did not end | `WorkStillRunning` | yes | no |

Only those two SQLite result codes count, never the text of an error, an unknown error or a timeout, and only once they are confirmed (below). A failure that is not in the first four rows never offers the wipe.

- **Why damage is certain enough.** Every page carries an HMAC (SQLCipher 4, ADR 0010), so a page that is not what was written with this key gives one of these codes. The codes alone do not prove it, though: the next point.
- **A refused read can look like damage.** SQLite has its own code for most reads that the system refuses (`EPERM`, `EACCES`), but it turns `EIO`, `ENXIO` and `ERANGE` into code 11, exactly as for a page that fails its HMAC. So one passing error of the storage would offer the wipe for a healthy journal, and a second one would erase it. Neither code is believed the first time. Before the start reports `DatabaseUnreadable`, and again in the last check before the wipe, `isDatabaseUnreadable` asks for three things in a row: SQLite reports one of the two codes; the app reads every byte of the database file, and of each file SQLite keeps next to it (`-journal`, `-wal`, `-shm`), itself, without SQLite, with no error and as many bytes as the file is long; and SQLite reports one of the two codes again, and the files that exist and their lengths are the same before the first attempt, after our read and after the last attempt. Otherwise the start reports `StorageFailed` and the last check stops the wipe. The bytes read are encrypted, go through one buffer on a background isolate, and are neither kept nor logged. Only a start that has already failed pays for it.
- **The rollback journal counts as much as the database.** After a kill during a write, SQLite has to read `zadrya.db-journal` and undo the write before it can answer anything, and a read of it refused with `EIO` gives code 11 too. The check compares which files exist and how long they are. An attempt that undoes the write deletes the journal, which the check sees, so it is never the proof. An attempt that only starts to undo it may change content and no length, which the check does not see: the answer then rests on the last attempt, which failed after a clean read of every file. Once a healthy journal is undone, the next attempt opens the database.
- **Why not check the HMACs ourselves.** Verifying each page over the bytes the app read would prove more, but it means a second implementation of the SQLCipher page format and key derivation, whose own mistake would call a healthy journal damaged. Reading the file and asking SQLite again is simpler.
- **Code 11 is not always damage in another way.** SQLite also gives it for an intact schema whose SQL it cannot parse, for example one of a newer app that uses newer syntax. So `PRAGMA user_version`, which does not parse the schema, is read first, and a newer version is `DatabaseFromNewerApp` before the schema is read. For a version this app knows, a schema that cannot be read is read once more as plain rows (`PRAGMA writable_schema`, which changes nothing by itself): if its pages can be read, the file is not damaged but this build cannot parse it, and that is `StorageFailed`, without the offer.
- **A failed migration stays out** even when SQLite reports damage in it: it runs in one transaction (ADR 0013), so the file is as it was, and an app update may open it.
- **The app must not blame a healthy file.** A build whose SQLite library lacks the cipher reads every encrypted file as "not a database". `openEncryptedSqlite` therefore checks the cipher before it reads the file, and that failure is `StorageFailed`. A library that has the cipher but reads the format differently cannot be told apart at run time, so a small database written by an earlier build is a test fixture (`test/fixtures/database/encrypted_file.json`) that every later build must open.

### The erase is the wipe of ADR 0043

There is no second way to delete the journal. The failure screen opens `WipeScreen`, and `LaunchController.wipeAllData` runs `DataWipe` with its rules: the marker, the key first, the files, the markers last, and a wipe killed at any step finished by the next start.

`DataWipe` never needed an open database or a finished launch: closing a database that is not open does nothing, `wipeAllData` is already allowed from a failed launch, and no step reads the journal. One thing did assume that the key was the problem: the last check before the marker.

**The last check looks at what failed.** ADR 0043 reads the key once more right before the marker is written, because the first reading may be out of date, and does not start the wipe when a valid key is back. After `DatabaseUnreadable` the key is valid, so that check would always stop the wipe. `InitializationFailure.journalLoss` now says what is lost, the key or the database, and for the database the check is:

1. the key store must still hold a valid key. If it holds none, or does not answer, something else is wrong now, and the start says what;
2. the file is opened again with that key, without creating it, and what the start reads from it is read again: the schema, `dataset_state` and the onboarding setting. One of these must throw one of the two codes, confirmed as above. SQLite's own checks (`PRAGMA quick_check`) are not used: they report a read that the system refused as a row of text, like damage, and they find damage and broken constraints in rows the start never needs, in a journal that opens.

In any other case, an unknown error included, the outcome is `WipeNotStarted`: nothing was written or deleted, the start runs again, and the user is told that the app could not confirm that the journal is unreadable.

**Damage that only a write of the start meets is not confirmed.** The start also writes `dataset_state` when the bundled dataset changed. If SQLite reports damage there and the reads work, the start reports `StorageFailed`, without the offer. That is the safe side: what can be read may be worth keeping. The user then sees the message for the storage, with the retry and what is left if it keeps happening (The screen).

**When the last check stops the wipe** the message says that nothing was deleted and what is left to do: restart the device and try again, or give the journal up by removing the app and its data and installing it again, which deletes it. If the key store was what did not answer, the message says that instead, and does not suggest removing the app: the journal may well be intact.

### The screen

- **Retry comes first**, as the main button, on every failure that offers the wipe. The message of `DatabaseUnreadable` says that the journal cannot be opened and names both possible causes, since the app cannot tell a wrong key from a damaged file. The message of a missing key says that the app cannot find it, not that it is gone.
- **A storage failure keeps the same order**: free space, a restart and the retry button first. Under the button, an update of the app, and last that a journal, if there is one, may still be intact, that removing the app and its data deletes it, and that an exported file can be imported afterwards. It is always there, also on a first launch, because the app cannot be sure that there is no journal: the system may wrongly report the file as missing, and an import that failed may have been written. After an unfinished wipe, which the user asked for, it only says that removing the app deletes the journal too, which is true whether nothing, part or everything was deleted. A wipe counts as unfinished only when its marker was read or its own outcome says so. A wipe that the last check stopped leaves its own advice about removing the app out of the card above the button.
- **The offer comes second**, under its own heading, and says before its button that Zadrya cannot recover a journal it cannot open (true for a lost key and for a damaged file, so it names no cause), that erasing cannot be undone, and that an exported file can be imported afterwards. The three failures share it.
- **The confirmation is the existing one**: a button that must be held, then the word, on `WipeScreen`. Opened from a failure it also says that an exported file can be imported afterwards, next to the last decision.
- **When the wipe is cancelled** (`WipeCancelled`, the key could not be deleted), nothing changed: the start stops at the same failure again, and says that nothing was deleted.
- **Afterwards** the welcome screen says that everything was deleted, as after any wipe.

### Privacy

Nothing about the failure is logged, stored or sent. The typed failure keeps no error text of SQLite, because a statement can hold the key (ADR 0009).

## Consequences

- ADR 0013's "never deleted" and ADR 0015's "a database whose onboarding completed is never deleted" now read: never without the typed confirmation of the user. No start deletes one by itself, except to finish a wipe that the user confirmed.
- A journal that is only partly damaged is offered the wipe too, once the damage stops the start. Pages that are intact could in theory be saved by a tool the app does not have. The offer therefore never says that everything in the file is lost, only that the app cannot open it.
- Damage that does not stop the start (a page of the journal that no step of it reads) is not found at start: the tabs open, and the wipe is in Settings.
- A file cut to zero bytes, or to one, is an empty database for SQLite, not a damaged one: the start creates the schema in it and shows the welcome screen. Nothing was left to erase. This is unchanged.
- **Some failures never offer the wipe, however often they come back**, because the app cannot prove that the journal is lost: a page the start needs that the storage always refuses to read (a bad sector), damage that only a write of the start meets, damage met in a migration, and a file cut to a few bytes (15, for example), whose first read SQLite reports with another code. All are `StorageFailed`, whose screen therefore says what is left (The screen).
- **A damaged page inside a hot journal, next to a healthy main file, offers the wipe.** SQLite cannot finish undoing the interrupted write, so it cannot open the database, while every byte of both files can be read: the app cannot tell this from a damaged database. It takes corruption of the storage: the journal is synced before the database is written, so a kill or a power loss alone does not leave it.
- A key store that never answers still offers only the retry, as ADR 0043 decided: the app cannot tell a lost key from a locked device.
- **Accepted risk: a key store that returns the same wrong key twice.** If it returns a well-formed key that is not the one of this journal, at the start and again at the last check, the app cannot tell this from a journal whose key is lost, and the user who confirms the wipe erases a journal that the right key would open. No other copy of the key exists to compare with. The retry comes first, and the message names the key as a possible cause.
- **Accepted risk: storage errors that only SQLite meets.** If the storage refuses a page to every attempt of SQLite with `EIO`, and gives the same page to the app's own read of the files between them, a healthy journal is taken for a damaged one. For the journal to be erased this has to happen at the start and again in the last check, around two clean reads of the whole files, and the user has to confirm the wipe in between. Errors that stop SQLite from opening the file at all have another code and never count.
