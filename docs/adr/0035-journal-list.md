# 35. Journal list and search

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

The Journal tab is a "list view (experiences, newest first, favorites pinned on top) and calendar view, switchable", with "search by title, notes, substance and location" and a floating "+" button (docs/SPEC.md, Journal). ADR 0026 gives the reads (`JournalRead<T>` with its `ReadProblem`s), ADR 0018 the sort time of an experience, ADR 0025 the catalog search and its folding, and ADR 0032 the calendar, opened from the Journal tab's app bar. The spec does not settle the order of experiences with the same time, how search words combine, which texts count as "notes" and "substance", what an empty query or a blank field does, what a card shows, how rows that cannot be read show up, or what "switchable" means for the calendar.

## Decision

### Sort

- Favorites first, then the later `sort_at` (ADR 0018: the first ingestion that is not planned), then the larger identifier. Identifiers are UUIDv7, so on a tie the experience created later comes first; this is also the order of the data layer's query, so the list never jumps when the domain sorts it again. The same order applies to search results.

### Search

- **Fields.** The experience's title, location and notes, the notes of its ingestions (they are notes the user wrote about it), and the names of its substances: a custom substance by its name; a dataset substance by its stored canonical name and the dataset's aliases (a search for "Molly" finds MDMA). The stored canonical name is always searched, so a dataset that cannot be read loses only the aliases, and the screen says so. Planned ingestions count. Timed notes, ratings and companions' names are not searched: the spec does not ask for them, and the timed notes have no journal-wide read yet.
- **Folding.** Each word of the query and of each field is folded with the catalog search's `foldForSearch` (ADR 0025): lowercase, accents and the dataset's Greek letters to Latin, only letters and digits kept. So "cafe" finds "Café", "nandu" finds "Ñandú", and "2cb" and "2C-B" both find 2C-B. The catalog's typo tolerance is not reused: over free text it would match unrelated words, and a search that finds too much is harder to trust than one that finds exactly what was typed.
- **Words.** The query is split at white space; a word that folds to nothing ("--") is dropped and a repeated word counts once. Every word must match (AND), each in any field, anywhere inside one word of that field ("feine" finds "Caffeine"), never across two words or two fields.
- **Empty query.** A query with no word lists the whole journal in list order.
- **Blank fields** match nothing. The words shown in their place ("Untitled experience", "Custom substance …3f9a (name unavailable)") are not searched: they are not the user's data.
- **Speed.** The index (each experience's folded fields) is built once per change of the journal or the dataset, outside `build`; a key press only scans prepared strings, under a millisecond for 2000 experiences. A domain test bounds it, and a widget test with 2000 experiences checks that typing never shows a progress indicator nor builds the index again.

### Failing closed

- A journal read that fails shows a message and "Try again" instead of the list, never "Nothing logged yet".
- Rows the data layer skipped (experiences, ingestions and custom substances, `SkippedRow`) are counted in a notice above the list: they are not shown and the search cannot find them. While searching, an empty result with skipped rows says that nothing readable matches, not that nothing matches. A custom substance whose name cannot be read is never matched by the search.
- An ingestion whose zone was read as `UTC` (`ZoneReadAsUtc`), or whose zone the time zone database does not know, shows its time as UTC marked "time zone unknown" (the calendar's wording, ADR 0032), never as a UTC fact. `DeviationDropped` is not reported here: the list shows no dose.
- When the dataset cannot be read, a notice says that substances are searched by their stored names only.
- The list never waits for the dataset (amended 2026-12-12): until it is read, the list is built without its aliases, with no notice, since loading is not a failure, and it is built again with them once the dataset arrives. Only a failed read shows the notice.
- When the custom substances cannot be read at all, the list stays: their names show as unavailable (as in the calendar), a notice says so, and the search cannot find them. The notice has a "Try again" button that reads them again (amended 2026-12-12), so a passing failure does not last until the app restarts. Only a failed read of the experiences or the ingestions replaces the list with the failure.
- The failure is checked before the data: in Riverpod 3 an error that follows data keeps the old value, and an outdated list must not hide a failed read.

### Cards

- One card per experience: the title, or "Untitled experience"; the date and time of its first ingestion taken (the sort time, a planned one only when all are planned) in the zone it was logged in, with that zone; its substances, each once in the order first taken, a substance whose every dose is planned marked "(planned)", and a line with the number of planned doses when there are any; a star and the word "Favorite" in its label for a favorite. An experience none of whose ingestions could be read shows "No readable doses" and no time, never a made-up one. The time shown is that of the first readable dose taken, so when the data layer skipped an earlier ingestion it can be later than the experience's `sort_at`, by which the list is ordered; the notice of skipped rows says that something is missing.
- Every mark is a word or a shape as well as a color; each card reads as one sentence to a screen reader. Text at 200 % wraps inside the card.
- **Opening an experience.** The list takes an `onOpenExperience` callback. While the experience screen (UC-03) is not on `main`, the route passes none and cards are not tappable; the experience slice connects it.

### Swipe to delete

Added 2026-12-26, with the owner's approval (ADR 0034, Deleting an experience).

- Swiping a card towards the start of the line (to the left in English and Spanish) uncovers a bin on the error colors. Letting go past half of the card's width deletes the experience, without a question and with a 10 s undo. The bin is a larger filled one while letting go would delete, and an outline otherwise, so the color is not the only cue.
- Only how far the finger went counts, and it has to go further sideways than up or down (amended 2026-12-27). Flutter's `Dismissible` also deletes after a short, fast fling, whatever its threshold, and nothing is asked here, so the list has its own widget (`SwipeToDelete`). A shorter swipe, a short fling, a swipe at 45 degrees or steeper (it may have been meant as a scroll), a swipe flung back and one the system interrupts (a call, the Back gesture) spring back and delete nothing.
- The card leaves, its place closes, and only then is the experience deleted. The list hides it from that moment and not from the next read of the journal, so it never flashes back. A delete that fails shows it again. With reduced motion there is no animation.
- Each card has the screen reader action "Delete experience", and the experience screen has it in its menu, for whoever cannot swipe.
- An experience with ingestions that cannot be read can be deleted like any other: the undo puts back the rows as stored. An experience that cannot be read itself is not in the list, so it cannot be swiped; it is only counted in the notice.

### List and calendar

- The calendar stays a screen pushed above the list from the app bar button, and Back returns to the list: one tap each way, which is what "switchable" asks. A toggle in place would need both views to share one scaffold, its search field and its app bar actions, for no gain in reach. The list is always the tab's root, so the `journal.view` setting of ADR 0026 is not read: restoring the calendar at start would put a pushed screen above a root the user never saw, and Back would then lead somewhere unexpected. The setting stays in the schema for a later toggle if the owner wants one.
- The "+" button is on the list and on the calendar, as the spec asks ("from any Journal view"); both open the logging form. Amended 2026-12-12: the calendar got its button in a follow-up, which pushes the form so that leaving it returns to the calendar (ADR 0032, Entry point).

### State

- The query lasts while the tab keeps the screen; it is not stored, so the journal never opens filtered.

## Consequences

- The experience slice passes a navigation call for `onOpenExperience` in `routes.dart`.
- This amends ADR 0032 (Entry point) and ADR 0026 (`journal.view`), whose notes point here.
- If timed notes or companions should be searched, a journal-wide read of timed notes is needed first.
