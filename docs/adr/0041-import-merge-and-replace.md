# 41. Import: merge, replace and duplicates

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12; the duplicate rule decided by the owner, 2026-12-16)
- Date: 2026-12-22

## Context

UC-12 previews an import with its counts and then merges it or replaces the journal, "duplicates when merging (same id, or same substance, time and dose)" being an edge case (docs/SPEC.md). ADR 0048 gives every format as one `IncomingJournal`, and ADR 0042 gives the records of a PsychonautWiki Journal file ids that stay the same from one export to the next. Left open: what counts as the same dose, which version wins, what happens to the experience around a duplicate, to references, and to two records that match one.

The owner decided on 2026-12-16 that an ingestion is a duplicate when it has the same id, or the same substance, start (to the millisecond), dose and person, and that both are kept when unsure: a repeated dose is safer than a lost one. This ADR applies that to every kind of record.

## Decision

`planImport` (`lib/features/backup/domain/plan_import.dart`) is pure. It takes the device's journal, as the export reads it (`ExportDocument`), the file and the mode, and returns an `ImportPlan`: what to insert, with every reference already pointing to the device's ids, and the counts. The preview shows the plan and the write applies it, so they cannot disagree. Every match is a hash lookup, so the time grows with the number of records.

### Merge

A merge only adds. No row on the device is changed or deleted, except `sort_at` of an experience that gains an ingestion (ADR 0018). Every record of the file is counted once: inserted, already here, or a conflict where the device's version is kept.

### Same id

The device's record is kept. Equal content is "already here", other content is a conflict. `sortAt` (computed), the spelling of a person's name (ADR 0038) and the switch of a reminder are not compared. An ingestion that refers to a substance or a unit that differs is not a conflict for that alone: it is counted once, at the substance or unit.

### Ingestions

Without the id on the device, an ingestion is a duplicate when all of these are equal:

- the substance, after custom substances are matched (below); a name must be equal as written;
- the start, to the millisecond;
- the dose, with its unit. Masses compare as masses (100 µg is 0.1 mg), any other unit as written, and values are rounded to 15 significant digits (ADR 0016). Two unknown doses are equal, whatever their unit; an unknown dose never equals a known one. A count of custom units equals only a count of the same unit: two pills are not two milligrams, nor the milligrams they hold;
- the person (`consumerKey`, ADR 0038).

The route, the end, the estimate, the zone, the stomach and the notes are not part of the rule. When one differs, the device's version is kept and it counts as a conflict.

### One for one

A record on the device stands for at most one record of the file. Ids are matched first, and a record matched by id is not matched again by content. Among records with the same dose, the most alike are paired first: every other field equal, then the route, end and estimate, then the route, then any. So a dose taken by another route is never the one left out while its equal is added, and the order of the file does not matter: what is still tied goes by id. So two equal doses in the file and one on the device give two: the user logged two. Duplicates inside the file are all kept, for the same reason. Ratings and timed notes are paired in the same way within their experience: a timed note first with one of the same color and timeline switch, then of the same color, then any, so a color is never the one left out while its equal is added. Custom substances and units are one for one too, but in the order of the file (below).

### Planned doses

A planned dose does not count in any total or check, so it must not hide a taken one.

- A dose the file has as taken never matches by content one the device only plans: both are kept.
- A dose the file plans matches the same planned dose, else the same taken one. Taken doses are matched first.
- With the same id, planned here and taken in the file, the device's row is kept like any conflict, and the plan carries the notice `plannedHereTakenInFile` with the ids of those rows on the device, so that the preview can name them. This is common: a future PsychonautWiki Journal dose is imported as planned (ADR 0042) and a later export has it in the past. The preview must say that these doses do not count until they are marked as taken.
- An ingestion of a Zadrya file in the future that is not marked as planned (a clock that was wrong) stays taken: calling it planned would drop it from every total.

### Experiences

An experience of the file goes into:

1. the experience with its id;
2. else the one that holds most of its duplicate ingestions. A dose the device has in several experiences is matched, among equally alike ones, in the one that the experience's other doses point to; when they point nowhere, in the first. On a tie the one created first, then the smallest id: neither changes with an import, as the sort time does;
3. else it is new.

