# 11. Dataset loading and verification

- Status: accepted
- Date: 2026-11-28

## Context

The spec ("Substance dataset", "In the app" and "Shared schema"; "Local data model"; "Non-functional requirements") says that the app ships a bundled dataset, may download a signed release from `Zadrya/Data`, accepts it only with a valid Ed25519 signature from one of two pinned keys, the right SHA-256 and a compatible schema version, writes it atomically, uses the downloaded dataset at start if it is valid and the bundled one otherwise, and can always restore the bundled one. It also says the app "generates its Dart models" from the shared schema.

Zadrya/Data defines the release format and the full acceptance check in `src/zadrya_data/release_check.py`, `signing.py` and `manifest.py`, and its ADR 3 ("Dataset signature") lists what the app must do: the same checks in the same order and with the same strictness, verification at every start, no downgrade, numeric version comparison, the signature length checked before the verifier, small-order keys refused, and strict JSON. It left four interoperability points to check when the app implements the download.

When this slice started, the owner had not sent the public signing key yet, and no signed release exists. The dataset 1.0.0 is merged in Zadrya/Data.

## Decision

### Layout

Everything is in `lib/features/dataset/`:

- `domain/` (pure Dart, no Flutter import): `SemanticVersion`, the strict JSON parser, the JSON Schema validator, the models, signature decoding and verification, the pinned keys, the release verifier and the typed refusals (`DatasetRejectedException` and its subtypes).
- `data/`: the atomic file store, the download client, the repository over `dataset_state`, and the production wiring from the assets.

The domain is the innermost layer: `data` uses domain types, and the domain imports nothing from `data`. The `application/` and `presentation/` layers come with UC-01 and UC-13.

### Vendored schemas and hand-written models

`substances.schema.json` and `manifest.schema.json` 1.0.0 are copied untouched into `assets/dataset/schema/` and pinned by SHA-256 in a test (`assets/dataset/README.md`). The supported schema version is the constant `supportedSchemaVersion`, and a test ties it to the `$comment` of the vendored file.

The models are written by hand, not generated: no maintained JSON Schema to Dart generator works offline without telemetry or networking, and the schema uses `oneOf` by a constant, `dependentRequired` and patterns that such tools handle poorly. They are plain immutable classes (final fields, unmodifiable lists, numbers kept as the int or double they were) rather than freezed classes: they are read-only, only built from validated JSON, and need no `copyWith` or generated equality, so freezed would add code generation for no gain. This is a deviation from the spec's "generates its Dart models", recorded here. What keeps the models honest is a test: every bundled dataset is validated against the vendored schema and must read into the models and write back to exactly the same JSON, as must the valid schema fixtures of Zadrya/Data.

### A JSON Schema validator of our own

The app validates every dataset and manifest against the vendored schemas at run time, as `release_check.py` does, so it needs a validator in the app, not only in tests. The only maintained pure Dart validator, `json_schema`, depends on `http` to fetch remote references and brings new packages; a validator with networking of its own is not acceptable under "Privacy by construction".

`JsonSchema` implements draft 2020-12 for exactly the keywords Zadrya/Data restricts its schemas to (its `schema/README.md` and mutation tests): `$ref` (local `#/$defs/...` only), `additionalProperties`, `const`, `enum`, `format` (`date`, asserted), `items`, `maximum`, `minItems`, `minProperties`, `minimum`, `not`, `oneOf`, `pattern`, `type`, `required`, `dependentRequired`, `properties` and `$defs`. A schema with any other keyword, another dialect, a remote reference or an unknown format is refused when it is compiled, so a future schema can never be applied by half. A `oneOf` failure is reported like the pipeline's `_expand`.

It is held to the pipeline's exact verdicts: the 243 schema fixtures of Zadrya/Data are vendored in `test/fixtures/dataset/schema/`, with the JSON path and keyword of each invalid one generated from its `tests/schema_cases.py`, and every one gives the same single violation. The remaining gap is the regular expression dialect: patterns run as ECMA 262 in Unicode mode and the pipeline uses Python `re`. Zadrya/Data writes its patterns for both (`$(?![\s\S])`, no `\s` where they differ) and checks them in Node by hand; the fixtures cover each pattern, and a new pattern needs a fixture.

Validating the 1 MB dataset takes about 40 ms on the development machine.

### Strict JSON

