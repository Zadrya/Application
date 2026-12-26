# 41. Import: merge, replace and duplicates

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12; the duplicate rule decided by the owner, 2026-12-16; the planned doses taken in the file and the text of merged experiences decided by the owner, 2026-12-22; the setting a replace keeps and the question about similar planned doses decided by the owner, 2026-12-23; hidden substance names in a replace decided by the owner, 2026-12-24)
- Date: 2026-12-23

## Context

UC-12 previews an import with its counts and then merges it or replaces the journal, "duplicates when merging (same id, or same substance, time and dose)" being an edge case (docs/SPEC.md). ADR 0048 gives every format as one `IncomingJournal`, and ADR 0042 gives the records of a PsychonautWiki Journal file ids that stay the same from one export to the next. Left open: what counts as the same dose, which version wins, what happens to the experience around a duplicate, to references, and to two records that match one.

The owner decided on 2026-12-16 that an ingestion is a duplicate when it has the same id, or the same substance, start (to the millisecond), dose and person, and that both are kept when unsure: a repeated dose is safer than a lost one. This ADR applies that to every kind of record.

## Decision

`planImport` (`lib/features/backup/domain/plan_import.dart`) is pure. It takes the device's journal, as the export reads it (`ExportDocument`), the file and the mode, and returns an `ImportPlan`: what to insert, with every reference already pointing to the device's ids, and the counts. The preview shows the plan and the write applies it, so they cannot disagree. Every match is a hash lookup, so the time grows with the number of records.

### Merge

A merge deletes nothing. The only rows on the device it changes are the planned doses the user confirms as taken (Planned doses), the title and notes of an experience another one of the file merges into (Experiences), and `sort_at` of an experience whose ingestions change (ADR 0018). Every record of the file is counted once: inserted, already here, updated, or a conflict where the device's version is kept.

### Same id

The device's record is kept. Equal content is "already here", other content is a conflict. `sortAt` (computed), the spelling of a person's name (ADR 0038) and the switch of a reminder are not compared. An ingestion that refers to a substance or a unit that differs is not a conflict for that alone: it is counted once, at the substance or unit. Nor is an ingestion of the file that only lacks something: its stomach fullness, its end when the start is the same, its notes, or part of the device's notes (Added text). The file has nothing there that the device would be missing.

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

- A dose the file has as taken never matches by content one the device only plans: both are kept, unless the user says that they are the same dose (Similar doses).
- A dose the file plans matches the same planned dose, else the same taken one. Taken doses are matched first.
- With the same id, planned here and taken in the file, the preview asks which of these doses were taken (decided by the owner, 2026-12-22). This is common: a future PsychonautWiki Journal dose is imported as planned (ADR 0042) and a later export has it in the past. The plan lists each one (`plannedHereTakenInFile`) with both versions whole and the custom unit each is counted in, since "2" means nothing without it. The planning takes the ids the user confirmed (`taken`); none are by default, so the first preview asks. An id that is not one of these doses is refused (`NotPlannedHereException`): the user was asked about another journal or file.
- **A confirmed dose becomes the file's version**, because that is the one the user confirms: its start, its dose with its unit and estimate, and also its route, end, stomach fullness, person and zone, which say how it was taken, while the device's only say how it was planned. Keeping the plan's route or person would count the dose as something nobody said was taken. What only the device has stays: the stomach fullness, the end when the start is the same, and the notes; when both have notes, the file's are added after the device's (Added text). The spelling of the same person's name stays, and so does the zone for a PsychonautWiki Journal file, which has none. The dose stays in the experience it has on the device, whose sort time is computed again. The preview should show every field that differs, not only the start and the dose. It counts as updated, and importing the file again finds it already here.
- **The user may have logged the planned dose by hand as well**, when it was taken: confirming the plan then counts one dose twice. The two could also be two doses, so nothing is joined, and confirming keeps both. The question names the taken dose on the device that is equal or similar (below) to the file's version (`takenHere`), and the preview must show it with its dose and time. A dose that is another one of the file is not named. Each equal dose is named once while there are others; after that the nearest one is, so several questions can name the same dose, since any of them can be the one logged by hand. **No named dose does not mean "not logged yet"**: a dose logged by hand an hour later, or one that the file also has, planned or taken, is not named. The question must never be worded as if it were.
- A dose the user does not confirm stays planned, a conflict like any other, with the notice `plannedHereTakenInFile`. The preview must say that these doses do not count until they are marked as taken.
- When the two versions are of different substances the plan does not ask, and only gives the notice: a dose of one is not a dose of the other, and the user who planned the first never confirmed the second.
- An ingestion of a Zadrya file in the future that is not marked as planned (a clock that was wrong) stays taken: calling it planned would drop it from every total.

### Similar doses

A plan is seldom followed to the minute, and the dose that was taken may have been logged elsewhere, under another id. So the preview also asks about a planned dose when the file has a **similar** one as taken (decided by the owner, 2026-12-23; the limits are chosen under the delegated autonomy). Two doses are similar when all of these hold:

