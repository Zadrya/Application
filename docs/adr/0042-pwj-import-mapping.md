# 42. PsychonautWiki Journal import mapping

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

UC-01 and UC-12 import the JSON file that PsychonautWiki Journal writes ("v11.x and GPL forks"), and the import flow maps "experiences, ingestions, ratings, timed notes, colors, custom substances and units; fields without an equivalent are appended to the notes" (docs/SPEC.md, Import and export). It must reject "a JSON that does not match", which "fixes the original app's bug, which accepted it as an empty journal and wiped the data". `docs/pwj-export-format.md` describes every field of the v11.11 export; its fixtures are in `test/fixtures/backup/pwj/`. The spec does not say how each field maps, what happens to values Zadrya cannot hold, how the time zone is filled, or how identifiers are made. This ADR decides the pure mapping (`lib/features/backup/domain/pwj/`); format detection (S7), the preview and the write (S8, S9) build on it.

## Decision

### Scope: v11.11 only

The file carries no version. Every file is read with v11.11's own reading rules, as v11.11 itself would read it. An export of an older version that lacks a field v11.11 requires (`endTime`, `isDoseAnEstimate`, `unitPlural`) is refused like v11.11 refuses it; a fork's file is read when it holds what v11.11 needs, its extra keys ignored. There is no "tried with a warning" path, because nothing in the file tells versions apart: a refusal names the missing field, and the iOS app's export (not checked, `docs/pwj-export-format.md`, Open questions) gets the same treatment.

### Reading (`pwj_reader.dart`)

- The bytes go through `parseStrictJson` (the dataset's parser): not UTF-8, a byte order mark, a repeated key, a non-finite number or trailing bytes refuse the file as `invalidJson`. v11.11 is laxer here (kotlinx keeps the last repeated key), but none of these occur in a file v11.11 writes.
- **The shape** (`looksLikePwjExport`, for S7): an object without Zadrya's `formatVersion` that is empty (an empty journal exports as `{}`) or has at least one key of `JournalExport`. Anything else is `notPwjExport`, "this is not a PsychonautWiki Journal export", which the import shows apart from a damaged file. v11.11 reads `{"journal": []}` as an empty journal; Zadrya refuses it (the spec's bug fix).
- **Fields** follow v11.11 exactly: unknown keys are ignored; a field with a default takes it when left out; a field without a default is required (`missingField`), even when nullable; `null` only where the field is nullable (`unexpectedNull`). Two defaults are `Instant.now()` (an experience's and a custom unit's `creationDate`): read as "left out", and the mapping picks a fixed value, so the result never depends on the moment of reading.
- **Instants**: any JSON number, truncated toward zero (`decodeDouble().toLong()` in `InstantSerializer.kt`), so `1000.9` is 1000 ms and `-1500.7` is -1500 ms. Outside a Dart `DateTime` (about 275,000 years) it is `instantOutOfRange`.
- **Enums**: routes and colors by constant name, stomach fullness by its exact `serialized` text, all case-sensitive; an unknown one is `unknownValue`, as v11.11 fails the import. The rating option is read by raw value, and an unknown one is four plus, as `ShulginRatingOptionSerializer` does.
- **Stricter than v11.11**: a quoted number or boolean (kotlinx accepts `"40"` for a number) is `wrongType`; v11.11 never writes one. A custom unit id must be a JSON integer within 32 bits (a Kotlin `Int`). Blank text where Zadrya needs a name (an ingestion's substance, a custom unit's substance, name or unit, a custom substance's name or units) is `blankText`: the value types refuse it, and dropping the record instead would lose an ingestion silently. Refusing fails closed: nothing is written.

Every refusal carries the path of the value (`experiences[0].ingestions[2].time`), for logs and tests.

### Identifiers (`pwj_ids.dart`)

Records get UUIDv7s derived from their content. The first 48 bits are the record's own instant (an experience's creation, an ingestion's start, a timed note's creation, a rating's creation or, when it has none, its time, a custom unit's creation; 0 for a custom substance, which has none, and for an instant before 1970). The 74 others come from SHA-256(seed, 0x00, key). The seed is the constant namespace `zadrya/pwj-import/v1` (`PwjIds.import`, used by `mapPwjFile`; tests may pass another), and the key is the JSON of the record's kind, its key fields and its occurrence:

| Record | Key fields |
| --- | --- |
| experience | `creationDate` (null when left out), `sortDate` |
| ingestion | its experience's key, `time`, `substanceName`, `creationDate` |
| rating (timed) | its experience's key, `creationDate`; when `creationDate` is null, its experience's key, `time`, `option` |
| timed note | its experience's key, `creationDate` (required) |
| custom unit | `id`, `creationDate` |
| custom substance | `name` |