`parseStrictJson` mirrors `zadrya_data.strict_json` (repeated keys, `NaN` and `Infinity`, numbers that are not finite, integers beyond 2^53 - 1, deep nesting) and also refuses invalid UTF-8, a byte order mark (Dart's decoder would drop it silently) and lone surrogates, which Zadrya/Data ADR 3 asks the app to refuse. Being stricter than the pipeline can only refuse, never accept, something the pipeline would refuse.

The app is stricter than Zadrya/Data in one more place, again only a refusal. **Version components:** the schema's `semver` pattern takes any number of digits, and Python reads any integer. `SemanticVersion` reads components up to 2^53 - 1 only, so a version such as `0.1.99999999999999999` passes the schema but cannot be read. Any failure to build the manifest or the dataset model is refused as `ManifestFormatException` or `DatasetFormatException`, never thrown untyped.

Elsewhere the validator follows Python where the two could differ: the `date` format refuses year 0000, as Python's `date` does, and the `integer` type accepts any finite double without a fraction, however large, as `float.is_integer` does.

### The bundled dataset

`assets/dataset/substances.json` is `dataset/substances.json` 1.0.0 of Zadrya/Data at `acd75df`, pinned by SHA-256 in a test and copied only by `tool/update-bundled-dataset.sh <data-commit> <sha256>`, which takes the file from a commit on `origin/main` of a local Data clone and checks its hash. It is CC BY-SA 4.0 and, for the selection and arrangement of the base file, also GPL-3.0-or-later (Zadrya/Data ADR 9; amended 2026-12-27), annotated in `REUSE.toml`, with the attribution in `DATA_LICENSES.md` and `assets/dataset/README.md`.

It has no signature: there is no signed release yet, and it ships inside the app binary, whose integrity the store and the platform's code signing protect, as `PROMPT.md` (Phase 1) allows. It is still read strictly, checked for schema compatibility and validated against the vendored schema at every start. A bundled dataset that fails is a build defect: the error propagates, it never makes the app trust a download.

There is no bundled manifest. A manifest exists to describe a release to a downloader (its hash, its minimum app version, its date), and the bundled file is not downloaded: its hash is pinned in a test and computed at load, its versions are read from the file itself, and the app that carries it is by definition new enough.

### Verification of a release

`verifyRelease` runs these steps in this order, and every refusal is a typed `DatasetRejectedException`:

1. The signature file is exactly 88 characters of standard base64 and a line feed, and decodes to exactly 64 bytes; Dart's base64 decoder is lenient (URL-safe alphabet, unused bits), so the bytes are encoded again and must give back the same text. Ed25519 over the exact bytes of `substances.json` must verify with one of at most two pinned keys; no keys, three keys, the same key pinned twice, a signature of another length and the fourteen small-order encodings are refused, as in `zadrya_data.signing`. Until this passes, no parser reads the dataset.
2. The manifest is a strict JSON object and its `sha256` is the SHA-256 of those bytes.
3. The manifest is valid against its schema; the signed `schemaVersion` has the supported major (`SchemaMajorUnsupportedException`) and no newer minor (`SchemaMinorTooNewException`); the dataset is valid against its schema. The major check is done before the full validation so that the refusal says why; the pipeline's schema refuses the same documents.
4. `schemaVersion`, `datasetVersion` and `attribution` of the manifest equal those of the signed dataset.
5. The signed `datasetVersion` is not older than the active dataset nor than the bundled one, compared as numbers. An equal version is accepted.
6. The app version is at least the manifest's `minAppVersion`, which is unsigned and therefore only ever a reason to refuse.

A newer minor schema is refused although a minor change is meant to be additive: every object of the schema sets `additionalProperties: false`, so a document of a newer minor may hold keys the vendored schema rejects, and the app pins one version. An app update vendors the newer schema.

The repository adds one check of `release_download.py`: the release tag `dataset-vX.Y.Z` must name the signed `datasetVersion`.

### Pinned keys

`productionPinnedKeys` holds one key, `2026-11`, the owner's first signing key: Zadrya/Data `keys/2026-11.pem`, raw bytes `5013bf9cf158a768356d1f12155521480a9b348e0bc055dc58e1e89fd5215c19`, base64 `UBO/nPFYp2g1bR8SFVUhSAqbNI4LwFXcWOHon9UhXBk=`. `test/features/dataset/domain/pinned_keys_test.dart` pins those exact bytes and checks that the key is not of small order. A download is accepted only if this key verifies its exact bytes; anything else is refused with `SignatureMismatchException`, and an empty list would refuse everything with `NoPinnedKeysException`. Until the key arrived the list was empty and the app failed closed. A key is pinned as `PinnedKey.fromBase64(name, base64)`, the 32 raw bytes that `PinnedKey.base64` gives in Zadrya/Data, in a reviewed pull request; `PinnedKey` refuses a key of another length or of small order when it is made. Tests generate throwaway keys in memory, and no private key exists in the repository.

### Storage, start and restore

- A release is stored as its three files in `dataset/<sha256>/` under Application Support. It is written into a temporary sibling directory, flushed and renamed into place in one step, so a crash leaves a complete release or none. Only then is `dataset_state` updated, in a transaction, and other releases are deleted. A crash between the two leaves an orphan directory that the next install or restore deletes, and the previous dataset stays active.
- A new release becomes active at the next `loadActive` (the next start, or a confirmation in UC-13).
- At every start, `loadActive` reads the release `dataset_state` names, checks that its bytes still have the recorded SHA-256, and runs the whole verification again with the current pinned keys, schema and app version (the version only has to be the bundled one or newer). Any failure, typed or not (a missing file, an unreadable version, a row that names no valid hash), falls back to the bundled dataset, records it, deletes the stored releases and returns the reason, so the UI can tell the user; an untyped failure is reported as `StoredDatasetUnreadableException`. Only a broken bundled dataset stops `loadActive`.
- `restoreBundled` records the bundled dataset and deletes every download. It is the only way back to an older dataset.
- `last_check_at` is kept across these changes; nothing sets it yet (UC-13).

### Download client

`DatasetDownloadClient` takes an injectable `http.Client`. It starts only at `https://github.com/Zadrya/Data/releases/...`, never lets the client follow redirects, and accepts one redirect, to `release-assets.githubusercontent.com` or `objects.githubusercontent.com` over https on the default port, with no user information. `latest` is resolved once from the redirect of the latest release page, which is read and not followed, so the three assets come from one release. Caps: 16 MiB for `substances.json` (the 1.0.0 file is about 1 MB), 64 KiB for the manifest and 1 KiB for the signature, checked against `Content-Length` and while reading. Each file has one 30-second timeout that covers its request, its redirect and its whole body. Bodies the client does not need (a redirect, an error, an oversize answer) are never read: their subscription is cancelled at once. Connection failures, TLS failures included, are `DownloadNetworkException`. Failures are typed `DatasetDownloadException`s.

It is not wired to any screen, timer or start-up path, and the app does not declare the INTERNET permission, so `make permissions` still passes with the pinned list. Wiring, the permission and the 7-day check come with UC-13.

### Interoperability points of Zadrya/Data ADR 3

- Implementation: the pure Dart `DartEd25519` of `cryptography`, chosen explicitly (not `Cryptography.instance`), so no platform path is involved; `cryptography_flutter` is not a dependency.
- Version: `cryptography` 2.9.0, the version the Data security review checked.
- Base64: Dart's decoder is lenient; the re-encoding check makes the app accept exactly the one spelling, tested with every case of `test_signing.py`.
- JSON: the strict parser above.

The RFC 8032 vectors, the non-canonical S, the signature file vector and the small-order encodings of `test_signing.py` all pass, and a test shows that the library alone accepts the forged signature for the neutral point, which is why the key check is ours.

### Dependencies

- `cryptography` 2.9.0 (Apache-2.0, pure Dart, in the spec's stack): Ed25519 and SHA-256.
- `http` 1.6.0 (BSD-3-Clause, Dart team): the download, the app's only network connection.
- `path_provider` 2.1.6 (BSD-3-Clause, Flutter team), already in the graph: the Application Support directory.
- `meta` (BSD-3-Clause, Dart team), already in the graph: `@immutable` in the pure Dart domain.

None has telemetry, and no package new to the graph comes with them. `cryptography` and `http` have license exceptions under ADR 0005, because GitHub misreads their metadata.

## Consequences

- A download succeeds only when it is signed by the pinned key `2026-11` and passes every other check; the bundled dataset is always available. No signed release exists yet, so nothing has been downloaded. Rotating the key is a new app release that pins both keys for a while (Zadrya/Data `keys/README.md`).
- The spec's "Shared schema" CI check (CI fails if the latest data release needs an unsupported major version) is not part of this slice; it is tracked for the CI work that follows the first signed release.
- UC-13 must not present `DatasetDowngradeException` after an app update as an error: when an update ships a bundled dataset newer than the download, `loadActive` falls back with that reason, and the app should treat it as the expected switch to the newer bundled dataset.
- Excluding `dataset/` in Application Support from iCloud Backup is part of the backup exclusion slice; the files are public data, but the spec lists the downloaded dataset with the database.
- A schema change in Zadrya/Data needs, in one app pull request: the new schema files and their hashes, the fixtures and `invalid-cases.json` of the same commit, `supportedSchemaVersion`, the models, and the validator if a keyword is added.
- Updating the bundled dataset is `tool/update-bundled-dataset.sh` plus the hashes in `assets/dataset/README.md`, `DATA_LICENSES.md` and the pinning test.
- GitHub's dependency graph misreads the license metadata of `http` and `cryptography`, as for the packages in ADR 0005. Both LICENSE files were read by hand (BSD-3-Clause and Apache-2.0), and both packages are in `allow-dependencies-licenses`, the ADR 0005 table and `tool/license-exceptions.lock`.
