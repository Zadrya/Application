# 31. Timeline painter

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

The experience screen (UC-03) shows a timeline: an intensity curve per ingestion, a "now" line, clock or relative time, shading for duration uncertainty, time ranges drawn as an infusion, a drag gesture that reads the percentage of peak and the equivalent dose, a planned redose dashed, and only a marker, with the reason, when duration data is missing (docs/SPEC.md, "Timeline"). Timed notes are markers on the timeline (docs/SPEC.md, "Experiences"; `timed_note.show_in_timeline`). It must hold 120 Hz: frame build plus raster under 8.3 ms (docs/SPEC.md, "Non-functional requirements"), and it needs goldens in both languages, both themes and both text sizes.

The curve model (ADR 0017) gives the curves, their shading, readings and end times, and says the painter "only maps minutes and heights to pixels; it scales all substances to the highest curve and draws `isApproximate` curves and planned ingestions differently". It leaves open which span of time is shown, the scale, the axis, how the readout treats the part of the effects the curve does not draw, and how the timeline is drawn and read without sight.

## Decision

The layout rules are pure Dart in `lib/features/journal/domain/timeline/`, pinned by `test/fixtures/journal/timeline.json`; the widget is `ExperienceTimeline` in `lib/features/journal/presentation/timeline/`, fed by plain inputs (the series, the current time, the zone and the timed notes), so the experience screen can place it without the widget reading providers.

### Series

- One series per person, substance and route (amended 2026-12-26). Different routes are not added (ADR 0017), and neither are two people: until then a companion's dose was added to the user's curve, which showed the user a strength and an end that were not theirs. People are told apart by `consumerKey` (ADR 0038), so two spellings of a name are one person and no name is the user.
- The user's series come first, also when a companion took theirs earlier, then those of each companion by name, as in the totals. The series of a person are in the order of their earliest ingestion, then by substance and route name; the ingestions of a series by start, then id.
- A companion's series is named with their name, in the journal's spelling, wherever it is named: the legend, the readout, the summary and the spoken reading. The user's own series then says "taken by me" in the same places, as the totals do; without a companion's series, no series names a person. Every series has the same scale (see Scale), so the heights of two people compare as doses, up to the cap of ADR 0017, and only when both doses are known. The curve says of a companion only what the dose and the dataset say, as for the user: it knows nothing of the person.
- Each series holds the timeline of its real ingestions (`actual`, drawn solid, with the shading) and, when any ingestion is planned, the timeline of all of them (`withPlanned`, drawn dashed underneath), as ADR 0017 asks. A series whose ingestions are all planned has no `actual` curve: nothing has happened yet.

### Custom units

Amended 2026-12-12. A dose counted in a custom unit is a count, not an amount (ADR 0027), and the curve model reads it as unknown. The domain has the rule to read it as an amount: before the curves are built, `timelineDose` (`timeline_series.dart`) turns such a dose into the amount in the base unit with `resolveCustomUnitDose`, with its estimate and deviation, when every one of these holds: the custom unit can be read, it belongs to the ingestion's substance, it has a dose per unit, and the substance's custom unit base unit (`customUnitBaseUnit`) is the unit the ingestion was stored in. With the units passed, the readout's equivalent dose, the curve's height and its dose class (the peak and offset weight) use that amount. When any of them fails (a unit that cannot be read or has no dose per unit, a substance with no base unit or a base unit other than the stored one), the dose stays unknown, as before: never the count read as the dose, and never a guess at which amount the unit meant. `buildTimelineSeries` takes the custom units and the base unit of each substance; called without them, every such dose stays unknown, the safe side. The experience screen passes them (`experience_body.dart`, amended 2026-12-12): the custom units and, for the base unit, the custom substances, from their reads (empty when a read fails, so the dose then stays unknown), with the catalog's dose units of the substance's routes; the series are built again when any of these change.

### Window

- The window runs from the earliest ingestion (or note) to the latest of every ingestion's start and end, every curve's drawn end and every curve's `effectsEndAt`. It never ends at the expected end of the effects: the conservative end of ADR 0017 is always on screen, also for the approximate routes whose effects outlast the drawn curve (ADR 0017, Amendment 2026-12-11).
- It stretches to reach "now" only when now is within 12 hours of that span (the default grouping window, docs/SPEC.md "Logging an ingestion"), so an ongoing experience shows where now is, and an old one is not squeezed into a corner to reach today. Otherwise the now line is not drawn, and the summary says so.
- It lasts at least two hours, so markers alone (missing data) have room.

### Scale

The top of the plot is the highest upper shading edge of every curve, planned ones included, and at least one common dose. A light dose alone then looks light rather than filling the plot, and the whole shading always fits.

### Axis

