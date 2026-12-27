# 25. Catalog search and substance screens

- Status: accepted (decided on 2026-12-11 by delegation from the owner)
- Date: 2026-12-11

## Context

The Substances tab shows the "full PsychonautWiki catalog always visible, with accent- and typo-tolerant search and a class filter", a substance page (summary, doses and drawn durations per route, tolerance, cross-tolerance, interactions grouped by severity, safer use tips, the article link and attribution) and the manual interaction checker (docs/SPEC.md, Substances, Interactions, UC-05, UC-06). UC-05 adds that the article "opens only after a notice that it leaves for the browser". The catalog search must answer in under 50 ms (Non-functional requirements).

The spec does not say what "typo-tolerant" means, what a "class" is, how the screens get the active dataset before UC-13 wires downloads, how the page shows interactions that only other substances list, or how the article is opened. The bundled dataset (292 substances) writes some names with Greek letters (`ΑMT` starts with U+0391, `Βk-2C-B`), aliases with accents (`Yagé`, `Cipó`) and other scripts (`Ноопепт`), and lists 15 psychoactive classes next to 21 categories, some of which are not classes (`common`, `habit-forming`, `research-chemical`, `tentative`).

## Decision

### Search (`lib/features/substances/domain/catalog/catalog_search.dart`)

- **Folding.** The query and every name and alias are lowercased, precomposed Latin letters with accents become their base letter (`é` to `e`, `ß` to `ss`), the Greek letters the dataset writes in names (`α β γ δ ε κ μ`) become the Latin letters users type for them, combining marks are dropped (an accent typed as its own character), and every character that is not a letter or a digit is dropped, so `2c b` finds `2C-B`. Letters of other scripts stay as they are. Dart has no Unicode normalization, so the precomposed letters are a table; a letter missing from it can still be found by a typo.
- **Tiers.** A text matches the query with the first that applies: 0 exact, 1 prefix of the whole folded text, 2 prefix of the folded text from a later word on (`mushrooms`, `magic mush`), 3 anywhere inside, 4 a typo. A substance takes its best match over its name and aliases, the name winning a tie.
- **Typos.** The distance is the optimal string alignment distance (insertion, deletion, substitution, or a swap of two neighbours, each one edit) from the query to the closest prefix of the text or of a later word, so a typo in a name still being typed is found. Queries under 4 folded characters allow none, 4 to 7 allow one, 8 or more allow two: one edit in three characters matches most of a short catalog, while long names (Methamphetamine) are often misspelled twice.
- **Order.** By tier, distance, a name before an alias, then the folded name and the name, so equal input gives equal output. An empty query, or one that folds to nothing, lists every substance by folded name: the whole catalog is always reachable, never hidden behind a search.
- **Alias shown.** A match through an alias reports the alias, so the list can say why the substance is there ("also known as Molly").
- **Class filter.** The filter offers the psychoactive classes (`classes.psychoactive`) the catalog uses, sorted, plus "all classes". Categories are not offered: several are not classes. A substance without psychoactive classes appears only under "all classes". The class names are translated where the app knows them, and shown as the dataset writes them otherwise.

The index is built once per dataset; a search on the whole bundled catalog takes a few milliseconds.

### Interactions on the substance page (`substance_interactions.dart`)

The page lists, per severity, the entries of the substance's own lists as the dataset writes them (a substance, a group with its name, or an `other` name), and also every entry of another substance's lists that matches this one: a target naming it, or a group it is a member of. Groups are not expanded by the pipeline (docs/adr/0019-interaction-engine.md), so without the second part the page of a substance that lists nothing (Ibogaine) would hide that Alcohol lists Depressants as dangerous. A reverse entry from a substance is left out only when the page's own list at the same severity names that substance: it says the same thing. An asymmetric pair shows both entries, never the lower one alone. `other` targets of other substances never match a catalog substance (ADR 0019). A substance whose own lists are all empty is flagged, and the page says the dataset has no interaction data for it, never that it has no interactions; a note under every list says that combinations not listed are not known to be safe.

### Durations drawn