- the same substance, after custom substances are matched, and the same person, as for a duplicate;
- starts at most **30 minutes** apart, before or after, the limit included. That covers a plan that starts late or early and a time rounded when it was logged. Longer would take in the next dose of a substance that is often taken again within the hour, and a question that is often wrong gets answered without reading;
- the smaller dose is at least **80 %** of the larger one, the limit included. That covers a scale, a rounding or a last-minute change (100 and 120 mg), and leaves out doses that are clearly others: half, double, one pill against two, or three against four. Masses compare as masses. A count of custom units compares by the amount it holds, so 2 pills of 100 mg are similar to 200 mg; when the unit's dose is not known, only with a count of the same unit;
- both doses are known, or both unknown. Whether a known dose is like an unknown one cannot be told, so both are kept without a question.

The route is not part of the rule: the question shows it when it differs, like every other field. The rule only decides what is **asked**, and it is narrow because two real doses are the likelier case outside it:

- **Nothing is joined without the user's answer.** The box starts clear, and without a confirmation both are kept: the planned dose stays planned, and the file's is added as taken. It then counts as inserted, as before this rule, and the notice `plannedHereTakenInFile` does not count it.
- Only doses that nothing else explains are asked about: a planned one whose id is not in the file and that matches no dose of it, and a taken one of the file that the device does not have, by id or by content.
- They are paired one for one, the nearest in time first, then in dose, then by id, so the order of the file does not matter, and the answers do not change which pairs are asked about.
- **A confirmed one is a match.** It becomes the file's version as above, with the id and the experience it has on the device, and the file's dose is not added. The experience of the file goes where its matches point (Experiences), this one included. Importing the file again finds the dose by its content, already here, or as a conflict when it kept notes of its own that the file's lacks, or when a PsychonautWiki Journal file has an addition for it (PsychonautWiki Journal files); nothing is added again.
- When a taken dose on the device is similar to the file's too, the question names it. The file's dose is added when the box is left clear, so if all three are one dose it counts twice whatever the answer, and the screen says so. That overstates a total, the safe direction, and the user can delete the one the device already had: the copy from the file would come back with the next import of that file.
- The two taken doses alone, without a planned one, are still kept without a question: the rule is about plans.

### Experiences

An experience of the file goes into:

1. the experience with its id;
2. else the one that holds most of its duplicate ingestions. A dose the device has in several experiences is matched, among equally alike ones, in the one that the experience's other doses point to; when they point nowhere, in the first. On a tie the one created first, then the smallest id: neither changes with an import, as the sort time does;
3. else it is new.

Its other ingestions, ratings and notes go with it, so an experience that matches two loses nothing. Several experiences of the file may go into one. An experience without ingestions is added.

With the same id, the title, location, notes and favorite mark on the device stay, also when they are empty: the user may have deleted them. A difference is a conflict.

With another id, the two were logged apart and the file's text would be lost, so it is brought in (decided by the owner, 2026-12-22):

- A title or notes only the file has take the place of the device's when those are blank (`textFilled`).
- When both have a title, or notes, and they differ, the device's stay and the file's are added at the end of the device's notes (`textAdded`): first the title, on one line after a label ("Title: Concert"), then the notes. Text the notes already hold is not added (Added text).
- When several experiences of the file go into one, each brings its text in the order of the file: the first fills, the others are added.
- The experience counts as updated. The preview counts the filled and the added texts, a title and notes each as one, apart from the conflicts.
- The location and the favorite mark on the device stay. One the file has and the device lacks, or a location that differs, is a conflict; the experience is then counted as one, and its text is brought in all the same.

### Ratings and timed notes

By id, else within the experience they go into: a rating by time and option, a timed note by time and text. Another color or timeline switch is a conflict.

### Added text

Text added to notes the device has comes after them, after an empty line; the device's own text stays as it is, to the last space. Notes already hold a text when its lines are in them, whole and one after the other; then it is not added. White space at the ends of a line and around the text is ignored on both sides, so a space nobody sees never repeats a text. So a second import adds nothing, whatever the user wrote before or after it. Text the user edited is no longer the file's, and is added again, once: a repeated text is safer than a lost one. The same goes for a title the user replaced or deleted after an import filled it.

A title is held when a line is the title, alone or after a label and a colon, whatever the label says. The write puts the label in the user's language, as it words the notes additions of a PsychonautWiki Journal file (ADR 0042), so a second import in another language still finds the title. The plan carries the title without a label (`AddedTitle`), since the domain has no user-visible text.

### Custom substances and units

- A custom substance matches by id, else by name (ignoring case and repeated white space) and units. The name alone is not enough: a dose per unit is counted in the substance's units, so joining "Tea" in mg to "Tea" in g would misread it a thousand times.
- A custom unit matches by id, else by substance, name, unit, dose per unit and estimate flag.
- References follow the match.
- When the device or the file has several custom substances of one name and units, or several equal custom units, which one pairs with which depends on the order of the file, and so does which of their doses are found to be duplicates. It always errs towards keeping both.
- A substance the file only names stays a name, also when the device has a custom substance of that name: the plan has no catalog to tell which of the two is meant, and both doses are kept.

