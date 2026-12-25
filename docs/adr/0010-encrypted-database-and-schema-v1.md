# 10. Encrypted database and schema v1

- Status: accepted
- Date: 2026-11-28

## Context

The spec ("Local data model", "Non-functional requirements": Security and Reliability, "Architecture and stack") asks for one SQLite database encrypted with AES-256 through SQLite3MultipleCiphers, opened with Drift, that fails closed without the key, with foreign keys on, writes in transactions and tested migrations. It lists the tables and their key fields but leaves open the cipher scheme, how the native library reaches the app and the tests, and several column details.

## Decision

### Engine and native library

- `package:sqlite3` 3.9.3 with the build hook user define `source: sqlite3mc` (pubspec.yaml). For every target (Android ABIs, iOS device and simulator, and the macOS or Linux host that runs `flutter test`) the hook downloads the prebuilt SQLite3MultipleCiphers library (2.7.1, SQLite 3.54.1) from the GitHub release of the pinned sqlite3 version and rejects it unless its SHA-256 matches the list in the package (`lib/src/hook/asset_hashes.dart`); the package itself is pinned by its hash in `pubspec.lock`. Tests therefore run against the same build as the app, and no extra download or pin is needed in CI or the Makefile.
- The download happens at build time only, on developer machines and CI runners. The app makes no network request for it, and the hook's HTTP client is not part of the app.
- The library is MIT-licensed (SQLite itself is public domain). It ships inside the app as a binary that GitHub's dependency review does not see, so it goes into `NOTICE` and the licenses screen (Phase 7), tracked for the Phase 2 checkpoint.

### Opening

- Cipher scheme: `sqlcipher` with `legacy=4`, AES-256-CBC with an HMAC-SHA512 per page, the scheme the spec's "AES-256" names. The library's default, ChaCha20-Poly1305, is not used.
- The scheme is given as URI parameters (`file:...?cipher=sqlcipher&legacy=4`), so `PRAGMA key` is the first statement on the connection. The key is passed raw (`x'<64 hex digits>'`): it is already 256 random bits, so no key derivation runs and opening takes milliseconds. If that statement fails, the error is `DatabaseEngineException('the key could not be set')` with no cause, because a `SqliteException` prints its statement, which holds the key.
- Then, in order: `SELECT count(*) FROM sqlite_master`, which fails with SQLITE\_NOTADB on a wrong key, an unencrypted file or a foreign file (`DatabaseKeyRejectedException`); `PRAGMA cipher` must answer `sqlcipher` and `PRAGMA legacy` must answer `4`, because a plain SQLite library ignores `PRAGMA key` and would write clear text, and another SQLCipher version would write files this app cannot keep reading (`DatabaseEngineException`); `PRAGMA foreign_keys = ON` and `PRAGMA secure_delete = ON`, both read back. `AppDatabase` refuses to open if foreign keys are off.
- `secure_delete` is not in the spec. It overwrites deleted content, so a hard delete also removes the bytes from the file, in line with "everything can be deleted instantly".
- `openAppDatabase` reads the key first (no key, no file), runs the steps above once on the calling isolate so errors keep their types, then opens the Drift connection on a background isolate with the same steps. An existing unencrypted file is rejected, never adopted or converted.
- A file whose `user_version` is newer than the app's schema is refused (`DatabaseTooNewException`) and left untouched. The check runs on the calling isolate before the background connection opens, so the error keeps its type.

### Schema v1

The tables, names and key fields are the spec's. Where it is silent:

