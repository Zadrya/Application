# 33. Stats and tolerance screens

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

UC-08 asks to "choose a period and a substance; frequency, total dose and estimated tolerance charts". The rules are already decided: stats in docs/adr/0022-stats.md, the tolerance model in docs/adr/0020-tolerance-model.md, the date of an ingestion in docs/adr/0021-calendar-aggregation.md, and the journal reads in docs/adr/0026-journal-data-layer.md. The spec's stack names fl\_chart for the charts. What is left is how the screens read the journal, which date is "today", what the charts draw, how they are made accessible, and how the warnings of ADR 0020 and 0022 appear.

## Decision

### Reading

- The screens read through `statsSourcesProvider` (`lib/features/stats/application/`): the journal reads (every ingestion, the custom substances and units, the companions, the active dataset) in `statsJournalProvider`, apart from the clock and the device zone, all from the existing providers. If any of them fails, also after the stats were shown, the screens show a read error and nothing else: never stats or tolerance built from part of the journal.
- "Now" is not frozen while the tab stays alive: `currentTimeProvider` (`lib/core/time/time_providers.dart`) reads the clock at once and again every minute, without reading the journal again, and when the app or the tab is shown again. It stops while the app is in the background or no screen that watches it is shown. The screens read the device zone again when the app resumes.
- The overview and each tolerance estimate are computed once per input (`statsOverviewViewProvider`, `statsToleranceViewProvider`), not at every rebuild.
- The `ReadProblem`s of the three journal reads are counted and shown above the stats and on the substance and class screens ("N journal entries could not be read as stored"), never dropped.
- An ingestion is placed on the date of its start in the zone it was logged in, the calendar's rule. A zone the `timezone` database does not know places it on its UTC date, and the overview says how many counted doses were placed that way.
- Today is the date of the clock's instant in the device zone. When the device zone could not be read (the `UTC` fallback) or the `timezone` database does not know it, today is the UTC date and every stats screen says so; the times the tolerance screens give are then marked "(UTC)".
- On the substance screen, a history time whose zone is not known is shown in UTC, marked "(UTC)", and a notice counts those doses.
- Companion names follow the one consumer name rule (ADR 0038): blank names are left out, and the case and whitespace variants of one name are one companion, in the picker and in the filter, shown with the spelling of the journal's companions list (counted over every row of the journal).
- The week start comes from the locale (`MaterialLocalizations.firstDayOfWeekIndex`), the calendar grid's input.

### Overview

- Four period chips (30 days, 26 weeks, 12 months, year), which wrap at 200 % text. The calendar year steps between the year of the consumer's first dose and the current year. The current year's chart ends at the current month, so no future month is drawn.
- The consumer filter offers "You" and each companion, one at a time; it is shown only when there are companions. There is no "everyone" (ADR 0020, 0022).
- One card per substance, in the domain's order (by frequency, then reference), with no rank, score or badge: the dose count, the days and experiences, every total as ADR 0022 builds it, and a bar chart.
- The first bar chart draws the **frequency** (doses per bar). Then one **total-dose** chart per total unit, as ADR 0022 builds the totals per bar (mass doses in one shared mass unit, every other unit and every custom unit apart): units are never mixed on one axis. Under a bar, "?" marks doses of unknown amount (counted, not added) and "≈" a total that includes estimates; a legend under the chart explains each mark it uses, and the summary counts those bars.
- The bar that holds today is drawn outlined and dashed instead of filled, even at 0 (then as a short outline), its label in the axis, the summary and the table says "(in progress)", and a note says it is not comparable with the full bars. A past calendar year has no such bar.
- A total names its unit; a custom unit total is the stored amount followed by the custom unit's name and "(custom unit)", never converted or added to a mass (ADR 0016, 0022; as PR #52 stores it, the amount is the count of custom units). A custom unit that cannot be found is named as such. A unit whose doses are all unknown says "unknown amount", unknown doses are listed next to the total ("plus N doses of unknown amount, not added"), and a total with an estimate says so.
- A substance reference that is neither in the dataset nor a custom substance is shown as "Unknown substance".
- A note under the period picker says the figures describe what was logged and are not a limit, a target or a safe amount.

### Substance and class screens