**Dose table.** Each route's doses are listed by `doseTable`, built on `classifyDose` so that the page and the logging screen never disagree (docs/adr/0016-dose-classification-and-units.md). A row runs from one known boundary to the next higher one and is labelled with every class a dose inside it classifies as. A missing boundary merges the classes it cannot separate (Apomorphine, oral: "Threshold to light: 2–5 mg") instead of showing overlapping or guessed ranges. Equal boundaries leave the lower class empty, so it gets no row (2,5-DMA, oral: no "10–10 mg" threshold row; a dose of 10 mg is light). The open top row reaches heavy even when the heavy boundary is unknown (25I-NBOMe, insufflated: "Strong to heavy: 700 µg or more"), since a dose above the strong boundary may be heavy; showing it as strong only would understate the risk. When the threshold boundary is unknown, the first row has no lower end ("up to 15 mg"). Boundaries that decrease give no table and a note, like `classifyDose` gives no class.

Each route's durations are drawn with the curve model (docs/adr/0017-curve-model.md) for one ingestion with an unknown dose: onset and come-up at their middle, peak and offset at the middle of their ranges (a common dose), height one, with the shading between the shortest and longest durations and a dashed stroke when the curve is approximate (from the total only). When the model gives no curve, the page says why with the model's reason, as the Timeline requires, and still lists the phases the dataset gives. When the known phases outlast the total and one is missing (ADR 0017, Amendment 2026-12-24), a dotted arrow runs from the end of the curve to the end of those phases, and the page says that the total cannot be right, how long the effects last at least, and that nobody knows when they end. No dose is drawn as a height: the page shows timing only.

### Active dataset in the screens

`activeDatasetProvider` (`lib/features/dataset/application/`) reads the bundled dataset from the assets, strictly and against the vendored schema, like `DatasetRepository.bundled`. Until UC-13 wires the download, the bundled dataset is the only one the app can have active, so this is the dataset `loadActive` chose. UC-13 must switch the provider to the result of `loadActive`, so a downloaded dataset reaches the screens; the provider's documentation says so.

### Article link and attribution

- The link opens only after a dialog that names the address and says it leaves for the browser (UC-05). It opens with `url_launcher` in the external browser (`LaunchMode.externalApplication`), never in an in-app web view, and only for an `https` address on `psychonautwiki.org`, which the schema already requires; anything else is not offered. Opening the browser is the browser's connection, not the app's: the app sends nothing and the INTERNET permission is not added. `url_launcher` (Flutter team, BSD-3-Clause, no telemetry, no networking of its own) is added under ADR 0005.
- Every page shows the dataset's attribution list (name, license and address of each source), the dataset version, that the content was adapted (extracted, normalized and reviewed) and the article address, as CC BY-SA 4.0 requires (credit, license, changes indicated).

### Manual checker (UC-06)

The user picks two or more substances from the catalog search, or types a name that is not in it; a typed name is checked as a custom substance (docs/adr/0019-interaction-engine.md, Resolution), so "molly" next to MDMA is merged and the screen says so. The same catalog substance or the same typed name (folded) cannot be picked twice. The screen shows the highest level, a matrix (a grid of every pair, each cell with an icon and a label as well as a color; when the grid does not fit the width, with many picks, long names or large text, a list with one row per pair instead, so that no pair is ever hidden past the edge of the screen), and one card per pair with each reason, its `missingData` and the level's explanation; "no known interaction" and "no data" are always worded as not safe.

## Consequences

- A query of one to three characters finds nothing through typos; a user who mistypes a short name sees an empty list and the hint to check the spelling.
- A letter outside the folding table (a precomposed Vietnamese letter, for example) is not folded; such a name is still found through its other letters or a typo.
- The summary is shown as PsychonautWiki writes it, with a fixed notice next to it that no substance, dose or combination is known to be safe (docs/adr/0037-substance-safety-notice.md).
- The substance page computes its interactions from every substance of the dataset, once per page; this is cheap (292 substances) and pinned by reference cases.
- A dataset downloaded through UC-13 is not shown until the provider reads `loadActive`; UC-13 owns that change.
- Selecting the current tab still does nothing (ADR 0008): the Substances tab now has detail screens, and the back button leaves them. Returning to the root on reselect is left to the journal screens, so all tabs change together (done: ADR 0008, amended 2026-12-27).
