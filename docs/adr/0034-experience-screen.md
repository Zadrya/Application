# 34. Experience screen

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

UC-03 asks to "view and edit an experience: timeline, ingestions, ratings, timed notes; edit or delete any item with a 5 s undo", and "deleting the last ingestion deletes the experience after confirmation". The plan adds the title, location, notes, favorite and the dose totals. The spec does not say in which zone the times of an experience are shown, what an undo restores, which stored values may be edited, or how the screen reports what it could not read or write. The data layer (ADR 0026) already refuses to empty an experience without confirmation, keeps the sort time (ADR 0018) and reports read problems; the timeline (ADR 0031) takes a zone chosen by its caller.

## Decision

The screen is the typed route `/journal/experience/:id` (`ExperienceRoute`), a child of the Journal branch, so the journal list and the calendar can open it. It reads the experience, its ingestions, ratings and timed notes through the stream providers of `journal_providers.dart`, and shows, from top to bottom: the title (or "Untitled experience"), favorite, location and notes; the timeline; the ingestions; the dose totals; the ratings; the timed notes.

### Zones

- The clock times of the experience (timeline, ratings, notes) are shown in the zone of its first ingestion that happened, by start, then identifier; when none that happened has a zone that can be read, its first planned one (`experienceZoneId`, `lib/features/journal/domain/experience_zone.dart`, cases in `test/fixtures/journal/experience_zone.json`). Planned ingestions come last because they may never happen (ADR 0018, Anchors).
- A zone is unknown when the data layer read it as `UTC` (`ZoneReadAsUtc`) or when the time zone database cannot place it. An unknown zone is never used and never shown as a fact: such an ingestion's time is shown in the experience's zone, labelled "the zone where it was logged is unknown".
- When no ingestion has a known zone, the device's zone is used, with a notice. A fallback device zone (`DeviceZone.isFallback`) is not the device's zone, and neither is a zone read before the read failed: then the system's local time is used, with a notice that says so. Its offset at each instant is the one `DateTime.toLocal` gives there, daylight saving included (`systemClockZone`, `lib/features/journal/presentation/system_clock_zone.dart`, built over the experience's times with a day on either side, once per set of times and system offset rather than at every build, so a change of the system's zone while the app runs builds it again), so the list and the timeline apply the same offsets. Each time is labelled with the abbreviation the system clock had at that instant (CET in winter, CEST in summer), never today's for every time. UTC is never presented as the user's time.
- Each ingestion shows its own time in its own zone, with the zone's name, so an ingestion logged while travelling reads as it was logged.

### What is shown

- Ingestions: time (or time range) with its zone, substance, dose or "Unknown dose", estimate and deviation, route, consumer ("Me" or the companion) and, for a planned ingestion, an icon and "Planned, not taken yet" (the timeline draws it dashed, ADR 0031). A dose in a custom unit is shown as a count of that unit ("2 × Pill"); the timeline reads it as its amount when the unit's dose per unit and the substance's base unit are known, and as unknown otherwise (ADR 0031, Custom units; amended 2026-12-12).
- Dose totals follow ADR 0018 and the rules of ADR 0022: per consumer (me first), substance and unit; mass units add up after conversion, any other unit and each custom unit stay apart; unknown doses are counted next to the total ("plus 1 ingestion of unknown dose, not added") and never added; a total with an estimate is flagged with a text and an icon. Deviations are not combined (ADR 0022: that would assume independent estimates), so the screen shows only the flag. Planned doses are left out; when every ingestion is planned, the screen says there is no total yet.
- Read problems are never dropped: the count of every row skipped or changed in the four reads is shown in a notice. When the custom substances or units cannot be read, or only in part, a notice says that some names may show as an identifier and some doses in their base unit, rather than showing them without a reason.
- Timed notes are marked with an icon in `onSurfaceVariant`, like the timeline's note markers (ADR 0031, Drawing: "timed notes are drawn in `onSurfaceVariant`, not in their stored color"). No marker color is offered: the format keeps a color per note, so a new note stores a fixed one (`newNoteColorArgb`) and an edit writes the stored color back unchanged, but the app never draws it. When the substance palette and its contrast checks arrive (ADR 0031), note colors can be revisited with them. A failed read shows an error and nothing else, rather than a partial experience. An identifier that is not stored (or whose row was skipped) shows "not found", with the problems notice when there are any.

### Edits and undo