Its other ingestions, ratings and notes go with it, so an experience that matches two loses nothing. Several experiences of the file may go into one. The title, location, notes and favorite mark on the device stay. When the ids differ, only text the file has and the device lacks, or has otherwise, is a conflict. An experience without ingestions is added.

### Ratings and timed notes

By id, else within the experience they go into: a rating by time and option, a timed note by time and text. Another color or timeline switch is a conflict.

### Custom substances and units

- A custom substance matches by id, else by name (ignoring case and repeated white space) and units. The name alone is not enough: a dose per unit is counted in the substance's units, so joining "Tea" in mg to "Tea" in g would misread it a thousand times.
- A custom unit matches by id, else by substance, name, unit, dose per unit and estimate flag.
- References follow the match.
- When the device or the file has several custom substances of one name and units, or several equal custom units, which one pairs with which depends on the order of the file, and so does which of their doses are found to be duplicates. It always errs towards keeping both.
- A substance the file only names stays a name, also when the device has a custom substance of that name: the plan has no catalog to tell which of the two is meant, and both doses are kept.

### Copies

A custom unit with the id of one on the device but another substance, dose per unit or estimate flag cannot be used for the file's doses: "2 pills" would become another amount. The app never changes the meaning of a unit in use either (ADR 0029). The same holds for a custom substance with other units. When an inserted record uses it, the file's version is added under a new id, with a notice (`customUnitCopied`, `customSubstanceCopied`). When none does, it is a plain conflict. The new id is a UUIDv7 derived from the old id and the values that differ, as in ADR 0042, with its time bits at zero: a creation date the file lacks is filled with the moment of import (ADR 0042) and must not change the id. So importing the file again, at any moment, finds the copy.

### Colors, reminders and settings

- A color on the device wins; a missing one is added.
- Reminders match by id only, and every one is imported switched off, in a replace too (docs/SPEC.md, Reminders and alerts).
- Settings stay the device's in a merge.

### PsychonautWiki Journal files

Values the mapping fills in are not conflicts: the zone, and a unit's missing creation date. Notes additions go with inserted records only. For a record found by id, the device's notes may continue with text after the file's (an earlier import wrote the additions there); an edit that only appends is therefore not counted. For a record merged by content, an addition is a conflict, since it is not written.

### Replace

Everything in the file is inserted as it is, duplicates included, after the device's rows of the same tables are deleted. The plan needs only the number of those rows, so a journal with rows nobody can read can still be replaced by a good backup; those rows are counted on their own (`unreadable`), for the preview to say that they are lost. What the format does not have stays: a PsychonautWiki Journal file leaves reminders and settings (ADR 0048). A Zadrya file's settings take the place of the stored ones, and an absent one goes back to its default (ADR 0040). `onboarding.completed` and `dataset_state` are device state, not in the plan, and the write must keep them.

### The preview

Counts per kind of record, with the rows a replace deletes, notices per kind, and the mapping's issues per kind: never one entry per row, since a file can carry millions. The date range is that of the file, from its first to its last start, planned doses included; an experience without ingestions counts with its sort time.

## Consequences

- Importing a file twice adds no dose, substance, unit, color or reminder the second time. The same holds for ratings and timed notes as long as their experience goes into the same one again, which the first import favors, since it adds doses there; if equal doses in several experiences ever led it elsewhere, a rating or note could be added once more, never lost, and its ingestions, which stay where the first import put them, would be counted as conflicts instead of as already here. Every merge case in `test/fixtures/backup/merge_cases.json` is run twice to check that nothing is added.
- A dose edited on one side (time, amount or person) under another id is kept twice. That overstates a total, the safe direction, and the user can delete one.
- A conflict changes nothing on the device, so an old backup never undoes an edit. The other side is that text only the file has, in a merged experience, is not brought in; the preview counts it.
- The write (S9) applies the plan to the journal it was made from: it must read, plan and write in one transaction, or plan again when the journal changed after the preview.
- A color left by a deleted custom substance is not in the export's read (ADR 0040), so its row can still be there when the plan inserts that color: the write must replace it.
- The device's journal is read as the export reads it, which refuses rows it cannot read. S9 decides what a merge does then; a replace needs the read only for its counts.
