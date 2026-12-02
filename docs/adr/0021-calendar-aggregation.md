# 21. Calendar aggregation and time zones

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

The calendar is a "monthly grid with dots per substance (up to 3 plus "+N"), intensity mode, substance and consumer filters, [...] week start by locale" ("MVP functional scope", "Calendar"), and UC-07 lists as edge cases an "experience crossing midnight (shown on both days, the second marked as a continuation); DST change; day with many substances". Instants are stored in UTC "alongside the IANA zone identifier at logging time" ("Local data model"). The spec does not say in which zone a day is computed, what "intensity" measures, nor when an experience crosses midnight.

## Decision

`calendarMonth` in `lib/features/journal/domain/calendar_aggregation.dart` is a pure function. It returns a `CalendarMonth`: the days of the grid and the zones it could not resolve. Reference cases are in `test/fixtures/journal/calendar.json`.

- **The zone of a day is the logging zone of each ingestion**, not the user's current zone. A dose taken at 23:30 in Madrid stays on that date when the user later opens the calendar in New York, where it was 17:30. This is what a diary means by "that night", the calendar does not reshuffle when the user travels or the phone changes zone, and the same history always gives the same calendar. It is also why the zone is stored with every instant. An experience whose ingestions were logged in different zones places each ingestion in its own zone.
- **Time zone rules** come from the `timezone` package (IANA database, embedded Dart data, no network), resolved through a `locate` parameter. The default reads the `timezone` database and throws a `StateError` when it was not initialized (otherwise every zone would be unknown). The data layer must initialize the database once at start, from the embedded `package:timezone/data/latest_all.dart`; it serves notifications too. `latest_all` is about 180 KB larger than `latest`, but `latest` leaves out the backward aliases of the IANA database (Asia/Calcutta, Europe/Kiev, US/Eastern, GMT and others), which Android still reports on many devices and imports can carry. IANA never deletes a zone name: a renamed or merged zone stays as such an alias, so with `latest_all` every name a device ever reported resolves. `browser.dart` (which downloads the database over HTTP) and `standalone.dart` (which reads it with `dart:io`) are never imported. `timezone` was already on `tool/dependencies.allowed` and on the domain purity list for notifications, and it adds no transitive package (`http` and `path` are already resolved). Local dates come from the zone's rules at each instant, so DST days of 23 h and 25 h need no special case.
- **Unknown zones.** A zone the database still does not know (not an IANA name at all, for example from a damaged import) is never silently read as UTC. Its ingestions are placed by their UTC date, each day they touch is flagged (`hasUnresolvedZone`), and the month lists the zone (`unresolvedZones`), so the screen can say that those days may be off.
- **Civil dates** are returned as midnight UTC of the date, so stepping through the grid never meets a DST gap.
- **Grid.** Whole weeks from the `firstWeekday` on or before the 1st to the day before the next `firstWeekday` after the last day: four to six weeks. The locale's week start is an input; the domain never reads the locale. Days of the neighbouring months are in the grid with `isInMonth` false and carry their data too.
- **Active interval.** An ingestion is on every date from its start to `activeUntil(ingestion)`, which the caller must always give: there is no silent default. The Phase 4 adapter passes the curve model's `effectsEndAt`, the end of the effects (the afterglow is left out: it widens the interaction window, not the calendar), and, when the dataset has no duration for the substance and route, the end of a time range or the start of a single instant. So a dose taken before midnight also shows on the next day while its effects last; without duration data, a time range that crosses midnight, or an experience with ingestions on both sides of midnight, still does. An `activeUntil` earlier than the start is clamped to the start.
- **Continuation.** An experience on a date later than the date of its earliest ingestion is a continuation there. The earliest ingestion is taken from all the experience's ingestions that happened, before filtering, so a filter never turns a continuation into a start.
- **Substances per day.** The full list, ordered by the start of the first ingestion of each substance active that day; the "up to 3 plus +N" is the screen's job. Experiences are listed in the same way.
- **Intensity** is the number of ingestions that started that day, after the filters. It needs no dataset, so it is total and pure, works for custom substances and unknown doses, and is easy to explain in the legend. A measure from dose classes would hide unknown doses and custom units; it can be added once dose classification exists, as another field.
- **Planned ingestions** are left out: they have not happened (the calendar is a record).
- **Filters.** A set of substances and a set of consumers (null for the user); a null set shows all. An experience is on a day only through ingestions the filter keeps.

## Consequences

- A user who logs in one zone and browses in another sees each ingestion on its own local date; the day detail should show times in the logging zone, with the zone, to match.
- The data layer must initialize the `timezone` database (`latest_all`) once at start, before the calendar or any notification needs it; tests initialize it in `setUpAll`.
- Until the Phase 4 adapter exists, callers pass the end or the start, so a single dose at 23:30 appears only on its own day.
