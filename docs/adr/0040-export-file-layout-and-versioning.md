# 40. Export file layout and versioning

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12
- Amended: 2026-12-23 by ADR 0054 (the shape of `reminders`, before any release ships an export)

## Context

docs/SPEC.md (Import and export) describes the `.zadrya` file as a "binary header with magic `ZDRY`, format version, Argon2id parameters, 16-byte salt and 12-byte nonce; AES-256-GCM body over the gzip-compressed Zadrya JSON", with the header as AAD, and the Zadrya JSON as `{ formatVersion, exportedAt, appVersion, datasetVersion, experiences[], customSubstances[], customUnits[], substanceColors[], reminders[], settings{} }`, "described by a JSON Schema published in `Application/docs/`". The import detects the format by magic or JSON shape, caps files at 50 MB, validates fully against the schema, and must handle "corrupt or truncated file, future schema version" (UC-12). The spec leaves open the byte layout, the field types, the shape of each record, the compression limits and how versions evolve. ADR 0039 fixes the key derivation and the cipher.

## Decision

### Container layout

All integers are big-endian. The header is **45 bytes**: the layout first proposed for this slice was counted as 50, but its fields add up to 45, and no padding is added.

| Offset | Size | Field | Value in version 1 |
| --- | --- | --- | --- |
| 0 | 4 | magic | `ZDRY` (`5a 44 52 59`) |
| 4 | 1 | container version | 1 |
| 5 | 1 | KDF id | 1: Argon2id v1.3, 32-byte key (ADR 0039) |
| 6 | 1 | cipher id | 1: AES-256-GCM, 12-byte nonce, 16-byte tag (ADR 0039) |
| 7 | 4 | m, KiB | u32 |
| 11 | 4 | t | u32 |
| 15 | 1 | p | u8 |
| 16 | 1 | reserved | 0 |
| 17 | 16 | salt | random |
| 33 | 12 | nonce | random |
| 45 | n | ciphertext | |
| 45 + n | 16 | tag | |

The whole 45-byte header is the AAD, so a change to any header byte fails the tag check. In container version 1 the only valid ids are 1 and 1 and the reserved byte is 0; anything else is refused, and a new KDF, cipher or use of the reserved byte is a new container version.

### Plaintext

- The plaintext is exactly one gzip member (RFC 1952) of the UTF-8 Zadrya JSON. Writers set the modification time to 0 and write no file name or comment, so the header leaks nothing; a writer's exact compressed bytes are not part of the format.
- Readers refuse a second member or any byte after the first, check the CRC and the length in the trailer, and decompress with a streaming decoder that stops and refuses past **256 MiB** (268,435,456 bytes) of output, so a small file cannot expand without bound.
- Compression uses `dart:io`'s gzip codec in the data layer: the domain may not import `dart:io` (ADR 0014), and the platforms' zlib is already in the app. The domain receives the decompressed bytes.
- The JSON is read with `parseStrictJson` (ADR 0011): UTF-8, no byte order mark, no repeated key, no `NaN`, no integer beyond 2^53 - 1.
- The plain JSON export (`.json`, after the warning of UC-11) is the same document, uncompressed.

### The document

The schema is `docs/export/zadrya-export-v1.schema.json`, draft 2020-12, written only with the keywords the app's `JsonSchema` implements (ADR 0011), so the app validates imports with it as published.