- Every table is STRICT. Identifiers are checked to be canonical UUIDv7 (length, version and variant). A small `UuidV7` generator lives in `lib/core/database/`, because no UUID package is in the stack.
- Instants are INTEGER UTC milliseconds named `*_at`. Only `ingestion` has `tz`, as in the table; the other instants (`experience.created_at` and `sort_at`, `shulgin_rating.at`, `timed_note.at`, `custom_unit.created_at`, `dataset_state.*_at`) have no zone column. Calendar and time-zone logic works from the ingestion's zone.
- Free text the user may leave empty (`title`, `location_text`, `notes`, `description`) is NOT NULL with an empty default. NULL means something only where the spec says so (`dose` unknown, `consumer_name` null for "me"), and for optional numbers and instants (`estimate_deviation`, `end_at`, `stomach`, `dose_per_unit`, `last_check_at`).
- `ON DELETE CASCADE` from `ingestion`, `shulgin_rating` and `timed_note` to `experience`. `ingestion.custom_unit_id` is `ON DELETE RESTRICT`: a dose counted in a custom unit loses its meaning without the unit, and the spec archives units (`archived`) rather than deleting them.
- Closed enumerations are checked: `reminder.kind` (the spec's four kinds), `dataset_state.source` (bundled or downloaded) and `shulgin_rating.option` (`minus`, `plus_minus`, `plus`, `two_plus`, `three_plus`, `four_plus`, the spec's "− to ++++"). `route`, `units` and `stomach` stay open text, because their values come from the dataset and the import formats.
- Other checks: `end_at >= start_at`, non-negative `dose` and `estimate_deviation`, non-empty `tz`, colors within 32 bits, valid JSON in `reminder.schedule`, `reminder.params` and `setting.value`, and a lowercase 64-digit `dataset_state.sha256`.
- `reminder.enabled` defaults to off ("all off by default"), `timed_note.show_in_timeline` to on.
- `dataset_state` is a single row: an INTEGER `id` primary key with `CHECK (id = 1)`. Because `id` is the rowid, writes name it explicitly.
- Indexes: the four the spec lists (`experience.sort_at`; `ingestion.start_at`, `(substance_ref, start_at)` and `consumer_name`), plus one on `experience_id` in each of the three child tables, which the experience screens and cascading deletes read by.
- `ingestion.is_planned`, INTEGER 0 or 1, default 0, marks a planned redose (UC-04; UC-02 allows future times only as planned). The spec's table first left it out; the owner decided to add it to schema v1, since nothing had shipped, and the spec has the column on `main` since 80fd694.
- `reminder.kind` got `planned` in schema v1 in place, on 2026-12-25 (ADR 0054): there was still no release and no tag. A database made by an earlier development build keeps the old `CHECK`, also under a newer build: that reminder cannot be turned on there, and a file that holds one cannot be imported, since the `CHECK` refuses the whole import. The way out is to export the journal, uninstall the app, which deletes the journal on the phone, install it again and import the file.
- Not added, because the spec's table does not name it: a zone for experiences, ratings and notes. If a feature needs one, it comes as a new schema version through a tested migration.

### Migrations and generated code

- `schemaVersion` is 1. `drift_dev schema dump` writes `drift_schemas/app_database/drift_schema_v<N>.json`, `schema steps` writes `lib/core/database/app_database.steps.dart` (used by `onUpgrade`), and `schema generate` writes the test helpers in `test/core/database/migrations/app_database/generated/`. `migration_test.dart` checks that a v1 database created from scratch matches the v1 dump, and migrates from every dumped version to every later one.
- Generated code is committed, as ADR 0008 decides for all generated code: `make generated` checks `app_database.g.dart` with the other build\_runner output, and `make database-schema` (also part of `make lint`) regenerates the dump, the steps file and the test helpers and fails when the working tree differs. A released dump is never edited: a schema change bumps `schemaVersion` and adds a dump.
- Repositories wrap every write in `AppDatabase.write`, a transaction.

## Consequences

- A build without the user define would load plain SQLite. The `PRAGMA cipher` check stops it before anything is written, and a test asserts the host library is SQLite3MultipleCiphers.
- Upgrading `package:sqlite3` can change the SQLite3MultipleCiphers version. The scheme is pinned by `cipher` and `legacy`, so existing files stay readable, but each upgrade must keep the reopen tests green.
- The first build on a machine needs to reach `github.com` release assets. Offline builds need the files already in `.dart_tool/hooks_runner/shared/sqlite3/`.
