# Bundled dataset

The substance dataset and its schemas, copied from [`Zadrya/Data`](https://github.com/Zadrya/Data) and shipped inside the app (`docs/SPEC.md`, "Substance dataset").

| File | From `Zadrya/Data` | Commit | SHA-256 |
| --- | --- | --- | --- |
| `schema/substances.schema.json` | `schema/substances.schema.json` (schema 1.0.0) | `acd75df7a81c0aac8e11125013b01fab17ab0c9f` | `7be13aae8230a32b354aad3ad6e474e65cabd2d5afabdc01f69c62390f40c327` |
| `schema/manifest.schema.json` | `schema/manifest.schema.json` (schema 1.0.0) | `acd75df7a81c0aac8e11125013b01fab17ab0c9f` | `bbe2d84dff88d270c707e110143a84fb746e630c3c90ca7cef4013cb0ec0cac4` |

`test/features/dataset/vendored_files_test.dart` pins each SHA-256, so a file never changes without a reviewed update of the test. The schemas are copied untouched: the app validates every dataset against them, and the Dart models in `lib/features/dataset/domain/` are written by hand to match them (`docs/adr/0010-dataset-loading.md`).

The schemas are GPL-3.0-or-later, like the rest of `Zadrya/Data` and this repository.