The occurrence counts the earlier records of the file with the same kind and key fields, so keys stay unique within a file. Substance colors have no id: their key is the substance ref (`substance_color`'s primary key). Creation dates and `sortDate` never change once v11.11 has stored them (`sortDate` is set once; creation dates are stored, not recomputed). An ingestion's time and substance, and the time and option of a rating without a creation date, can be edited in PsychonautWiki Journal. So:

- the same file always maps to the same ids;
- a newer export of the same journal keeps the ids of the records it still has, whatever was added before or after them;
- a record edited in PsychonautWiki Journal keeps its id while its key fields are unchanged: an experience, a timed note, a custom unit and a rating with a creation date always do, and an ingestion does when only its dose, units, notes or other non-key fields change;
- an ingestion whose time or substance was edited, or a rating without a creation date whose time or option was edited, gets a new id, so a merge sees it as a new record. For ingestions, the merge's second rule (same substance, time and dose, docs/SPEC.md, UC-12) is the only other match, and it does not match an edited time or substance either; ratings have no second rule. Such a record is imported next to the old one, and S8's preview counts it as new.

What a merge does with a record whose id already exists (keep, replace, or ask) is S8's decision. Two different records share an id only with negligible probability (74 bits of SHA-256), and ids still sort roughly by time.

### Mapping (`pwj_mapping.dart`)

| v11.11 | Zadrya | Rule |
| --- | --- | --- |
| experience `title`, `text`, `isFavorite` | `title`, `notes`, `isFavorite` | As is. |
| experience `creationDate` | `createdAt` | When left out, the `sortDate`. |
| experience `sortDate` | `sortAt` | Not kept: `sortAt` is `experienceSortAt` of the mapped ingestions (ADR 0018), the earliest start of those taken. An experience without ingestions keeps the `sortDate` (issue `emptyExperience`): nothing the user wrote is dropped. |
| experience grouping | experience of each ingestion | Kept as in the file, never regrouped. |
| `location.name` | `locationText` | As is. |
| `location.latitude`, `longitude` | notes addition `PwjCoordinates` | No field; appended to the notes. |
| ingestion `substanceName` | `substanceRef` | The catalog's canonical name first, then a custom substance's id, else the name as written (shown as "no data", UC-13). |
| `time`, `endTime` | `startAt`, `endAt` | A range ending before it starts is swapped (`endBeforeStart`): the range covers both instants, so effects end late, never early. |
| (no zone) | `zoneId` (`tz`) | The zone the mapping is given, the device's zone at import. Schema v1 has no "assumed" flag, so the result carries the issue `zoneAssumed` once, for the preview to say so; or `zoneUnknown` instead, when the device's zone could not be read and `zoneId` is the `UTC` fallback, which is never silent (ADR 0026). |
| `administrationRoute` | `route` | The dataset route of the same name in lower case. |
| `dose` | `dose` | Left out is unknown, never zero. Zero or negative is stored as unknown and its value goes to the notes (`PwjOriginalDose`, issue `zeroDose` or `negativeDose`): ADR 0027 refuses a stored zero because it understates every total, curve and tolerance. |
| `isDoseAnEstimate` | `isEstimate` | As is, also without a dose. A deviation without the flag marks the dose an estimate (`deviationMadeEstimate`): a deviation means the amount is uncertain. |
| `estimatedDoseStandardDeviation` | `estimateDeviation` | Kept with its dose. Without a dose, or negative, it goes to the notes (`PwjOriginalDeviation`, `deviationDropped`). |
| `units` | `units` | Left out is empty text. With a custom unit, see below. |
| `notes` | `notes` | Left out is empty text. |
| `stomachFullness` | `stomach` | `empty`, `quarter_full`, `half_full`, `full`, `very_full`: Zadrya's stored vocabulary, the first writer of the column. |
| `consumerName` | `consumerName` | `cleanConsumerName` (ADR 0038): blank is the user; trimmed, inner white space made one space, case kept. The rows join their person when read. |
| `creationDate` of ingestions, ratings, notes | (none) | Dropped: bookkeeping, not something the user wrote. |
| (none) | `isPlanned` | True for an ingestion after the moment of import, with one `futureIngestion` issue each, so the preview can count them: a future time is allowed only as planned (UC-02, ADR 0026). |
| rating with `time` | `ShulginRating` | Option by the same name. |
| rating without `time` | notes addition `PwjOverallRating` | A Zadrya rating needs a time; inventing one would place it on the timeline. Appended to the experience's notes (`overallRating`). |
| timed note `time`, `note`, `isPartOfTimeline` | `at`, `text`, `showInTimeline` | As is. |
| timed note `color`, companion `color` | `colorArgb`, `substance_color` | The dark value of the v11.11 color (`AdaptiveColor.kt`), opaque: Zadrya stores one value, and its identity is the Night direction. |
| `substanceCompanions` | `substance_color` | By the substance's ref; the first color per substance wins, a blank name is skipped (`substanceColorSkipped`). |
| custom substance `name`, `units`, `description` | `CustomSubstance` | The first of a repeated name wins (`customSubstanceRepeated`). One named like a catalog substance is imported, but ingestions of that name refer to the catalog substance (`customSubstanceShadowed`), so its interactions and doses are never hidden (fail closed, ADR 0019). |
| custom unit `name`, `unit`, `isArchived` | `name`, `unit`, `archived` | As is; the first of a repeated id wins (`customUnitRepeated`). |
| custom unit `substanceName` | `substanceRef` | As for ingestions. |
| custom unit `creationDate` | `createdAt` | When left out, the moment of import. |
| custom unit `dose`, `originalUnit` | `dosePerUnit` | Kept only when it is above zero and `originalUnit` is the substance's base unit (`customUnitBaseUnit`, ADR 0027: a custom substance's units, or the one dose unit of every catalog route); otherwise unknown (`customUnitDoseUnknown`), never converted. A per-unit dose in g for a substance dosed in mg would otherwise be read a thousand times too low. |
| custom unit `isEstimate`, `estimatedDoseStandardDeviation` | `isEstimate` | The unit is an estimate when either says so. Zadrya keeps no per-unit deviation, so a deviation is not kept and is reported (`customUnitDeviationDropped`). |
| custom unit `note` | (none) | Dropped, with the issue `customUnitNoteDropped` so the preview names it: a custom unit has no notes. |
| custom unit `unitPlural`, `administrationRoute` | (none) | Dropped: Zadrya's custom units have no plural and apply on every route (ADR 0027). |

