# 17. Curve model

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02
- Amended: 2026-12-11, 2026-12-23 and 2026-12-24 (see the amendments at the end)

## Context

The timeline draws an intensity curve per ingestion from the onset, come-up, peak and offset of the route, with a height proportional to the dose relative to the common range, shading for duration uncertainty, time ranges drawn as an infusion, a drag gesture that reads the percentage of peak and the equivalent dose, planned redoses dashed, and only a marker, with the reason, when duration data is missing (docs/SPEC.md, "Timeline"; UC-02; UC-04). The interaction window and the redose alert need to know when an ingestion's effects, and its offset, start and end. The spec leaves the formulas open.

The dataset gives each phase as a range in minutes with either bound optional. Of the bundled routes with durations, 198 have all four phases, 186 miss one of them but have a total, and 10 have neither.

PsychonautWiki Journal v11.11 (GPL-3.0-or-later; <https://github.com/isaakhanimann/psychonautwiki-journal-android>, commit 73f013752cea2f05558c1ed091cdccd3dfcde62b) has a timeline model, in `ui/tabs/journal/experience/timeline/` and `RoaDose.kt`. This ADR reuses parts of its algorithm, credited in `NOTICE`.

## Decision

The model is pure data in `lib/features/substances/domain/curve/`: piecewise linear functions of minutes after the earliest ingestion, no painting. `SubstanceTimeline.build` takes the ingestions of one substance by one route and the dataset entry of that route.

- **Shape.** One ingestion taken at once is a trapezoid: zero during the onset, a straight rise over the come-up, flat over the peak, a straight fall over the offset. Onset and come-up are taken at the middle of their ranges; peak and offset at a dose weight between their minimum and maximum: 0 for threshold and below, 1/4 light, 1/2 common, 3/4 strong, 1 heavy (ADR 0016's classes), the mean of both ends for a range of classes, 1/2 when the dose is unclassified. A missing bound takes the other's value, and reversed bounds (which the dataset validation should refuse) are read in order, so they never end the effects early. A come-up or offset of zero minutes is drawn as 0.1 minutes so the curve never jumps.
- **Total only.** When one of the four phases is missing but the total is known, the curve is approximate (`isApproximate`, to be drawn as such): zero during the onset (zero when unknown), a straight rise to the middle of the rest of the total, and a straight fall to zero at its end. The peak is a point and there is no offset start. When the onset lasts as long as the total (the middle of the onset against the shortest total, or the longest onset against the longest total), there is no time left for effects: the result is `incompleteDurationData`, not a spike.
- **Missing data.** Otherwise the result is `MissingDurationData` with the ingestions, for the markers, and a reason: `noRouteData` (no dataset entry: a custom route or substance, or a route the substance does not list), `noDurationData` (an entry without durations) or `incompleteDurationData`.
- **Height.** The common reference is the middle of the common range, `(commonMin + strongMin) / 2`, or `commonMin` when `strongMin` is unknown. `relativeDose = dose / reference`, with the dose converted to the dataset's unit by `convertDose` (ADR 0016). The drawn `height` is `relativeDose` capped at 3 common doses (above a heavy dose for nearly every substance), so that a typo cannot flatten every other curve. An unknown dose, a route without a common dose or a unit that does not convert gives no `relativeDose` and a height of 1: the curve shows the timing, and the user sees no strength the data does not support.
- **Infusion.** A time range spreads the dose evenly from start to end: its curve is the single-dose curve convolved with a constant rate, so its value at `t` is the mean of the single-dose curve over `[t - (end - start), t]`. It is computed from the curve's integral, exactly at every point where the convolution changes formula and at 8 samples in between, where it is quadratic (error below 0.001 of the height for the reference cases).
- **Sum.** The curves of the ingestions of one person, substance and route add up. Different routes are not added: they have different shapes and bioavailabilities. Doses of different people are never added (stated 2026-12-26); the caller keeps them apart (ADR 0031, Series).
- **Uncertainty.** Besides the expected curve, the model sums a shortest curve (every phase at its minimum) and a longest one (every phase at its maximum). The shading runs between the pointwise lowest and highest of the three, with a point wherever two cross. This is an approximation: other combinations of minimum and maximum phases could reach slightly outside it.
- **Reading.** `readingAt(t)` gives the expected height, the shading edges, the height as a percentage of the curve's highest point, and the equivalent dose: the sum of each dose, in the dataset's unit (the ingestions' when the route has no doses), times its curve's value at `t` as a fraction of the peak the same dose reaches taken at once (a time range never reaches it). It is uncapped, and null when a dose is unknown or does not convert.
- **When effects end.** Measured from the end of a time range, with every phase at its maximum, the conservative choice for both users: `offsetStartAt` is the latest start of the offset (the redose alert, so it never fires early) and `effectsEndAt` the latest end of the offset or of the longest total, whichever is later (so the interaction window never closes early). `afterglowEndAt` adds the longest afterglow when known. The curve gives the same three for all its ingestions: the latest offset start, the latest effects end, and `afterglowEndAt`, the latest of the effects end and every afterglow end. The interaction window runs to that `afterglowEndAt`, since the spec counts after effects (docs/SPEC.md, "Interactions": effects or after effects); without an afterglow it is the effects end. An approximate curve has no offset start; its redose time (`redoseAt`) falls back to the end of the longest total, which is later than any real offset start, so the alert is late rather than early. Both the redose alert and the interaction window read a timeline built from the real ingestions only.
- **Planned ingestions** are summed like the others and flagged (`IngestionEffect.isPlanned`, `IntensityCurve.hasPlanned`), so the curve with a planned redose is the resulting curve of UC-04; the caller builds a second timeline from the real ingestions to draw the solid part.

### What comes from PsychonautWiki Journal and what differs

Taken from v11.11: the trapezoid from the four phases (`FullTimelines`), onset and come-up at their middle and peak and offset weighted by the dose (`horizontalWeight` from `getNumDots` / 4), the common reference `(commonMin + strongMin) / 2` and the height `dose / reference` (`RoaDose.averageCommonDose`), the infusion as a convolution of the single-dose curve with a constant rate (`FullTimelines.calculateExpression`), the total-only curve rising to the middle of the total (`TotalTimeline`, `OnsetTotalTimeline`), and adding the curves of one substance and route.

Different here: the classes count `thresholdMin` and ranges of classes (ADR 0016); the height is capped; an unknown dose is drawn at height 1 instead of the mean of the known doses; the infusion is computed from the integral rather than a closed form sampled at 30 points, and always weights peak and offset by the dose; the uncertainty envelope, the equivalent dose, the explicit missing data reasons and the effect end times are new; Journal's other partial curves (onset and come-up only, and so on) are not drawn, and its smoothing of the approximate curves is left to painting.

## Consequences

- The redose alert for an approximate curve (186 of the 394 bundled routes with durations) fires at the end of the longest total, often well after the real offset starts. It must say that the time is an estimate from the total duration (`isApproximate`).
- Every curve, the drag readout and the end times are tested against hand-worked reference cases (`test/fixtures/substances/intensity_curve.json`) without a device.
- A timeline is built once when the ingestions or the dataset change, never per frame. The painter only maps minutes and heights to pixels; it scales all substances to the highest curve and draws `isApproximate` curves and planned ingestions differently.
- A substance whose only durations are partial phases without a total shows markers and the reason; drawing Journal's other partial shapes can be added later without changing the model's interface.

## Amendment 2026-12-11: known phases that outlast the total

### Context

The approximate curve is drawn from the total alone, so its effects end was at most the longest total, even when the phases the dataset does give add up to more. A route with an onset of 30 to 60 minutes, a peak of 600 to 900 minutes, a total of 240 to 360 minutes and an afterglow of 600 minutes ended its effects at 360 minutes and its afterglow at 960, although the onset and the peak alone can last 60 + 900 = 960 minutes. `effectsEndAt` drives the active end of an experience and the interaction window, and an approximate shape's `redoseAt` falls back to it: an early end closes the window and can suggest a redose while a phase is still running, the unsafe direction for harm reduction.

Of the 186 bundled routes that miss a phase but have a total, 17 routes that draw a curve (Gaboxadol, the 18th, draws none) have known phases whose maxima add up to more than the longest total, by 1 minute (Oxycodone, intravenous) to 420 minutes (Benzydamine, oral). With all four phases known the end already took the later of the phases and the total, so those routes are not affected.

### Decision

- `ShapeSet.knownPhases` is the sum of the maxima of whichever of the onset, come-up, peak and offset are known (zero when none is). The effects end, measured from the end of a time range like every end time, at the latest of the longest shape's end, the longest total and `knownPhases`. `afterglowEndAt` adds the longest afterglow to that end, and the redose time of an approximate shape, which is its effects end, moves with it.
- Only the end times are extended; the approximate shape is not stretched. It is still the triangle drawn from the total, so the curve and its shading reach zero before `effectsEndAt` on these routes. Stretching it would mean inventing how the missing phases share the extra time, and would move the drawn peak on a guess; the end times are what the safety features read, and a known phase is a lower bound on how long effects last whatever the shape.
- When the onset lasts as long as the total, the route still has no curve (`incompleteDurationData`), whatever the other phases say. The bundled Gaboxadol, oral, is such a case: onset 15 to 60 minutes, peak 60 to 120, offset 1 to 3 and total 2 to 5, an obvious mix of hours and minutes in the source. It keeps no curve and no end times until the dataset is corrected in Zadrya/Data, rather than an end built from values known to be wrong.

### Consequences

- On the affected routes the active end, the interaction window and an approximate redose time come later than before, never earlier; the timeline can show an active experience after its drawn curve has reached zero.
- The rule is pinned by reference cases in `test/fixtures/substances/intensity_curve.json`: the example above, the same from the end of a time range, the boundary where the phases equal the total (no change), a case where the come-up and offset count, and the bundled Kratom (oral) and Oxycodone (intravenous) routes.

## Amendment 2026-12-23: a known end or a lower bound

### Context

Other places read how long effects last without a curve: the interaction window (ADR 0019), the suggested redose time (ADR 0036) and the calendar (ADR 0032). Each added up whichever phases the route has and read the sum as the end. When a phase is missing and there is no total, the sum is only a lower bound: Datura, oral, has an onset and a come-up (240 minutes) and nothing about its peak and its offset. Ten bundled routes are like this: 2C-E (insufflated), Carisoprodol, DET, Datura, Dextropropoxyphene, Ibogaine, Pethidine and SAM-e (oral), Efavirenz (smoked) and Sufentanil (intravenous). They draw no curve, so no time of the curve model is affected.

### Decision

- `EffectDuration.of` (`lib/features/substances/domain/curve/effect_duration.dart`) is the one place that adds up phases outside the curve model. It gives the longest the known durations last and whether that is the end: `isEndKnown` is true with all four phases or a total. Whoever reads an unknown end decides what it means there and its ADR says so; none may take the lower bound for the end.
- An afterglow alone says nothing about the effects: there is no `EffectDuration`.
- A total that the known phases outlast still counted as a known end here, at the phases. The amendment of 2026-12-24 changes that.

### Consequences

- The ten routes are listed in `test/fixtures/substances/effect_duration.json`; a dataset that adds or removes one fails the test, so the list is reviewed.
- The reminder planner (ADR 0054) counts an unknown end as 24 h for hydration, and its redose alert asks the rule of the redose form.
- The content of the surfaces (ADR 0053) treats such an end as unknown, by the same `isEndKnown`.

## Amendment 2026-12-24: a total that the known phases disprove

### Context

A total should contain every phase. On 18 bundled routes that miss a phase, the known ones alone last longer than the total: Kratom, oral, has 520 minutes without its come-up and a total of 240. Such a total is wrong, so it does not say when the effects end, and the sum misses a phase. The amendment of 2026-12-11 moved the end to that sum, but every reader still took it for the end: the interaction check could leave early by the missing phase, and the redose form could suggest a time that was early by it.

### Decision

- The end is known (`EffectDuration.isEndKnown`) with all four phases, or with a total that the known phases do not outlast. A total equal to their sum is kept: nothing proves it wrong.
- Otherwise the sum is a lower bound, as in the amendment of 2026-12-23, and every reader treats it as that amendment and its own ADR say: the interaction check and hydration count at least 24 h (ADR 0019, ADR 0054), and the surfaces show no end and no curve (ADR 0053).
- The curve model carries it as `isEndKnown` on `IngestionEffect` and `IntensityCurve`. `effectsEndAt` stays, as the lower bound, and `redoseAt` is null: a time that could be early is no time. The redose form and the alert then give none (ADR 0036, ADR 0054).
- The curve is still drawn from the total: it is the only shape the data gives, and it is already marked approximate. The timeline and the substance page mark its end with an arrow and say "at least until" (ADR 0031, ADR 0025).

### Consequences

- The 18 routes are listed in `test/fixtures/substances/effect_duration.json` (`disproved`): 3-MeO-PCMo, A-PVP, Benzydamine, Clonidine, Desoxypipradrol, Ethylone, Flualprazolam, Gaboxadol, Kratom, Secobarbital and Tyrosine (oral), 3C-E, Methylnaphthidate, N-Ethylhexedrone and Omberacetam (insufflated), A-PHP (smoked), O-Desmethyltramadol and Oxycodone (intravenous). A dataset that adds or removes one fails the test, so the list is reviewed.
- No interaction window is shorter than before. Seventeen are longer, from Oxycodone (5 h to 24 h) to Benzydamine (87 h to 96 h).
- Known limit: Desoxypipradrol, oral, keeps its 74 h. Its known phases already pass 24 h, so the shared rule adds nothing for its missing come-up. No margin is invented for it: its end is not known, and the length is to be decided with the corrections in Zadrya/Data.
- For Zadrya/Data: Gaboxadol, oral, probably gives hours as minutes (offset 1 to 3, total 2 to 5, next to an onset of 15 to 60). The app has no special case for it.
