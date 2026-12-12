# 22. Stats

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

The spec asks for "frequency and total doses per substance over 30 days, 26 weeks, 12 months and calendar year, with a bar chart; per-substance history with time between doses; consumer filter" ("MVP functional scope", "Stats"), and UC-08 lets the user "choose a period and a substance". It does not say where each period starts and ends, what a frequency counts, how doses in different units add up, or on which date an ingestion falls. Calendar aggregation (docs/adr/0021-calendar-aggregation.md) answers the last question for the calendar with the `timezone` package, but that slice is not merged yet, and stats must not depend on it.

## Decision

The rules live in `lib/features/stats/domain/` (pure Dart, docs/adr/0014-domain-layout-and-purity.md). Their reference cases are in a new directory, `test/fixtures/stats/`: `periods.json`, `substance_stats.json` and `dose_history.json`.

### The local date is injected

`substanceStats` takes a `LocalDateOf`, a function from an ingestion to its civil date (midnight UTC of the date). The application layer passes the calendar's rule: the date of the ingestion's start in the zone it was logged in (ADR 0021). So stats and calendar always put an ingestion on the same date, the stats domain needs no time zone database (no `timezone` import), and the tests give each ingestion's date by hand, worked out in the case: a DST week in Europe/Madrid, and the night of 31 December. A date that is not midnight UTC is a programming error and throws an `ArgumentError`. The function gives the date of the ingestion's start, also for a time range: a frequency counts doses taken, and a dose is taken when it starts.

### Periods

Every period is made of whole bars, and its last bar holds today, the user's current civil date, which the caller passes: the domain never reads the clock or the locale. Dates are civil dates as midnight UTC, so bars never meet a DST gap. A period covers `start`, included, to `end`, excluded:

- **Last 30 days**: today and the 29 days before it, one bar a day; `end` is tomorrow.
- **Last 26 weeks**: the week holding today and the 25 before it, one bar a week. Weeks start on `firstWeekday`, the locale's week start, the same input as the calendar grid.
- **Last 12 months**: the month holding today and the 11 before it, one bar a month.
- **Calendar year**: January to December of the chosen year, one bar a month.

The last bar of the first three periods, and the current month of the current year, are still in progress. Bars stay whole rather than ending at today, so that every bar of a chart covers the same length; the screen must mark the current bar as partial and never compare it with full ones as if it were complete. The rest of the current week or month can only hold an ingestion logged in a zone ahead of the user's current one.

### What counts

- **Filters.** Planned ingestions never count: they have not happened. One consumer at a time: `null` for the user (the default) or one companion's name, compared by the one consumer name rule (docs/adr/0038-consumer-names.md), as tolerance compares them (docs/adr/0020-tolerance-model.md). There is no "everyone": a frequency over several bodies describes nobody. An optional substance keeps one substance (UC-08).
- **Frequency** is the number of ingestions, a redose in the same experience included, since each is a dose taken. Each substance also has `dayCount` (distinct local dates) and `experienceCount` (distinct experiences), which are cheap and read differently: five ingestions in one night are not five nights.
- **Totals.** One total per unit, for the period and for each bar:
  - every mass unit adds up into one total, in the smallest mass unit the substance uses in the period, so all bars of a substance share one unit. Doses go through `convertDose` and the sum through `roundDose` of `mass_unit.dart` (docs/adr/0016-dose-classification-and-units.md), so 0.1 g + 0.2 g is 0.3 g. Micrograms are written with the micro sign, as the dataset writes them;
  - any other unit is a total of its own, as written, never converted ("mg THC", "mL");
  - a dose in a custom unit is a total of its own, keyed by unit and custom unit, even when the unit is a mass: resolving custom units is the application layer's job (ADR 0016);
  - an unknown dose is counted (`unknownCount`) next to the total of its unit, never summed as zero; a total with no known dose has no amount;
  - a total that includes an estimate is flagged. Deviations are not combined: that would assume the estimates are independent. An estimate whose dose is unknown does not flag the total: the flag says that a summed dose is an estimate, and that dose is not summed but counted as unknown.
- **Order.** Totals: the mass total first, then by unit, and within one unit the total with no custom unit first, then by custom unit. Substances: by frequency, highest first, then by name; only substances with an ingestion in the period are listed.

### History

`doseHistory` lists one consumer's real ingestions of one substance, over all time, oldest first (by start, then identifier), each with the time since the previous one's start; the first has none. Durations are between instants, so a DST change neither stretches nor shrinks them. Unknown doses are in the history: the time between doses does not depend on the dose.

### Harm reduction framing

Stats describe what was logged. They are never a target, a limit or a "safe frequency". The screen must not rank, score or reward, must not call a count or an interval low, safe or normal, and must show unknown doses and estimates next to every total, so that a total is never read as the whole amount taken. Time between doses is a record, not a redose timer: the safe redose alert belongs to the curve model and its own wording.

## Consequences

- The application layer builds `LocalDateOf` from the calendar's rule once ADR 0021 is merged; until then nothing calls `substanceStats`.
- A substance taken in mg and in a custom unit shows two totals, the honest result until the application layer resolves custom units into masses.
- `test/fixtures/README.md` gets its line for `stats/` at the Phase 3 close-out, to avoid conflicting with the slices still open.
