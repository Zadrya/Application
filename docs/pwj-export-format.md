# PsychonautWiki Journal export format (v11.11)

The JSON file that PsychonautWiki Journal for Android writes from Settings, "Export file", as found in the source of its last GPL release. Zadrya imports it at first launch (UC-01) and from Settings (UC-12); see `docs/SPEC.md`, Import and export. The mapping into Zadrya's data is decided in the mapping ADR; this document only describes the input.

Source: the archived repository [isaakhanimann/psychonautwiki-journal-android](https://github.com/isaakhanimann/psychonautwiki-journal-android) (GPL-3.0-or-later), tag `v11.11` (tag object `d23f1d2ebaa7c037ec56d11b3d2505da66ae0d11`). Paths below are relative to `app/src/main/java/com/isaakhanimann/journal/`. Every statement was read from these files; open points are listed at the end.

The reference fixtures are in `test/fixtures/backup/pwj/` (index and sources in `cases.json`), written by `tool/pwj_fixtures.py` and checked against this document by `test/features/backup/pwj_export_fixtures_test.dart`.

## Writing and reading

- **Export** (`ui/tabs/settings/SettingsViewModel.kt`, `exportFile`): builds a `JournalExport` from the database and writes `Json.encodeToString(journalExport)` with the default `Json` instance, through `ui/tabs/settings/FileSystemConnection.kt` (`saveTextInUri`: the text as is, UTF-8 by `bufferedWriter`, no trailing newline).
- **Import** (`SettingsViewModel.kt`, `importFile`): `Json { ignoreUnknownKeys = true }.decodeFromString<JournalExport>(text)`, then `deleteEverything()` and `insertEverything(journalExport)` (`data/room/experiences/ExperienceDao.kt`). Import in v11.11 always replaces the whole journal.
- **Library**: kotlinx.serialization JSON 1.7.3, Kotlin 2.0.20 (`gradle/libs.versions.toml`).

### What the default `Json` means for the file

| Setting | Value | Effect on the file |
| --- | --- | --- |
| `prettyPrint` | false | One line, no spaces between tokens. |
| `encodeDefaults` | false | A property whose value equals its default is left out. A default of `Instant.now()` is evaluated again when writing, so a stored instant never equals it and is always written. |
| `explicitNulls` | true | A null property without a default (or whose default is not null) is written as `null`. A null property whose default is `null` is left out (by the rule above). |
| `ignoreUnknownKeys` | false when writing; true when reading | v11.11 ignores keys it does not know (a fork's additions). |
| `coerceInputValues` | false | An unknown enum name fails the whole import (except the rating option, which has its own serializer). |
| Key order | declaration order | Keys follow the order of the properties in the class. |
| Doubles | Kotlin `Double.toString` | Always a decimal point (`40.0`, `0.0`); E notation below 0.001 and from 10^7 (`1.0E-4`). |
| Strings | as is | `"` and `\` escaped, control characters as `\n`, `\t`, ... or `\u00XX`; other characters (µ, á) written raw. |

So, for each field: "omitted when ..." below is the `encodeDefaults = false` rule, and "written as null" is the `explicitNulls = true` rule. When reading, a field without a default is required: its absence fails the import, even if the field is nullable (`endTime`, `unitPlural`).

### Instants

`ui/tabs/settings/InstantSerializer.kt`: a `java.time.Instant` is written as a JSON integer, `Instant.toEpochMilli()`, milliseconds since 1970-01-01T00:00:00Z. Reading uses `decodeDouble().toLong()`, so v11.11 also accepts a decimal number (truncated toward zero).

The database stores instants as whole seconds (`data/room/experiences/entities/InstantConverter.kt`, `epochSecond`, registered in `data/room/AppDatabase.kt`), so every instant v11.11 exports is a multiple of 1000. Instants carry no time zone: the zone the user was in is not in the file.

### Enums

| Enum | Source | Written as | Values |
| --- | --- | --- | --- |
| `AdministrationRoute` | `data/substances/AdministrationRoute.kt` | the constant name | `ORAL`, `SUBLINGUAL`, `BUCCAL`, `INSUFFLATED`, `RECTAL`, `TRANSDERMAL`, `SUBCUTANEOUS`, `INTRAMUSCULAR`, `INTRAVENOUS`, `SMOKED`, `INHALED` |
| `AdaptiveColor` | `data/room/experiences/entities/AdaptiveColor.kt` | the constant name | 51 names: the 12 preferred `RED`, `ORANGE`, `YELLOW`, `GREEN`, `MINT`, `TEAL`, `CYAN`, `BLUE`, `INDIGO`, `PURPLE`, `PINK`, `BROWN`, then `FIRE_ENGINE_RED`, `CORAL`, `TOMATO`, `CINNABAR`, `RUST`, `ORANGE_RED`, `AUBURN`, `SADDLE_BROWN`, `DARK_ORANGE`, `DARK_GOLD`, `KHAKI`, `BRONZE`, `GOLD`, `OLIVE`, `OLIVE_DRAB`, `DARK_OLIVE_GREEN`, `MOSS_GREEN`, `LIME_GREEN`, `LIME`, `FOREST_GREEN`, `SEA_GREEN`, `JUNGLE_GREEN`, `LIGHT_SEA_GREEN`, `DARK_TURQUOISE`, `DODGER_BLUE`, `ROYAL_BLUE`, `DEEP_LAVENDER`, `BLUE_VIOLET`, `DARK_VIOLET`, `HELIOTROPE`, `BYZANTIUM`, `MAGENTA`, `DARK_MAGENTA`, `FUCHSIA`, `DEEP_PINK`, `GRAYISH_MAGENTA`, `HOT_PINK`, `JAZZBERRY_JAM`, `MAROON`. Each has a light and a dark RGB value in the source file. |
| `ShulginRatingOption` | `data/room/experiences/entities/ShulginRatingOption.kt`, serializer `ui/tabs/settings/ShulginRatingOptionSerializer.kt` | its `rawValue` | `minus` (-), `plusMinus` (±), `plus` (+), `twoPlus` (++), `threePlus` (+++), `fourPlus` (++++). Reading an unknown value gives `fourPlus`, not an error. |
| `StomachFullness` | `data/room/experiences/entities/StomachFullness.kt` (`StomachFullnessSerializer`) | its `serialized` text | `EMPTY`, `QUARTERFULL`, `HALFFULL`, `FULL`, `VERYFULL`. Reading another value fails the import. |

## Classes

Types are Kotlin types. "Default" is the Kotlin default of the serialized class. All classes are in `ui/tabs/settings/JournalExport.kt` unless named otherwise.

### `JournalExport` (the top-level object)

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `experiences` | list of `ExperienceSerializable` | no | empty | Omitted when empty. Ordered by `sortDate`, oldest first (`ExperienceDao.getAllExperiencesWithIngestionsTimedNotesAndRatingsSorted`). |
| `substanceCompanions` | list of `SubstanceCompanion` | no | empty | Omitted when empty. Table order. |
| `customSubstances` | list of `CustomSubstance` | no | empty | Omitted when empty. Table order. |
| `customUnits` | list of `CustomUnitSerializable` | no | empty | Omitted when empty. Ordered by `creationDate` (`getAllCustomUnitsSorted`). |

An empty journal exports as `{}`.

### `ExperienceSerializable`

From the Room entity `data/room/experiences/entities/Experience.kt` and the relation `data/room/experiences/relations/ExperienceWithIngestionsTimedNotesAndRatings.kt`. The experience's database `id` is not exported; import numbers experiences 1, 2, ... in file order.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `title` | String | no | none | New experiences get the date of the first ingestion, pattern `dd MMMM yyyy` in the device's locale and zone (`FinishIngestionScreenViewModel.updateTitleBasedOnTime`); the user can edit it, never to empty. |
| `text` | String | no | none | Notes; `""` when none. |
| `creationDate` | Instant | no | `Instant.now()` | Always written. |
| `sortDate` | Instant | no | none | Set once, to the time of the ingestion that created the experience (`FinishIngestionScreenViewModel.createAndSaveIngestion`; a `val` in the entity). Not recomputed: an ingestion added or moved earlier later can come before it. |
| `isFavorite` | Boolean | no | false | Written only when true. |
| `ingestions` | list of `IngestionSerializable` | no | empty | Omitted when empty. In row order (the Room relation), not time order. |
| `location` | `LocationSerializable` | yes | null | Omitted when there is none. |
| `ratings` | list of `RatingSerializable` | no | empty | Omitted when empty. Row order. |
| `timedNotes` | list of `TimedNoteSerializable` | no | empty | Omitted when empty. Row order. |

### `IngestionSerializable`

From `data/room/experiences/entities/Ingestion.kt`. The ingestion's `id` and `experienceId` are not exported: an ingestion belongs to the experience it is nested in.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `substanceName` | String | no | none | A substance of the PsychonautWiki Journal catalog (the names of Zadrya/Data `sources/base/Substances.json`) or a custom substance's `name`. |
| `time` | Instant | no | none | The start. |
| `endTime` | Instant | yes | none | Always written, `null` for a single time. Set for a time range (`FinishIngestionScreenViewModel.createNewIngestion`, `TIME_RANGE`); the logging screen moves the start or the end to keep the end after the start. Required when reading. |
| `creationDate` | Instant | yes | `Instant.now()` | Always written, as `null` when the row has none (the column is nullable since database schema 1). |
| `administrationRoute` | `AdministrationRoute` | no | none | |
| `dose` | Double | yes | null | Omitted when unknown. Can be `0.0`. With `customUnitId`, the number of custom units, not an amount of substance. |
| `isDoseAnEstimate` | Boolean | no | none | Always written. Can be true with no `dose`. |
| `estimatedDoseStandardDeviation` | Double | yes | null | Omitted when null. In `units` (custom units when `customUnitId` is set). |
| `units` | String | yes | null | Omitted when null (a route without dose units). The catalog's unit for the route (`mg`, `µg`, `g`, `mg THC`, ...), a custom substance's `units`, or, with `customUnitId`, the custom unit's `unit` (`capsule`, `pill`; `ui/tabs/journal/addingestion/dose/customunit/ChooseDoseCustomUnitScreen.kt` passes `customUnit.unit`). |
| `notes` | String | yes | null | The logging screen stores `""` when empty, so `""` is common; omitted when null. |
| `stomachFullness` | `StomachFullness` | yes | null | Omitted when null. v11.11's logging screen always stores null ("todo"); values come from older versions. |
| `consumerName` | String | yes | null | Omitted for the user. The screens store `consumerName.ifBlank { null }` without trimming, so `" Alex"` and `"alex"` are possible and blank names are not (a fork or an edited file can still carry them). |
| `customUnitId` | Int | yes | null | Omitted when null. The `id` of a `CustomUnitSerializable` in the same file. There is no foreign key, and deleting a unit (`ExperienceDao.delete(customUnit)`) leaves the ingestions, so the id may match no unit. |

### `RatingSerializable`

From `data/room/experiences/entities/ShulginRating.kt`.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `option` | `ShulginRatingOption` | no | none | |
| `time` | Instant | yes | null | Omitted when null. Null is the experience's overall rating (`ui/tabs/journal/experience/rating/add/AddRatingViewModel.kt`, `onDoneTap`). |
| `creationDate` | Instant | yes | `Instant.now()` | Always written, as `null` when the row has none. |

### `TimedNoteSerializable`

From `data/room/experiences/entities/TimedNote.kt`. No defaults: every key is always written.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `creationDate` | Instant | no | none | |
| `time` | Instant | no | none | |
| `note` | String | no | none | Can be `""`. |
| `color` | `AdaptiveColor` | no | none | |
| `isPartOfTimeline` | Boolean | no | none | Whether the note is drawn on the timeline. |

### `LocationSerializable`

From the embedded `data/room/experiences/entities/Location.kt` (whose own order is name, longitude, latitude; the export class puts latitude first).

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `name` | String | no | none | Not blank (`EditExperienceViewModel` stores no location for a blank name). |
| `latitude` | Double | yes | null | Omitted when null. |
| `longitude` | Double | yes | null | Omitted when null. |

v11.11's screens never set coordinates: `EditExperienceViewModel.onDoneTap` keeps the stored ones, and new experiences have no location. Coordinates therefore only come from earlier imports.

### `SubstanceCompanion`

The Room entity itself, `data/room/experiences/entities/SubstanceCompanion.kt`: the color of a substance in the app, one per substance (primary key `substanceName`), written with each logged ingestion (`ExperienceDao.insertIngestionAndCompanion`). Not related to the companions of `consumerName`.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `substanceName` | String | no | none | May name a substance with no ingestion left. |
| `color` | `AdaptiveColor` | no | none | |

### `CustomSubstance`

The Room entity itself, `data/room/experiences/entities/CustomSubstance.kt`. Its `id` is `@Transient` (kotlinx) and never written; ingestions refer to a custom substance by `name`.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `name` | String | no | none | |
| `units` | String | no | none | |
| `description` | String | no | none | Can be `""`. |

### `CustomUnitSerializable`

From `data/room/experiences/entities/CustomUnit.kt`. Import keeps the ids, so ingestions keep pointing at their unit.

| Key | Type | Nullable | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | Int | no | 0 | Omitted when 0; database ids start at 1, so it is always written in practice. Ids may have gaps. |
| `substanceName` | String | no | none | |
| `name` | String | no | none | The unit's label ("Pink rocket"). |
| `creationDate` | Instant | no | `Instant.now()` | Always written. |
| `administrationRoute` | `AdministrationRoute` | no | none | |
| `dose` | Double | yes | null | Dose of one unit in `originalUnit`; omitted when unknown. |
| `estimatedDoseStandardDeviation` | Double | yes | null | Omitted when null. |
| `isEstimate` | Boolean | no | none | |
| `isArchived` | Boolean | no | none | An archived unit can still be referenced by ingestions. |
| `unit` | String | no | none | The singular counted unit ("pill"). |
| `unitPlural` | String | yes | none | Written as `null` when not set; the app then builds a plural (`CustomUnit.getPluralizableUnit`). Required when reading. |
| `originalUnit` | String | no | none | The unit of `dose` (`mg`, `g`, ...). |
| `note` | String | no | none | Can be `""`. |

## Not in the file

Not exported, so not available to an import: experience, ingestion, rating and timed note ids; the time zone of any instant; the app's preferences (`ui/tabs/settings/combinations/UserPreferences.kt`). The iOS app (Swift) is a separate code base and is not covered here.

## Open questions

- The iOS app's export: whether files exported from the iOS PsychonautWiki Journal follow the same keys and value formats was not checked; the import may receive them.
- Null creation dates: the ingestion and rating `creationDate` columns are nullable, and v11.11 writes `null` for such rows, but which versions or paths stored a null was not traced. The fixtures include such rows.
- Versions before v11.11: the database schema history (`app/schemas/`, versions 1 to 7) shows `endTime`, `consumerName` and custom units arriving over time, but the export classes of older tags were not read. v11.11 needs `endTime` and `isDoseAnEstimate` present, so it cannot read an export that lacks them.
- Settled: ADR 0027 said that in v11.11 an ingestion in a custom unit stores the unit's `originalUnit` as `units`. The code read here stores the custom unit's `unit` ("pill"); ADR 0027 is corrected, and the import maps it as ADR 0042 decides.
