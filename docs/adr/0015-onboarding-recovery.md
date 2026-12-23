# 15. Onboarding recovery

- Status: accepted (decided on 2026-12-02 by the owner)
- Date: 2026-12-02

## Context

ADR 0013 left two dead ends of the first launch to the owner:

- **Interrupted onboarding on Android.** The key is written with `SharedPreferences.Editor.apply()`, which reaches disk asynchronously (ADR 0009). A process killed after the database was created but before that flush leaves a database without its key, and the app stops at `KeyMissingForExistingDatabase` for good: the rule was never to delete a database, and the database cannot be opened, or even inspected, without its key.
- **An unreadable stored key with no database.** A stored value that does not parse as a key makes every start fail with `KeyStoreUnavailable`, and "Try again" fails the same way, because the key is never replaced.

The owner decided to allow both recoveries: deleting a database whose onboarding never completed, and deleting and recreating an unreadable key when no database exists. Every rule of ADR 0009 and ADR 0013 still holds otherwise: a key is never replaced while a database exists, and a database whose onboarding completed is never deleted.

(Amended 2026-12-23 by docs/adr/0061-unreadable-database.md: no start deletes a completed database by itself, but when it cannot be read the user can wipe it, with the typed confirmation of docs/adr/0043-wiping-all-data.md.)

## Decision

### An unfinished onboarding is recorded outside the database

The record that the onboarding has not completed is a marker file, `database/onboarding-pending`, next to `zadrya.db`. It must live outside the database, which cannot be opened without the key. It is empty, and it sits in `database/`, which is already excluded from cloud backups (ADR 0012) before it is written, so it adds no new location for private data; its presence only says that an onboarding is under way.

Its life, in the order of `FirstLaunchInitializer` (ADR 0013):

1. **Written before the database file is created.** At the database step, when no database file exists, the marker is written and only then is the database created. A crash between the two leaves a marker without a database, which the next start treats as a fresh install. The write uses `flush: true`, which syncs the file's (empty) contents but not the directory entry, so it does not order the marker before the database file on disk: after a power loss the marker can be lost while the database file survives. A database without a marker is kept, which is the safe side.
2. **Kept while the onboarding is under way**, across any number of interrupted starts.
3. **Removed only after the onboarding is durably complete.** "Start fresh" first commits the `onboarding.completed` setting (a SQLite transaction), and only then removes the marker. A start that reads the setting as done also removes a marker left behind (a crash between the two writes), before the tabs open. If the removal fails, the step fails with `StorageFailed` and a retry, and the tabs stay closed.

So **the tabs open only when the marker is gone**: no journal data can ever be written to a database that has a marker. The onboarding counts as completed when the marker is removed.

A database without a marker is treated as completed and is never deleted. That covers every database created before this change, including one whose onboarding was left halfway with an older version: deleting it would be safe in practice, but nothing outside the database can prove it, so it is not done.

### A database without its key

At the key step, with no stored key and a database file:

- **No marker:** unchanged, `KeyMissingForExistingDatabase`; nothing is created or deleted.
- **A marker:** the database is discarded and the start continues as a fresh install (a new key, the marker, a new database). The files go in this order: SQLite's side files (`zadrya.db-wal`, `zadrya.db-shm`, `zadrya.db-journal`), then `zadrya.db`, then the marker. The side files go first so that a stale write-ahead log is never left next to a new database. The marker goes last, so a crash at any point leaves either the marker with what remains of the database (discarded again at the next start) or no database at all (a fresh install). The data layer checks again, before deleting, that the marker exists and that no key is stored.

The user is not asked again to confirm their age before the new key is created: the marker is only written after the welcome screen, so the user already confirmed it in the start that created the database. The welcome screen then comes again, as for any onboarding left halfway.

### An unreadable key

`KeyStore.read` now raises `StoredKeyMalformedException`, a subtype of `KeyStoreReadException`, when the stored value is not a key, so it is told apart from a store that cannot be reached (a locked Keychain, for example), whose value may be a valid key.

At the key step:

- **No database:** the value is deleted (`DatabaseKeyManager.discardMalformedKey`) and a new key is created. A crash between the two leaves no key and no database, a fresh install. `discardMalformedKey` reads the value again, deletes it only if it is malformed, and refuses to delete a valid key. The data layer also checks that no database exists before calling it.
- **A database:** `StoredKeyMalformed`, and the value is never touched, whether or not the database has a marker. Replacing a key can never open a database, and a malformed value could be a damaged copy of the right key that a later version might recover.

