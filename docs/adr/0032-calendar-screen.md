# 32. Calendar screen

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

The calendar is a "monthly grid with dots per substance (up to 3 plus "+N"), intensity mode, substance and consumer filters, day detail in a bottom sheet, "Today" button, week start by locale" (docs/SPEC.md, Calendar), browsed by swiping between months and tapping a day (UC-07), at 120 Hz (Non-functional requirements) and with color never the only cue (Accessibility). ADR 0021 settles the aggregation (`calendarMonth`), and ADR 0026 the journal reads. The spec does not say how the screen gets each ingestion's end of activity, which colors the dots use while the substance palette ("12 to 16 luminous, colorblind-safe hues") does not exist yet, how intensity is drawn, which day is "today", or what the screen shows when something cannot be read.

## Decision

### Data

- **Reads.** The screen reads only the journal data layer's stream providers (ADR 0026): every ingestion, the experiences, the custom substances and the substance colors, plus the active dataset for durations and the clock and device zone. `calendarSource` gathers the ingestions once per change of the journal or the dataset; `calendarMonthGrid` computes one month per year, month, week start and filter, and Riverpod keeps that result while the page is shown. `build` only reads these results, so swiping a month does no aggregation in a frame that already exists.
- **Active interval.** `calendarActiveUntil` (`lib/features/journal/domain/calendar_screen_rules.dart`) is the Phase 4 adapter that ADR 0021 asks for: the curve model's `effectsEndAt` for a single ingestion when its substance and route have a curve, otherwise the end of a time range or the start of a single instant. Durations that shape no curve, a custom route and a substance outside the dataset take the fallback. Each ingestion gets its own end; the sum of several doses does not move it, because each dose's own end is already the latest, every phase at its maximum (ADR 0017).
- **Dataset that cannot be read.** The calendar still shows the journal, with each dose on the day it started only, and says so above the month: the durations are missing, not the doses.
- **Today** is the date of the clock in the device's zone (`currentDeviceZone`). Until the platform channel answers, or when the time zone database does not know the zone, the system's local time gives the date, so the screen never waits on the channel.

### Failing closed

- A journal read that fails shows a message in words and "Try again" instead of the month, never an empty grid that would read as "nothing logged".
- Rows the data layer skipped are counted above the month ("N entries could not be read and are not shown"), and so are ingestions whose zone was read as `UTC` (`ZoneReadAsUtc`). An empty month with skipped rows says "Nothing readable is logged this month", not "Nothing logged". `DeviationDropped` is not reported here: the calendar shows no deviation.
- Days that ADR 0021 places by their UTC date are marked with a question mark, their label says the day may be off, a notice explains it, and the day sheet shows those times as UTC with "time zone unknown". The raw zone text is never shown.
- A custom substance whose name cannot be read is named "Custom substance (name unavailable)", with a notice when the custom substances cannot be read at all.

### Drawing

- **Dots.** `calendarDots` keeps the first three substances of the day, in the order of ADR 0021, and counts the rest as "+N"; a fourth substance is "+1", never a fourth dot. A dot is filled with the substance's stored color (`substance_color`) when there is one, otherwise with the theme's `secondary`, and always ringed in the theme's `outline`, which reaches 3:1 on every surface (`test/core/theme/contrast_test.dart`), so a dot stays visible whatever color the user chose. Colors are not the only cue: each day's semantic label names its date, its substances and how many ingestions started, and the day sheet names every substance.
- **Intensity** writes the number of ingestions that started that day (ADR 0021) in the cell, on a fill from three theme pairs that the contrast test already checks: one ingestion `secondaryContainer`, two `primaryContainer`, three or more `primary`, with their `on` colors. The number is the measure; the fill only helps scanning. The legend says what the number means.
- **Continuations** carry an arrow mark in the cell, "continues an experience from an earlier day" in its label, and "Started on an earlier day" in the sheet; with a filter on, the sheet adds that the filter may hide some of its substances (ADR 0021, Filters).
- **Today** has a ring in `primary`, a bold number and "today" in its label.
- **Week start** comes from `MaterialLocalizations.firstDayOfWeekIndex` (Sunday in US English, Monday in Spanish). Weekday initials above the grid are left out of the semantics, since each day's label names its weekday.
- **Months** are pages of a `PageView` (swipe), with "Previous month" and "Next month" buttons as the alternative to the gesture; "Go to today" jumps back. Moves of more than one month, and every move when the system asks to reduce motion, jump without animation. The month title is a live region.
- **Day sheet.** A modal bottom sheet lists the experiences active that day, by title ("Untitled experience" when blank), each with its ingestions that the filter keeps (planned ones left out), the dose ("about" for an estimate, "Unknown dose" with the unit when none), and the time in the zone it was logged in, with that zone, and with the date when it is not the day shown (ADR 0021, Consequences). Opening an experience from the sheet waits for the experience screen.
- **Text at 200 %.** Each week is a row of cells as tall as its tallest cell, and the dots and "+N" wrap inside a cell instead of overflowing; the page scrolls under the month header.

### Filters

- A sheet of chips per substance (by shown name) and per consumer ("Me" and each companion). A group with nothing selected shows everything in it. Changes apply at once; "Show everything" clears both groups. While a filter is on, the filter button says so, and a notice above the month offers to clear it.
- **Filters are not stored.** They last while the screen is open. Storing them would add a setting that hides data the next time the calendar opens, and the spec does not ask for it.

### Entry point

- The calendar is the route `/journal/calendar`, above the Journal tab. Until the journal list (with its list and calendar switch and the `journal.view` setting of ADR 0026) exists, the Journal tab's placeholder has an app bar button that opens it.

## Consequences

- The substance palette, when the logging slice adds it, needs no change here: stored colors are used as they are, and the outline ring keeps any of them visible.
- The calendar re-reads today only when the screen is built; a screen left open across midnight keeps the old "today" ring until the next rebuild.
- The experience screen (UC-03) should add a link from each experience in the day sheet.
