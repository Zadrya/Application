# 32. Calendar screen

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11
- Amended: 2026-12-12 by ADR 0035 (the entry point below)

## Context

The calendar is a "monthly grid with dots per substance (up to 3 plus "+N"), intensity mode, substance and consumer filters, day detail in a bottom sheet, "Today" button, week start by locale" (docs/SPEC.md, Calendar), browsed by swiping between months and tapping a day (UC-07), at 120 Hz (Non-functional requirements) and with color never the only cue (Accessibility). ADR 0021 settles the aggregation (`calendarMonth`), and ADR 0026 the journal reads. The spec does not say how the screen gets each ingestion's end of activity, which colors the dots use while the substance palette ("12 to 16 luminous, colorblind-safe hues") does not exist yet, how intensity is drawn, which day is "today", or what the screen shows when something cannot be read.

## Decision

### Data

- **Reads.** The screen reads only the journal data layer's stream providers (ADR 0026): every ingestion, the experiences, the custom substances and the substance colors, plus the active dataset for durations and the clock and device zone. `calendarSource` gathers the ingestions once per change of the journal or the dataset.
- **120 Hz.** `calendarMonthGrid` computes one month per year, month, week start and filter, synchronously over a loaded source, so a new page never draws a loading frame; the month `PageView` keeps the months on each side built (`allowImplicitScrolling`), which computes them before a swipe reaches them. `build` only reads these results. The end of activity needs no curve (below), so gathering thousands of ingestions builds none. A widget test with 2000 ingestions checks that a month change shows no progress indicator, gathers nothing again and computes at most the one new neighbouring month.
- **Active interval.** `calendarActiveUntil` (`lib/features/journal/domain/calendar_screen_rules.dart`) is the Phase 4 adapter that ADR 0021 asks for: the last moment taken (the end of a time range, or the start) plus `longestEffectMinutes` of its route, the larger of the sum of the known phases (onset, come-up, peak, offset) and the total, each at the larger of its bounds, without the afterglow. Where the route has a curve this is exactly the curve model's `effectsEndAt` (ADR 0017, every phase at its maximum; the reference cases check both), and where some phases are missing and there is no total it is only as far as the effects are known to reach (Amendment 2026-12-23). Only a route with none of those durations, a custom route and a substance outside the dataset end at the last moment taken. Each ingestion gets its own end; the sum of several doses does not move it, because each dose's own end is already the latest.
- **Dataset that cannot be read.** The calendar still shows the journal, with each dose on the day it started only, and says so above the month: the durations are missing, not the doses.
- **Today** is the date of the clock in the device's zone (`currentDeviceZone`). Until the platform channel answers, when it could only give its UTC fallback (`DeviceZone.isFallback`, which is not the device's zone), or when the time zone database does not know the zone, the system's local time gives the date, so the screen never waits on the channel and never shows the UTC date as today.

### Failing closed

- A journal read that fails shows a message in words and "Try again" instead of the month, never an empty grid that would read as "nothing logged". The day sheet does the same: progress while the journal loads, the failure and "Try again" when it cannot be read, and "Nothing logged this day" only for a day the read found empty. "Try again" reads the ingestion stream, the gathered source and every computed month again.
- When the `timezone` database is not loaded (ADR 0021 makes `main` load it), the month says that the time zone data could not be loaded and asks to restart the app, without a "Try again" that cannot help.
- Rows the data layer skipped are counted above the month ("N entries could not be read and are not shown"), and so are ingestions whose zone was read as `UTC` (`ZoneReadAsUtc`). An empty month with skipped rows says "Nothing readable is logged this month", not "Nothing logged". `DeviationDropped` is not reported here: the calendar shows no deviation.
- Days that ADR 0021 places by their UTC date are marked with a question mark, their label says the day may be off, a notice explains it, and the day sheet shows those times as UTC with "time zone unknown". Ingestions whose zone the data layer read as `UTC` are treated the same way: `calendarMonth` takes their ids (`zoneUnreadable`), places them by their UTC date and flags their days, but does not list a zone for them, since none is known; the sheet never shows their time as a "(UTC)" fact. The raw zone text is never shown.
- An experience whose row cannot be read is named "Experience (title unavailable)", not "Untitled experience" (which is kept for a title the user left blank), and the sheet says that some experiences could not be read.
- A custom substance whose name cannot be read is named "Custom substance …3f9a (name unavailable)", with the last four characters of its id, so that two of them stay apart in the filter and the sheet; a notice says when some names could not be read.

### Drawing