(Amended 2026-12-22: this case used to report `KeyStoreUnavailable`, like a store that does not answer. It has its own failure and message now, because only a lost or damaged key offers the wipe of docs/adr/0043-wiping-all-data.md as the way out: a store that does not answer may answer later.)

A store that cannot be read at all is unchanged too (`KeyStoreUnavailable`, nothing deleted).

### Crash analysis

Each operation is idempotent, and the machine decides from what the device holds (key: none, valid or malformed; database file; marker; setting):

| Killed after | Device | Next start |
| --- | --- | --- |
| the malformed key was deleted | no key, no database | fresh install |
| the key was created (and possibly lost) | key or none, no database | reuses the key, or a fresh install |
| the marker was written | marker, no database | creates the database |
| the database was created, key lost | marker, database, no key | discards it, fresh install |
| any later step of `initialize`, key lost | marker, database, no key | discards it, fresh install |
| any step, key kept | marker, database, key | resumes the onboarding |
| a discard, part way | marker, part of the database, or marker only | discards the rest, or fresh install |
| the setting was committed, before the marker removal | marker, database, setting done | key kept: removes the marker and opens the tabs; key lost: discards it (no journal data, the tabs never opened) |
| an import, before its commit (docs/adr/0051-onboarding-import.md) | marker, database, setting not done, nothing imported | key kept: resumes the onboarding; key lost: discards it, fresh install |
| an import was committed, before the marker removal | marker, database with the imported data, setting done | key kept: removes the marker and opens the tabs; key lost: discards it with the import, which the user can repeat from the file |
| the marker was removed | database, setting done, no marker | completed: never deleted |

The table is about the process dying. A power loss can also undo a file operation that was not synced to its directory: a marker write (the database is then kept, as above) or a marker removal, which brings the marker back next to a completed database. That database is still deleted only if its key is missing too, and the Android key write reaches disk within moments of `apply()`, long before the user can get through the welcome and choice screens and complete the onboarding; with the key there, the next start removes the marker again.

The tests run these sequences: the domain crash tests kill a start after every operation, then the next start after every operation again, from a fresh install, an iOS reinstall, an onboarding left halfway, a database whose key was lost with a marker, and a malformed key with no database; a variant also drops a key created in a start that was killed, as a lost `apply()` would. The real-stack crash tests do the same over real files, and check that the side files of a discarded database are gone.

## Consequences

- An Android start killed before the key reached disk now recovers by itself, unless it is killed in the window between the removal of the marker and the flush of the key. That window opens only after the user has gone through the welcome screen and the choice screen, long after `apply()` normally completes; there the app still stops at `KeyMissingForExistingDatabase`, and the way out is the wipe of UC-14.
- If `apply()` failed silently (a disk error), the onboarding completes, the marker is removed and the user may log data that the next start cannot open. That is unchanged from ADR 0013, and the database is never deleted.
- A malformed key with no database no longer blocks the app. With a database it does, as before.
- Every start checks for the marker once the setting reads done (a file system call).
- The `KeyMissingForExistingDatabase` message ("Zadrya has not deleted anything") stays true: that failure is now only reached for a database without a marker, which is never deleted. No message changes.
- A new step of the first launch that writes to the database before the onboarding completes is covered by the marker only if what it writes can be lost: a deleted unfinished database takes it with it. The import from PsychonautWiki Journal that UC-01 offers (UC-12) writes journal data while the marker exists; that is acceptable only because the data can be imported again from the source file, and that import must remove the marker only after its data and the onboarding setting are committed, as "Start fresh" does. (Amended 2026-12-22: docs/adr/0051-onboarding-import.md builds it, with the data and the setting in one transaction.) A step that writes outside `database/` needs its own cleanup when an unfinished database is discarded.
- Any other code that deletes or replaces `zadrya.db`, such as the wipe of UC-14 or a replace of UC-12 that swaps the file, must handle the marker with it. A wipe deletes the marker together with the database, the marker last, so that an interrupted wipe either leaves the marker (the next start finishes it) or leaves nothing; a database left without its key and without the marker would stop at `KeyMissingForExistingDatabase`. A replace never leaves a marker next to a database that holds journal data.