### Copies

A custom unit with the id of one on the device but another substance, dose per unit or estimate flag cannot be used for the file's doses: "2 pills" would become another amount. The app never changes the meaning of a unit in use either (ADR 0029). The same holds for a custom substance with other units. When an inserted record or a confirmed dose uses it, the file's version is added under a new id, with a notice (`customUnitCopied`, `customSubstanceCopied`). When none does, it is a plain conflict. The new id is a UUIDv7 derived from the old id and the values that differ, as in ADR 0042, with its time bits at zero: a creation date the file lacks is filled with the moment of import (ADR 0042) and must not change the id. So importing the file again, at any moment, finds the copy.

### Colors, reminders and settings

- A color on the device wins; a missing one is added. A color that Zadrya chose by itself, on either side, is no conflict and gives way to a chosen one (docs/adr/0066-substance-colors.md, Import).
- Reminders match by id only, and every one is imported switched off, in a replace too (docs/SPEC.md, Reminders and alerts). A frequency alert follows its custom substance to the device's, and an added one counts as a record that uses a copy.
- Settings stay the device's in a merge. The import of the first launch has one exception, hidden substance names (docs/adr/0051-onboarding-import.md).

### PsychonautWiki Journal files

Values the mapping fills in are not conflicts: the zone, and a unit's missing creation date. Notes additions go with inserted records and confirmed doses only. For a record found by id, the device's notes may continue with text after the file's (an earlier import wrote the additions there); an edit that only appends is therefore not counted. For a record merged by content, an addition is a conflict, since it is not written.

### Replace

Everything in the file is inserted as it is, duplicates included, after the device's rows of the same tables are deleted. The plan needs only the number of those rows, so a journal with rows nobody can read can still be replaced by a good backup; those rows, and the ones whose experience does not exist, are counted on their own (`unreadable`, ADR 0049), for the preview to say that they are lost. What the format does not have stays: a PsychonautWiki Journal file leaves reminders and settings (ADR 0048). One kind of reminder cannot stay: a frequency alert about a custom substance the file does not have would refer to nothing, and refuse every later export and merge. It is deleted in the same transaction (`reminderDeletes`), and the preview counts it as deleted and says why. An alert whose custom substance the file has too, under the same id, stays as it is. A Zadrya file's settings take the place of the stored ones, and an absent one goes back to its default (ADR 0040), with two exceptions below. `onboarding.completed` and `dataset_state` are device state, not in the plan, and the write must keep them.

**The automatic check for dataset updates stays the device's** (`dataset.updates.enabled`; decided by the owner, 2026-12-23), whatever the file says, also when it says nothing. It is the one setting that opens a network connection by itself, and GitHub then sees the device's IP address (ADR 0046): only the user turns that on, on this device, and a file from another moment or another phone does not, nor does it turn it off. The plan leaves it out of the file's settings, and the write neither deletes nor replaces its row. An export still holds it, so the file format does not change.

**Hidden substance names stay hidden unless the file clearly shows them** (`privacy.hideSubstanceNames`; decided by the owner, 2026-12-24): only a `false` in the file shows them again. A file that says nothing does not put this setting back to its default when the device hides the names, or has a value nobody can understand (docs/adr/0052-substance-names-outside-the-app.md, When a file replaces the journal). The plan holds only what the file says, and the write decides with the device's setting as it is then.

### The preview

Counts per kind of record, with the rows a replace deletes, notices per kind, and the mapping's issues per kind: never one entry per row, since a file can carry millions. The date range is that of the file, from its first to its last start, planned doses included; an experience without ingestions counts with its sort time.

## Consequences

- Importing a file twice adds no dose, substance, unit, color or reminder the second time. The same holds for ratings, timed notes, titles and notes as long as their experience goes into the same one again, which the first import favors, since it adds doses there; if equal doses in several experiences ever led it elsewhere, a rating, a timed note, or the title and notes of the experience could be added once more, never lost, and its ingestions, which stay where the first import put them, would be counted as conflicts instead of as already here. Every merge case in `test/fixtures/backup/merge_cases.json` is run twice to check that nothing is added.
- The words of a notes addition depend on the language (ADR 0042). A planned dose imported in one language and confirmed from a later import in another gets an addition its notes already have once more, in the other language. Comparing without the label, as for a title, is not safe: the label is what tells an original dose of "0 mg" from an original deviation of "0 mg", and the numbers are worded too. A repeated line is safer than a lost one.
- A dose edited on one side (time, amount or person) under another id is kept twice, unless one of the two is only planned here and the user says that they are the same (Similar doses). That overstates a total, the safe direction, and the user can delete one.
- A conflict changes nothing on the device, so an old backup never undoes an edit. The other side is that the location or favorite mark only the file has, in a merged experience, is not brought in; the preview counts it.
- ADR 0049 decides the write: one transaction, a new preview when the journal changed since the one the user confirmed, and what happens to a journal that cannot be read in full.
- A color left by a deleted custom substance is not in the export's read (ADR 0040), so its row can still be there when the plan inserts that color: the write must replace it. The same holds for a frequency alert left by one.
