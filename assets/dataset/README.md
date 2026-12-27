# Bundled dataset

The substance dataset and its schemas, copied from [`Zadrya/Data`](https://github.com/Zadrya/Data) and shipped inside the app (`docs/SPEC.md`, "Substance dataset").

| File | From `Zadrya/Data` | Commit | SHA-256 |
| --- | --- | --- | --- |
| `substances.json` | `dataset/substances.json` (dataset 1.0.0) | `acd75df7a81c0aac8e11125013b01fab17ab0c9f` | `73434e22b39b44e217c70d45c8c9e7ae005e2fd062c5259e918daafac86907a6` |
| `schema/substances.schema.json` | `schema/substances.schema.json` (schema 1.0.0) | `acd75df7a81c0aac8e11125013b01fab17ab0c9f` | `7be13aae8230a32b354aad3ad6e474e65cabd2d5afabdc01f69c62390f40c327` |
| `schema/manifest.schema.json` | `schema/manifest.schema.json` (schema 1.0.0) | `acd75df7a81c0aac8e11125013b01fab17ab0c9f` | `bbe2d84dff88d270c707e110143a84fb746e630c3c90ca7cef4013cb0ec0cac4` |

`test/features/dataset/vendored_files_test.dart` pins each SHA-256, so a file never changes without a reviewed update of the test. The schemas are copied untouched: the app validates every dataset against them, and the Dart models in `lib/features/dataset/domain/` are written by hand to match them (`docs/adr/0011-dataset-loading.md`).

`tool/update-bundled-dataset.sh <data-commit> <sha256>` replaces `substances.json` with the file of a reviewed commit (one on `origin/main` of a local `Zadrya/Data` clone) and refuses it unless its SHA-256 is the expected one. Update this table and the test in the same commit.

## Trust

The bundled dataset has no signature: no signed release exists yet, and it ships inside the app binary, whose integrity the stores and the platform's code signing protect. It is trusted as part of the binary, as `PROMPT.md` (Phase 1) allows. It is still checked at every start against the vendored schema, like a download, and a downloaded release always needs a valid Ed25519 signature (`docs/adr/0011-dataset-loading.md`).

## Licenses

- `substances.json` is licensed [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (`LICENSES/CC-BY-SA-4.0.txt`) and, for the selection and arrangement of the base file, also GPL-3.0-or-later (`LICENSES/GPL-3.0-or-later.txt`), as decided for the dataset in Zadrya/Data ADR 9 (`docs/adr/0009-dataset-license.md` there). Copyright: PsychonautWiki contributors, Isaak Hanimann, Zadrya contributors. Its `attribution` list names the sources, each with the license of that source (not of the dataset):

  | Source | License of the source | Address |
  | --- | --- | --- |
  | PsychonautWiki contributors (text) | `CC-BY-SA-4.0` | <https://psychonautwiki.org/wiki/Copyrights> |
  | PsychonautWiki contributors (semantic data) | `CC-BY-4.0` | <https://psychonautwiki.org/wiki/Copyrights> |
  | PsychonautWiki Journal v11.11, Isaak Hanimann | `GPL-3.0-or-later` | <https://github.com/isaakhanimann/psychonautwiki-journal-android> |

  Reusers must keep this attribution and meet both licenses; an adaptation shared under GPL-3.0-or-later with the attribution meets both. Zadrya/Data records one known risk (text that may descend from a CC BY-NC-SA source, removed in a new dataset version when that is confirmed or on a takedown request); it is tracked there, in `DATA_LICENSES.md`, and applies to this copy unchanged.
- The schemas are GPL-3.0-or-later, like the rest of `Zadrya/Data` and this repository.
