# Data licenses

The code of this repository is GPL-3.0-or-later. The app also ships data that is not code, each file under its own terms. The machine-readable record per file is [`REUSE.toml`](REUSE.toml), and the license texts are in [`LICENSES/`](LICENSES).

## Substance dataset: `assets/dataset/substances.json`

| | |
| --- | --- |
| File here | [`assets/dataset/substances.json`](assets/dataset/substances.json), copied untouched |
| Source | [`Zadrya/Data`](https://github.com/Zadrya/Data), `dataset/substances.json`, dataset version 1.0.0 |
| Commit | `acd75df7a81c0aac8e11125013b01fab17ab0c9f` |
| SHA-256 | `73434e22b39b44e217c70d45c8c9e7ae005e2fd062c5259e918daafac86907a6` |
| License | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) and, for the selection and arrangement of the base file, also GPL-3.0-or-later: `CC-BY-SA-4.0 AND GPL-3.0-or-later`, and reusers must meet both (Zadrya/Data ADR 9) |
| Copyright | PsychonautWiki contributors, Isaak Hanimann, Zadrya contributors |

The dataset is derived from PsychonautWiki (text under CC BY-SA 4.0, semantic data under CC BY 4.0, per its [Copyrights](https://psychonautwiki.org/wiki/Copyrights) page) and from `Substances.json` of PsychonautWiki Journal v11.11 by Isaak Hanimann (GPL-3.0-or-later, [repository](https://github.com/isaakhanimann/psychonautwiki-journal-android), commit `73f013752cea2f05558c1ed091cdccd3dfcde62b`). Its `attribution` list repeats these sources, each with the license of that source. The full record, including the known risk about the origin of some text, is `DATA_LICENSES.md` in Zadrya/Data.

The intensity curve model (`lib/features/substances/domain/curve/`) is code, not data, but it reuses the timeline algorithm of the same PsychonautWiki Journal v11.11 (GPL-3.0-or-later, same commit), reimplemented in Dart and credited in [`NOTICE`](NOTICE).

## Dataset schemas: `assets/dataset/schema/`

Copied untouched from `Zadrya/Data` (`schema/`, version 1.0.0), GPL-3.0-or-later like this repository. See [`assets/dataset/README.md`](assets/dataset/README.md).

## Guides: `assets/guides/`

| | |
| --- | --- |
| Files here | [`assets/guides/guides_en.json`](assets/guides/guides_en.json) and its Spanish translation [`assets/guides/guides_es.json`](assets/guides/guides_es.json) |
| Sources | PsychonautWiki Journal v11.11 by Isaak Hanimann ([repository](https://github.com/isaakhanimann/psychonautwiki-journal-android), commit `73f013752cea2f05558c1ed091cdccd3dfcde62b`): `ui/tabs/safer/SaferUseScreen.kt`, `ReagentTestingScreen.kt`, `VolumetricDosingScreen.kt`, `SaferHallucinogensScreen.kt` and `data/substances/AdministrationRoute.kt`, GPL-3.0-or-later. PsychonautWiki articles [Responsible drug use](https://psychonautwiki.org/wiki/Responsible_drug_use), [Substance overdose](https://psychonautwiki.org/wiki/Substance_overdose) and [Recovery position](https://psychonautwiki.org/wiki/Recovery_position), read on 2026-12-11, CC BY-SA 4.0 |
| Changes | Shortened, reorganized into six guides, some sections left out, and translated into Spanish by Zadrya contributors; the full list is in [`docs/adr/0028-guides.md`](docs/adr/0028-guides.md) |
| License | The parts adapted from PsychonautWiki Journal: GPL-3.0-or-later. The parts adapted from PsychonautWiki articles: the terms of GPLv3 and CC BY-SA 4.0, without "or later" (Creative Commons lists GPLv3, not later versions, as compatible with CC BY-SA 4.0), keeping the CC BY-SA 4.0 attribution. `REUSE.toml` records both as `GPL-3.0-or-later AND CC-BY-SA-4.0` |
| Copyright | Isaak Hanimann, PsychonautWiki contributors, Zadrya contributors |

Each guide lists its own sources, and the app shows each one at the end of the guide with its creator, its address, its license and the address of the license text.