- `/stats/substance/<ref>?consumer=<name>`: the estimated tolerance of the substance (ADR 0020), its cross-tolerance classes, and its history.
- The history is newest first, each dose with its date and time in its own zone, its dose (or "unknown dose", or "(estimate)"), its route, and the time since the previous dose in days and hours, hours and minutes, or minutes. The oldest says "first logged dose". A note says the interval is a record, not a redose timer.
- `/stats/class/<groupId>?consumer=<name>`: the estimate of one cross-tolerance class, every member's doses with their own times.

### Tolerance chart

- A line chart of the unrecovered share from 30 days before now to the latest longest-zero time of the counted doses, at least 7 and at most 180 days ahead (the list of windows below it is complete).
- The points are 240 evenly spaced samples plus every breakpoint of the model (a step up just before each dose), each the model's own `unrecoveredAt` at that instant. Between two points the line is straight, so it can cut a corner of the model between samples; the values at the points, the current value and the windows list are exact.
- Doses whose longest zero time is before the start of the chart are left out of it: they add nothing to any point.
- For a substance, the solid line counts its own doses; when a class member with times was taken, a dashed line also counts the cross contributions. The legend draws both patterns, so the lines differ by more than color.
- The "recovery time uncertain" windows are shaded and their legend says "assume no tolerance"; with a cross line, the windows of the substance's own doses are shaded too, so a cross window never hides their uncertainty. The edges of a shaded span are drawn in the outline color, which reaches 3:1; a dotted vertical line marks now.
- Next to every chart: "an estimate of recovery ... it ignores the dose and the tolerance that builds with repeated use ... not a measurement", the warning that tolerance may be lower than shown, especially to opioids and depressants, and never to take a higher dose to make up for it; the dataset's build-up wording of every counted substance, per substance name (on the class screen and for the cross line too); the cross-tolerance explanation (often an overestimate, never protection) when cross doses or a class are shown; and how many doses of class members were not counted.
- The current value of a substance counts its own doses only: "Now, from its own doses: N % not yet recovered (estimate)", and 0 reads "no estimated tolerance. This does not make any dose safe". When cross doses are shown, a separate line gives "with cross-tolerance from its classes: N %". A class counts the doses of all its members: "Now: N % not yet recovered (estimate)". `NoToleranceData` shows "No data ... That does not mean there is no tolerance", never a chart at zero; a class the dataset does not have says so in its own words.
- The windows are listed in text (own doses, then with cross-tolerance), with dates in the device zone.

### Accessibility

- Every chart is one semantics node with a summary (bars and their range, highest bar, marked bars, or the chart's dates), and its painted content is excluded. A total chart in which no bar has a dose of known amount (a known dose of 0 counts as known) names no highest bar ("No bar has a known amount", amended 2026-12-12): "Highest bar: 0 mg" would read as an amount. Its axis then shows only the zero line (the same condition decides the summary and the axis), with no top value and no top grid line, so the outlined stubs never read against a scale. One "show as a table" toggle per card replaces the frequency and total charts with every bar's label, dose count and totals; the tolerance chart's windows list is its text equivalent.
- Numbers use the tabular figure styles; colors are only scheme roles (primary, secondary, outline, surface containers). `contrast_test.dart` checks 3:1 for the marks: the bars and the in-progress outline on the card, the solid and dashed tolerance lines and the "now" line on the page and on the shading, and the outline of the shaded spans.
- No touch tooltips: every value they would give is in the table or the list.

### fl\_chart

fl\_chart 1.3.2 (MIT) and its new transitive package equatable 3.0.0 (MIT) draw on the canvas only: no `dart:io`, no network image, no platform channel, no telemetry. Both get a pinned license exception (ADR 0005), because GitHub's dependency graph reports no license for equatable and a lowercase id for MIT pub packages.

## Consequences

- A future "everyone" view or a custom unit converted into a mass need a new decision; the last waits for the application layer to resolve custom units (ADR 0016, 0022).
- If GitHub ever reports a valid SPDX id for fl\_chart or equatable, the exceptions can be removed with their pins.
- `docs/domain-rules.md` gains no row: this slice adds no domain rule. Its tests are in `test/features/stats/application/` and `test/features/stats/presentation/`.