- A timed note with `colorArgb` 0xFFD4A84A (the gold version 0.1.0 stored for every note) has no chosen color (ADR 0034); a reader should show it without one.
- It mirrors the user tables of database schema v1 field for field, in camelCase: `experiences` (each with its `ingestions`, `ratings` and `timedNotes` nested, without repeating the experience id), `customSubstances`, `customUnits`, `substanceColors`, `reminders`, and `settings`.
- Instants are integer UTC milliseconds since the Unix epoch, as in the database, within the range of a Dart `DateTime` (±8.64 × 10^15 ms); the ingestion's zone is its `tz`. `exportedAt` is one too.
- Every field is required, and a nullable column is written as `null`, never left out, so a missing field is never read as "unknown". Unknown keys are refused everywhere (`additionalProperties: false`).
- `appVersion` and `datasetVersion` are `x.y.z`. Identifiers are canonical lowercase UUIDv7. Text that the value types refuse when blank (substance, route, names, units, a companion, the stomach) must have a character that Dart's `String.trim` keeps; other text may be empty.
- `settings` holds only the preferences in `SettingKey.values` (`lib/features/settings/data/settings_repository.dart`) that are stored, and never those in `SettingKey.ofDevice` (ADR 0062), with their JSON values; an absent key keeps the importing app's default (an import never changes `dataset.updates.enabled`, and an absent `privacy.hideSubstanceNames` never shows names that were hidden: ADR 0041, Replace). The exporter writes only the settings whose stored value decodes, encoded again from the decoded value (`SettingKey.decode`, then `encode`), and leaves out one that does not, so a bad stored setting never blocks a backup. One is written instead of left out: `privacy.hideSubstanceNames` with a value that does not decode is written as `true`, since names are hidden while it is stored (ADR 0052). Device state is not exported: `onboarding.completed`, and `dataset_state` (only its version, as `datasetVersion`).
- `reminders` mirrors its table. `schedule` and `params` are JSON objects with the keys of their kind (docs/adr/0054-reminder-model-and-planner.md, Model). The schema closes both objects and bounds every value; that a reminder has exactly the keys of its kind is checked when its value type is built (`invalidRecord`), because a `oneOf` per kind would cost more on a hostile file and `JsonSchema.withIntegers` does not follow it.

Rules a JSON Schema cannot state are checked by the import after the schema, before the preview, and refuse the whole file: every identifier is unique within its table; `customUnitId` names an exported custom unit; a `substanceRef` shaped as a UUIDv7, the one of a frequency alert included, names an exported custom substance; `substanceColors` has one entry per `substanceRef`; and every record must build its journal value type (ADR 0014: `endAt` not before `startAt`, a deviation only with an estimated dose, the route rule). The import recomputes `sortAt` from the ingestions (ADR 0018). An exporter never writes a file its own reader would refuse: it validates its document against the schema before sealing it.

### Versions

The container version (byte 4) describes the binary layout and the ids; `formatVersion`, an integer starting at 1, describes the document. They change independently.

- **Newer.** A container version above 1, or a `formatVersion` above the newest the app knows, is refused with "made by a newer Zadrya", and nothing of the file is read beyond what is needed to know it: the container version is checked before any key derivation, and `formatVersion` is read from the parsed top-level object before the schema is applied.
- **Older.** Each released `formatVersion` keeps its schema, frozen, as `docs/export/zadrya-export-v<N>.schema.json`. An older document is validated against its own schema and migrated in the domain, one pure step per version, to the current one, then validated again. Each released container version keeps its reader.
- `formatVersion` changes for anything an older reader would refuse or misread: a new key (every object is closed), a new setting, a changed meaning. The container version changes for any change of layout, KDF, cipher or limits that older readers cannot apply.
- Until a release ships an export, formatVersion 1 may still change in place: ADR 0046 adds the `dataset.updates.enabled` setting to it without a new version, since no export has shipped, and ADR 0054 gives reminders their shape (on 2026-12-23 the repository has no release and no tag), and later the kind `planned` (the same on 2026-12-25). From the first tag `v<version>` on, `make lint` refuses such a change (ADR 0065).

### Reading order and refusals

A reader of `.zadrya` stops at the first refusal, in this order (`test/fixtures/backup/container_vectors.json`, `invalid`), after the import's size cap (50 MB, UC-12) has been checked without reading the file:

1. `notZadrya`: the first `min(4, length)` bytes differ from the same bytes of `ZDRY`, so a short JSON file such as `{}` goes on to JSON detection instead of being called truncated.
2. `truncated`: shorter than the header and the tag (61 bytes).
3. `newerContainer`: container version above 1.
4. `unsupportedHeader`: container version 0, another KDF or cipher id, or a reserved byte that is not 0.
5. `parametersOutOfRange`: Argon2id parameters outside the bounds of ADR 0039.
6. `authenticationFailed`: the tag does not verify (wrong password, or any changed byte).
7. `corruptPlaintext` or `tooLarge`: not exactly one valid gzip member, or more than 256 MiB once decompressed. A streaming decoder stops at the cap as it goes, so `tooLarge` may come before damage further on is seen. Most gzip decoders, `dart:io`'s and Python's included, read a second member on their own as if it were part of the first: the reader must detect the end of the first member and refuse anything after it explicitly.
8. `invalidJson`: refused by `parseStrictJson`.
9. `newerFormat`: `formatVersion` above the newest known.
10. `schemaInvalid`: schema violations, reported by path and keyword only (never the value, which may be private text).
11. The records, in two passes: first every record is built as its journal value type, in document order (`invalidRecord` at the first that is refused); then, over the whole document, the cross-record rules above (`duplicateId`, `unknownCustomUnit`, `unknownCustomSubstance`, `duplicateSubstanceColor`), each refusal with its path.

### Rows the journal cannot read

The export reads every user table in one read transaction, through the row mapping of the journal reads (ADR 0026). If that mapping reports a read problem (`ReadProblem`: a skipped row, a zone read as `UTC`, a dropped deviation), or a color or reminder row does not fit the document, the export is refused with the number of such rows per table, and no file is written. Rows the mappers only normalize (a dataset route stored as `Oral`, a blank companion read as none) report no problem and are exported normally. Writing the raw row instead would put in the file a value its own reader refuses; leaving the row out or writing the changed value would make a backup that looks complete but is not, which the user could trust before wiping the device (UC-14). The refusal names counts, never row content. The same holds for rows that break the cross-record rules above (`checkExportRules`).

An ingestion, rating or timed note whose experience is not stored is counted in its own table in the same way and refuses the export: the document nests these rows in their experience, so such a row has no place in it and would be left out without a word. The check is against every stored experience, so the readable rows of an experience that cannot be read are not counted; the experience is. Foreign keys, which the app turns on and checks every time it opens the database, prevent such rows, so only a damaged database (or one changed outside the app) has them.

These problems are not reachable in normal use: every write of the app goes through the value types, and the `UTC` of the fallback zone is a valid zone. They come only from tampering with the database, a faulty migration, or a future import path.

Some rows are left out instead, because no journal data is lost: a setting that does not decode is left out (the importing app keeps its default, as stated above, where the one exception is), and so is a color whose UUIDv7 `substanceRef` names no stored custom substance. Deleting a custom substance deletes its color and a color can only be set for a stored one, so such a color is an orphan left by older builds, which the user could not reach to fix. A frequency alert whose custom substance is gone is left out for the same reason (ADR 0054).

**No partial export.** After refusing with the counts per table, the export screen does not offer to export only the readable rows: an incomplete backup could be taken for a full one, and trusted before a wipe. The owner confirmed this on 2026-12-16.

## Consequences

- `test/fixtures/backup/` holds sample exports (valid, and invalid with one expected violation each) and complete `.zadrya` files, valid and invalid, written by `tool/backup-vectors.py` with Python libraries independent of the app. `test/features/backup/export_schema_test.dart` holds the app's validator to the same verdicts as Python's `jsonschema`, and `crypto_vectors_test.dart` opens every valid file by hand with this layout and rebuilds it byte for byte.
- The refusals of the invalid container files are pinned as data; the reader of the import slice gets its test against them. `tooLarge` has no file in the fixtures (it would need a 256 MiB plaintext); the reader's test builds one in memory.
- A crafted file that passes the tag check (so made by someone who knows the password) can still cost the reader CPU time: the scan that finds the end of the gzip member walks every Huffman code, as zlib's own inflate does. The costliest input found, 2^28 one-bit literal codes in a 34 MB file, takes about 1.1 s to scan on the development machine (`flutter test`, JIT); a slow phone may take several seconds. It runs off the UI isolate, and the 50 MB file cap and the 256 MiB output cap bound it.
- The import slice bundles a copy of the schema as an asset, pinned byte for byte to `docs/export/` by a test, as the dataset schemas are (ADR 0011).
- A database migration that changes a user table also changes this schema, as a new `formatVersion` with its migration step, in the same pull request.