- **Dots.** `calendarDots` keeps the first three substances of the day, in the order of ADR 0021, and counts the rest as "+N"; a fourth substance is "+1", never a fourth dot. A dot is filled with the substance's stored color (`substance_color`, as docs/adr/0066-substance-colors.md draws it in each theme) when there is one, otherwise empty, and always ringed in the theme's `outline`, which reaches 3:1 on every surface (`test/core/theme/contrast_test.dart`), so a dot stays visible whatever color the user chose. Colors are not the only cue: each day's semantic label names its date, its substances and how many ingestions started, and the day sheet names every substance.
- **Intensity** writes the number of ingestions that started that day (ADR 0021) in the cell, on a fill from three theme pairs that the contrast test already checks: one ingestion `secondaryContainer`, two `primaryContainer`, three or more `primary`, with their `on` colors. The number is the measure; the fill only helps scanning. The legend says what the number means.
- **Continuations** carry an arrow mark in the cell, "continues an experience from an earlier day" in its label, and "Started on an earlier day" in the sheet; with a filter on, the sheet adds that the filter may hide some of its substances (ADR 0021, Filters).
- **Today** has a ring, a bold number and "today" in its label. The ring is `primary` on the page surface, and on an intensity fill it takes the fill's text color (`onSecondaryContainer`, `onPrimaryContainer`, `onPrimary`), which the contrast test checks against that fill.
- **Week start** follows the device's locale, language and region, not the app's language: the first entry of `PlatformDispatcher.locales`, looked up in intl's CLDR data (`DateSymbols.FIRSTDAYOFWEEK`), then in its language alone when intl has no entry for the region, and Monday (ISO 8601) when it knows neither. So en-GB starts on Monday and es-MX on Sunday, although the app is only in English and Spanish. The screen watches the device's locales (`platformLocalesProvider`, `lib/core/platform/`, updated on `didChangeLocales`), so a change of region within one language, which leaves the app's locale as it is (en-US to en-GB), still moves the week start. The weekday initials above the grid are in the app's language and left out of the semantics, since each day's label names its weekday.
- **Tap targets.** The whole cell is the tap target; its 2 dp inset is drawn inside the ink well. A cell is at least 56 dp tall, and with 4 dp of side padding each of the seven columns is 50 dp wide on a 360 dp phone, where the tap target guideline is tested. On a 320 dp phone a column is 44.6 dp: above the 44 pt of Apple's guidelines but below Android's 48 dp. Seven columns cannot reach 48 dp there without dropping the page padding to nothing (45.7 dp, still short), so the grid keeps its layout; every day stays a separate target, and the screen reader labels and the previous and next month buttons (48 dp) do not depend on the cell width.
- **Months** are pages of a `PageView` (swipe), with "Previous month" and "Next month" buttons as the alternative to the gesture; "Go to today" jumps back. Moves of more than one month, and every move when the system asks to reduce motion, jump without animation. The month title is a live region.
- **Day sheet.** A modal bottom sheet lists the experiences active that day, by title ("Untitled experience" when blank), each with its ingestions that the filter keeps (planned ones left out), the dose in the words of the experience screen (one function, `doseText`; a dose in a custom unit is "2 × Pill", never the count with the base unit, ADR 0027), and the time in the zone it was logged in, with that zone, and with the date when it is not the day shown (ADR 0021, Consequences). "Open the experience" closes the sheet and opens that experience above the calendar, so Back returns to the month; an experience whose row cannot be read has no button (added 2026-12-27).
- **Text at 200 %.** Each week is a row of cells as tall as its tallest cell, and the dots and "+N" wrap inside a cell instead of overflowing; the page scrolls under the month header.

### Filters

- A sheet of chips per substance (by shown name) and per consumer ("Me" and each companion, with the spelling of the journal's companions list, ADR 0038). The day sheet applies the same `CalendarFilter.shows` as the aggregation. A group with nothing selected shows everything in it. Changes apply at once; "Show everything" clears both groups. While a filter is on, the filter button says so, and a notice above the month offers to clear it.
- **Filters are not stored.** They last while the screen is open. Storing them would add a setting that hides data the next time the calendar opens, and the spec does not ask for it.

### Entry point

- The calendar is the route `/journal/calendar`, above the Journal tab. Until the journal list (with its list and calendar switch and the `journal.view` setting of ADR 0026) exists, the Journal tab's placeholder has an app bar button that opens it. Amended by ADR 0035: the journal list keeps that app bar button as the switch to the calendar, which stays a pushed screen, and does not read `journal.view`.
- Amended 2026-12-12: the calendar has the same floating "+" button as the journal list (docs/SPEC.md, Journal: "+" from any Journal view). It pushes the logging form (`/journal/log`) above the calendar, so saving or leaving the form returns to the calendar; the route passes it as `onLog`. The month page leaves room under its last row so the button never covers a day.

## Consequences

- The substance palette came later (docs/adr/0066-substance-colors.md), with a legend of the classes under the grid. The outline ring keeps every color visible, also one from a file.
- The calendar re-reads today only when the screen is built; a screen left open across midnight keeps the old "today" ring until the next rebuild.
- The experience screen (UC-03) should add a link from each experience in the day sheet (done: see Day sheet).

## Amendment 2026-12-23: effects whose end is not known

### Context

This ADR said that a dose whose known phases shape no curve "still ends late". It does not: with phases missing and no total, their sum is the shortest the effects can be (ADR 0017, Amendment 2026-12-23). Datura, oral, taken at 15:00 is on that day only, by an onset and a come-up of 4 h, although its effects can go on into the next day. The interaction check and the redose suggestion count such effects as 24 h (ADR 0019, ADR 0036).

### Decision

- The calendar does not take the 24 h over. It is a record, and a day it marks rests on durations the dataset gives. With 24 h, every dose of the ten bundled routes without a known end would continue on the next day, Sufentanil by injection (12 minutes of known effects) included, while a dose without any duration data stays on its own day (ADR 0021). A guessed day would be a false entry in the diary.
- An unknown end therefore shows the days the known phases reach: never fewer than a dose without durations, and never fewer than before this amendment. The effects can reach later days that it does not show.
- Since ADR 0017, Amendment 2026-12-24, the end is not known either on the 18 bundled routes that miss a phase and whose known phases outlast the total, so the lower bound applies to 28 routes, not only to the ten above; the days they show do not change.
- Nothing that protects the user may read `calendarActiveUntil` as the time a dose is over: the interaction check and the redose suggestion read `activeEndOf`, the reminder planner reads `EffectDuration.assumedMinutes`, and anything else asks `EffectDuration.isEndKnown` first.

### Consequences

- No day of the calendar changes. A dose of these routes can still miss a day that its effects reached; the calendar does not say so, and a line in the day sheet could.
