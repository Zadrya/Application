# 17. Curve model

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

The timeline draws an intensity curve per ingestion from the onset, come-up, peak and offset of the route, with a height proportional to the dose relative to the common range, shading for duration uncertainty, time ranges drawn as an infusion, a drag gesture that reads the percentage of peak and the equivalent dose, planned redoses dashed, and only a marker, with the reason, when duration data is missing (docs/SPEC.md, "Timeline"; UC-02; UC-04). The interaction window and the redose alert need to know when an ingestion's effects, and its offset, start and end. The spec leaves the formulas open.

The dataset gives each phase as a range in minutes with either bound optional. Of the bundled routes with durations, 198 have all four phases, 186 miss one of them but have a total, and 10 have neither.

PsychonautWiki Journal v11.11 (GPL-3.0-or-later; <https://github.com/isaakhanimann/psychonautwiki-journal-android>, commit 73f013752cea2f05558c1ed091cdccd3dfcde62b) has a timeline model, in `ui/tabs/journal/experience/timeline/` and `RoaDose.kt`. This ADR reuses parts of its algorithm, credited in `NOTICE`.

## Decision

The model is pure data in `lib/features/substances/domain/curve/`: piecewise linear functions of minutes after the earliest ingestion, no painting. `SubstanceTimeline.build` takes the ingestions of one substance by one route and the dataset entry of that route.

- **Shape.** One ingestion taken at once is a trapezoid: zero during the onset, a straight rise over the come-up, flat over the peak, a straight fall over the offset. Onset and come-up are taken at the middle of their ranges; peak and offset at a dose weight between their minimum and maximum: 0 for threshold and below, 1/4 light, 1/2 common, 3/4 strong, 1 heavy (ADR 0016's classes), the mean of both ends for a range of classes, 1/2 when the dose is unclassified. A missing bound takes the other's value. A come-up or offset of zero minutes is drawn as 0.1 minutes so the curve never jumps.
- **Total only.** When one of the four phases is missing but the total is known, the curve is approximate (`isApproximate`, to be drawn as such): zero during the onset (zero when unknown), a straight rise to the middle of the rest of the total, and a straight fall to zero at its end. The peak is a point and there is no offset start.
- **Missing data.** Otherwise the result is `MissingDurationData` with the ingestions, for the markers, and a reason: `noRouteData` (no dataset entry: a custom route or substance, or a route the substance does not list), `noDurationData` (an entry without durations) or `incompleteDurationData`.
- **Height.** The common reference is the middle of the common range, `(commonMin + strongMin) / 2`, or `commonMin` when `strongMin` is unknown. `relativeDose = dose / reference`, with the dose converted to the dataset's unit by `convertDose` (ADR 0016). The drawn `height` is `relativeDose` capped at 3 common doses (above a heavy dose for nearly every substance), so that a typo cannot flatten every other curve. An unknown dose, a route without a common dose or a unit that does not convert gives no `relativeDose` and a height of 1: the curve shows the timing, and the user sees no strength the data does not support.
- **Infusion.** A time range spreads the dose evenly from start to end: its curve is the single-dose curve convolved with a constant rate, so its value at `t` is the mean of the single-dose curve over `[t - (end - start), t]`. It is computed from the curve's integral, exactly at every point where the convolution changes formula and at 8 samples in between, where it is quadratic (error below 0.001 of the height for the reference cases).
- **Sum.** The curves of the ingestions of one substance and route add up. Different routes are not added: they have different shapes and bioavailabilities.
- **Uncertainty.** Besides the expected curve, the model sums a shortest curve (every phase at its minimum) and a longest one (every phase at its maximum). The shading runs between the pointwise lowest and highest of the three, with a point wherever two cross. This is an approximation: other combinations of minimum and maximum phases could reach slightly outside it.
- **Reading.** `readingAt(t)` gives the expected height, the shading edges, the height as a percentage of the curve's highest point, and the equivalent dose: the sum of each dose, in the dataset's unit (the ingestions' when the route has no doses), times its curve's fraction of its own peak at `t`. It is uncapped, and null when a dose is unknown or does not convert.
- **When effects end.** Measured from the end of a time range, with every phase at its maximum, the conservative choice for both users: `offsetStartAt` is the latest start of the offset (the redose alert, so it never fires early) and `effectsEndAt` the latest end of the offset or of the longest total, whichever is later (so the interaction window never closes early). `afterglowEndAt` adds the longest afterglow when known. The curve gives the same three for all its ingestions: the latest offset start, the latest effects end, and `afterglowEndAt`, the latest of the effects end and every afterglow end. The interaction window runs to that `afterglowEndAt`, since the spec counts after effects (docs/SPEC.md, "Interactions": effects or after effects); without an afterglow it is the effects end. An approximate curve has no offset start. Both the redose alert and the interaction window read a timeline built from the real ingestions only.
- **Planned ingestions** are summed like the others and flagged (`IngestionEffect.isPlanned`, `IntensityCurve.hasPlanned`), so the curve with a planned redose is the resulting curve of UC-04; the caller builds a second timeline from the real ingestions to draw the solid part.

### What comes from PsychonautWiki Journal and what differs

Taken from v11.11: the trapezoid from the four phases (`FullTimelines`), onset and come-up at their middle and peak and offset weighted by the dose (`horizontalWeight` from `getNumDots` / 4), the common reference `(commonMin + strongMin) / 2` and the height `dose / reference` (`RoaDose.averageCommonDose`), the infusion as a convolution of the single-dose curve with a constant rate (`FullTimelines.calculateExpression`), the total-only curve rising to the middle of the total (`TotalTimeline`, `OnsetTotalTimeline`), and adding the curves of one substance and route.

Different here: the classes count `thresholdMin` and ranges of classes (ADR 0016); the height is capped; an unknown dose is drawn at height 1 instead of the mean of the known doses; the infusion is computed from the integral rather than a closed form sampled at 30 points, and always weights peak and offset by the dose; the uncertainty envelope, the equivalent dose, the explicit missing data reasons and the effect end times are new; Journal's other partial curves (onset and come-up only, and so on) are not drawn, and its smoothing of the approximate curves is left to painting.

## Consequences

- Every curve, the drag readout and the end times are tested against hand-worked reference cases (`test/fixtures/substances/intensity_curve.json`) without a device.
- The painter only maps minutes and heights to pixels; it scales all substances to the highest curve and draws `isApproximate` curves and planned ingestions differently.
- A substance whose only durations are partial phases without a total shows markers and the reason; drawing Journal's other partial shapes can be added later without changing the model's interface.