- Every change and every delete shows a 5 s snackbar with Undo (`undoDuration` of the logging form); the snackbar then says whether the undo worked. A write that fails shows an error snackbar and the screen keeps what is stored: there is no silent success.
- Details and favorite: the undo writes the previous values back. Ratings and notes: added, edited in a dialog (time picked on the experience's clock; a note's dialog says whether it adds or edits, and refuses an empty text), deleted; the undo of an add deletes the new row, of an edit writes the old values.
- Deletes keep the rows they remove: `JournalUndo` (`lib/features/journal/data/journal_undo.dart`) reads, in the same transaction as the delete, the rows the delete or its cascade takes, exactly as stored (identifiers, creation time, and rows the value types cannot read included), and `restore` inserts them back in one transaction, then sets the sort time of an experience that got an ingestion back. The undo of a delete therefore restores everything the delete removed, with the same identifiers.
- Restoring fails closed: if anything stands in the way (the experience was deleted meanwhile, a row with the same identifier exists, a custom substance or unit the ingestion uses is gone), nothing is restored and the snackbar says the undo failed; the journal shows what is stored. The custom substance has no foreign key, so `restore` checks it as every other write does (`requireSubstance`, `requireCustomUnit`).
- Deleting the last ingestion asks first ("Delete the experience?"), then deletes the experience with its ratings and notes and leaves the screen; the undo, offered on the app's snackbar after leaving, restores the experience and everything it held.
- Ingestions are edited in the logging form (ADR 0027), opened with the ingestion: it is filled in with every value, keeps the ingestion's experience, zone, stomach fullness and planned state (turning a planned dose into a real one is UC-04's), offers the stored route, unit and substance even when the catalog no longer does, runs the interaction check against the other ingestions, and closes with the change written. A dose or deviation whose text is unchanged is written back as stored, never parsed again from its display. Its time is picked on the device's clock like a new log, and the form says so when the device's zone differs from the ingestion's; when the device's zone could not be read, the form says the times are on the device's clock and the ingestion keeps its zone (the fallback is never named as the device's zone).
- A dose that was taken cannot be moved to the future: the form shows an error and does not save, as the data layer would refuse it (`FutureIngestionNotPlanned`); it never turns planned silently. A planned dose stays planned wherever its time moves. The undo writes the previous ingestion back. Moving an ingestion's time keeps it in its experience (ADR 0018, Edits), and the data layer sets the sort time.
- An ingestion that was not read exactly as stored (`ZoneReadAsUtc`, `DeviationDropped`) cannot be edited, only deleted (with the exact undo): saving the form would write the changed value (UTC, or no deviation) as if it had been stored. The ingestion says so.
- An edit whose custom unit cannot be offered (the unit or its base unit is no longer available) cannot be saved: saving without it would change what the dose means.

### Deleting an experience

Amended 2026-12-26, with the owner's approval: until then an experience could only be deleted by deleting its ingestions one by one.

- The app bar has a menu with "Delete experience". It deletes the experience with its ingestions, ratings and timed notes at once and leaves the screen. The journal list does the same with a swipe or a screen reader action (ADR 0035, Swipe to delete); both go through `deleteExperience` (`lib/features/journal/presentation/delete_experience.dart`).
- Nothing is asked. The snackbar offers the undo for 10 s instead of 5 s (`experienceUndoDuration`), as it is the only way back. Deleting the last ingestion from its own menu still asks and has 5 s: there, the loss of the experience is a side effect the user may not expect.
- The undo is that of the other deletes, exact and refused rather than partial, with two additions. An ingestion whose custom substance or unit was already missing when it was deleted (an old import) comes back as it was, and is not a reason to refuse. And no undo of a delete, of an item or of an experience, adds to another journal: an import that replaces the journal changes `AppDatabase.journalGeneration`, and `restore` compares it in its transaction. A replace that fails after its deletes began also ends the undo, which is the safe side. After a merge the undo still works. After a wipe, the undo holds the closed database and fails.
- Of two deletes in a row, only the second can be undone: its snackbar takes the place of the first, and each undo is bound to the rows of its own delete.
- An experience that is gone in the meantime says so, without an undo; a delete that fails says that nothing was deleted.
- The live display, the widgets, the reminders and the planned doses read the journal's streams, so they follow the delete and the undo without a step of their own.

## Consequences

- The screen never presents UTC, a guessed zone or a dropped row as fact, and no write ends in silence.
- The undo of a delete is exact, so a user who undoes a delete finds the item as it was, also when an import wrote rows the app cannot read; it is refused rather than partial when the journal changed meanwhile.
- `LogIngestionScreen` has an edit mode; its tests cover both modes. The planned redose (UC-04) builds on this screen and form in a later slice.
- Ingestions with a read problem can only be deleted until a later slice offers a way to repair them.