- Ticks use the smallest of 15 and 30 minutes, 1, 2, 3, 4, 6 and 12 hours, and 1, 2, 3 and 7 days whose labels fit between the ticks (measured at the current text size, so 200 % text gets fewer ticks, never overlapping labels). The domain function generates the ticks of a given step, or picks the smallest step under a tick count; the widget tries each step in turn against its measured labels.
- Relative time counts from the first ingestion, with ticks on whole steps from it (negative before it, when the window reaches back to now or a note).
- Clock time uses the zone given (the experience's zone, chosen by the caller), with ticks on whole steps of the wall clock from local midnight. A wall time that does not exist in a daylight saving gap gets no tick, and one that happens twice gets one tick each time, labelled with its UTC offset so the two are told apart; the ticks are where the clock was.
- Steps of a day or more fall on the first instant of every so many local days, counted from the first day that starts in the window: midnight, or the end of the gap when midnight is skipped (America/Santiago starts summer time at 00:00), so a skipped midnight neither loses a day's tick nor shifts the ones after it. A day the zone skipped entirely (Pacific/Apia on 2011-12-30) has no instant and no tick.
- The labels must fit the smallest real gap between consecutive ticks on the scene's plot, not the nominal step: around a fall-back change two ticks can be an hour apart on a two-hour step.
- Clock times (labels, readout and summary) carry the date when the window lasts 12 hours or more; a shorter window can cross midnight, but none of its times can be read on the wrong day. Another zone rebuilds the layout and the scene.

### Reading

- The drag readout shows, for each series, the percentage of peak with its shading range as percentages of the same peak, and the equivalent dose (or "unknown" when a dose is unknown or does not convert, ADR 0017). Percentages above zero but below half a percent read "<1 %", and doses below one unit keep two significant digits, so a curve that has not ended never reads zero. The readout sits below the plot, so that its height can change during a drag without moving the plot under the finger, and its figures are tabular.
- Before the first planned ingestion the readout shows only the real curve; from it on it also shows the curve with the plan, as a separate line.
- Each ingestion is checked on its own: from the end of its drawn (longest) shape (that minute included, since it already reads zero) and not after its own `effectsEndAt`, the reading is flagged with that end (`undrawnUntil`, the latest when several ingestions are in that span), and the readout says effects can last until then, instead of an equivalent dose of zero. Checking the whole curve's drawn end is not enough: a second dose keeps the curve drawn far past the first one's shape, and the gap between them would read 0 % unflagged. A drawn zero must never read as "the effects are over" while a conservative end has not passed. The curve with the plan is checked the same way.
- When the end is not known (`IntensityCurve.isEndKnown` is false; ADR 0017, Amendment 2026-12-24), `effectsEndAt` is only a lower bound. The flag then never ends, also when the window stretches past it, and every text says "at least until" and that nobody knows the end.
- A series without a curve shows the reason instead of a reading, with a note that no curve does not mean short or finished effects (missing data is never "safe", ADR 0019, 0020).

### Drawing

- Amended 2026-12-26: a series is drawn in the color of its substance, and another series of the same substance in another shade of it (docs/adr/0066-substance-colors.md, Lines). The rest comes from the color scheme. Every series also carries its number, drawn in a badge at its peak (or on its first marker) and in the legend, so color is never the only cue. Timed notes are drawn in their stored color, as a line of docs/adr/0066-substance-colors.md, and in `onSurfaceVariant` without one (docs/adr/0034-experience-screen.md); the same flag stands next to the text of the note under the plot.
- Real curves are solid; the planned curve is dashed; an approximate curve (ADR 0017, Total only) is dotted and the legend says so. Shading is the series color at low opacity. Each ingestion has a marker on the baseline (filled when real, hollow when planned), a time range a bar from start to end, and a series without a curve a hollow diamond with a vertical dotted line. The series are painted from the last to the first, so that the user's own, which come first, are on top when a companion took the same dose at the same time.
- The now line and its "Now" label are in the text color (`onSurface`), which is no color of the palette; a color from a file can come close to it, and the label tells them apart (amended 2026-12-26: it was a teal, which is a substance color now).
- Each ingestion's undrawn effects (see Reading) are drawn as a dotted segment just above the baseline, in the series color, from the end of its drawn shape to a bracket at its effects end. The legend explains the mark and the summary names the end, so the plot never looks finished while effects can still last. A planned ingestion's span is dashed like the planned curve, with an open bracket, and its legend line and summary say it holds only if the planned dose is taken, so a planned end is never presented like a real one.
- When the end is not known, the segment ends in an arrowhead instead of a bracket (filled for a real ingestion, open for a planned one) and the legend says what it means, so shape and text carry it, never color.

### Performance

- The curves and series are built once when the ingestions change, never per frame (ADR 0017). The widget builds a scene of pixel paths once per size, theme, text scale, locale, mode or input change; the painter only draws cached paths, and its `shouldRepaint` compares the scene by identity.
- The drag cursor is a second painter driven by a `ValueNotifier`, in its own `RepaintBoundary`: a drag repaints a line and a few dots, never the curves. A widget test (`timeline_performance_test.dart`) drags across a timeline of eight series and checks, by counts rather than wall-clock time, that the curve painter never paints again, no scene is rebuilt and the cursor paints at each move.
- Profiling on a device: put the widget on a screen, run `fvm flutter run --profile` on a 120 Hz device and drag across it with the performance overlay or DevTools' Performance view; the frame budget is 8.3 ms build plus raster. There is no 120 Hz device in this environment, so this is left to the Phase 4 checkpoint.

### Accessibility

- A curve's peak time is its first plateau: every point within 1e-12 of the peak, relative to it, so that a sum one binary rounding away from the peak is not cut off (a third of the dose taken on the way down keeps the sum flat until the second dose peaks).
- The plot is one semantics node: its label summarizes the timeline (span, each series with its peak time, when its effects can last until, planned ingestions, the reason for a missing curve, now, and the timed notes), and its value is the current reading. Screen reader users move the reading with the increase and decrease actions, in 15-minute steps, instead of dragging; at the end of a drag the reading is announced.
- The value and the increased and decreased values are built only while semantics are enabled, so a plain drag never formats three readouts per move.

## Consequences

- The experience screen (slice 5) passes `buildTimelineSeries` of its ingestions, the clock's now, the experience's zone and the timed notes, and keeps the series across rebuilds. It can show the timeline as soon as it lands.
- An approximate curve's window often extends well past the drawn triangle, by design.