**Custom units in ingestions.** v11.11 stores the count as `dose` and the custom unit's own `unit` ("pill") as `units`, with `customUnitId` (`ChooseDoseCustomUnitScreen.kt`). Zadrya's rule (ADR 0027) stores the count as the dose, the base unit as `units` and the link. So a linked ingestion keeps the count, takes the unit's `originalUnit` as `units` and keeps the link, only when that `originalUnit` is the substance's base unit. Otherwise it keeps the raw unit text and drops the link, like a `customUnitId` that matches no unit (`staleCustomUnit`) or a unit of another substance (`customUnitOfAnotherSubstance`), with the issue `customUnitNotInBaseUnit`: the count stays a count of "pill", which converts to nothing, no conversion is guessed, and every linked row's `units` is the base unit.

**Notes additions.** The domain has no user-visible text, so values without a field are returned as typed `PwjNoteAddition`s keyed by the record id (coordinates, an overall rating, an original dose or deviation). The writer words them through the localizations and appends them to the record's notes, in order.

**Issues.** Every change above is a `PwjIssue` with its kind and path, for the preview's counts and for tests. Nothing is dropped without one, except the bookkeeping creation dates, the plural and the route of a custom unit.

**Catalog.** The mapping takes a `PwjCatalog` (a canonical name for a v11.11 name, and the dose units of a catalog substance), so it stays pure and the caller passes the active dataset. (Added 2026-12-22.) `DatasetPwjCatalog` is that dataset. A name is the catalog's only when it is exactly the same: an alias ("Molly") or another case stays as the file has it, or the custom substance of that name keeps its doses. An alias match could turn the user's own record into another substance, and an alias a later dataset adds would give the same dose another substance, so that a second import added it again. The interaction checks resolve aliases and case by themselves (ADR 0019), so no warning is lost. The dose and duration data are not found by an alias, so each dose of a name that is not the catalog's, a custom substance's included, carries the issue `substanceNotInCatalog` for the preview to count. A Zadrya file has no such count: most of its names come from the catalog of the app that wrote it. It can still hold others, from an earlier PsychonautWiki Journal import or another version of the dataset, but its doses were in a Zadrya journal under that name already, so the import changes nothing about them.

**Result.** `PwjMappedJournal` holds the records in the types of the Zadrya export document (ADR 0040, `lib/features/backup/domain/export_document.dart`): `ExportedExperience` (an experience with its ingestions, timed ratings and timed notes), `CustomSubstance`, `CustomUnit` and `ExportedSubstanceColor`, plus the notes additions and the issues. S8 and S9 therefore merge or replace both import formats through one plan. It is not an `ExportDocument`: that needs an export time, an app and dataset version, reminders and settings, which a PsychonautWiki Journal file does not have, and filling them in would invent data (a dataset version the file never named, empty settings that a replace would read as "reset").

## Consequences

- A file v11.11 imports is imported, with three exceptions that fail closed: bytes that are not plain JSON, quoted numbers or booleans, and blank names Zadrya cannot store. A JSON that only v11.11's leniency accepts as an empty journal is refused.
- Every ingestion gets the zone of the import. Times stay exact (instants are UTC); clock times of ingestions logged in another zone are shown in the import zone until edited. The preview must say so.
- Some values change form but none is lost silently: zero and negative doses, orphan deviations, coordinates and overall ratings are moved to the notes; the only values dropped that the user wrote are a custom unit's note and deviation, which the preview names.
- Importing the same file twice, or a newer export of the same journal, gives the same ids to the same records, so a merge can match them by id; records whose key fields changed get new ids and fall to the merge's second rule (same substance, time and dose).
- Unknown rating values read as four plus, as v11.11 does; such a file can only come from an edit or a fork.
- ADR 0027's sentence that v11.11 stores the original unit as `units` was wrong; it is corrected there.
