# 16. Dose classification and units

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

While the user types a dose, the app shows the ranges of the chosen route and the resulting class: threshold, light, common, strong or heavy (docs/SPEC.md, "Logging an ingestion"). UC-02 adds the edge cases: an unknown dose, and a unit different from the dataset's, with no implicit conversion except between mass units.

The dataset gives each route a `Dose` with a unit and up to five boundaries (`thresholdMin` to `heavyMin`), each the lowest dose of its class. Any boundary may be missing, and neighbours may be equal (the invariant is "non-decreasing, with equal neighbours allowed"): MDMA, oral, has `thresholdMin` = `lightMin` = 20 mg. The bundled dataset also uses units that are not masses ("mL", "mg THC", "seeds"). The spec does not say what class a dose gets when a boundary is missing, how an estimate's deviation counts, or which spellings are mass units.

## Decision

- **Classes.** `DoseClass` is `belowThreshold`, `threshold`, `light`, `common`, `strong` and `heavy`. Each boundary is inclusive: a dose on `commonMin` is common.
- **A range of classes.** `classifyDose` returns a `ClassifiedDose` with the `lowest` and `highest` class the dose may be in, equal when the class is certain, or an `UnclassifiedDose` with its reason. With `belowThreshold` bounded below by zero:
  - `lowest` is the class of the highest known boundary at or below the dose. With equal neighbours this is the higher class, since the lower one is empty (MDMA, 20 mg, is light).
  - `highest` is the class just below the lowest known boundary above the dose, or `heavy` when no known boundary is above it.

  When every boundary is known the two are equal. A missing boundary widens the result to every class the dose could be in instead of guessing one: with `lightMin` missing, 30 mg between `thresholdMin` 10 and `commonMin` 50 is "threshold to light"; with only `lightMin` 20 known, 10 mg is "below threshold to threshold". PsychonautWiki Journal v11.11 (`RoaDose.getDoseClass`) returns no class at all in those cases and ignores `thresholdMin`; telling the user what is known is more useful and still never claims a class the data does not support.
- **Unclassified.** The reasons, checked in this order: `unknownDose` (no dose was given; the user's own input comes first), `noDoseRanges` (no `Dose` for the route, or one with no boundary), `invalidDoseRanges` (known boundaries that decrease, or one below zero, which the dataset validation should have refused; the app shows no class rather than a wrong one or a crash) and `incompatibleUnits`.
- **Units.** `MassUnit` is µg, mg and g, and `convertDose` converts only between them. Identical unit strings compare as they are, so a dose in mL classifies against boundaries in mL. Any other pair, such as mg against "mg THC" or mg against mL, is `incompatibleUnits`. Units are compared as written, with no trimming or case folding ("Mg" is not "mg"); the one alias is the Greek mu (U+03BC) for the micro sign (U+00B5) the dataset writes, since both are the same unit on a keyboard. Every result of `convertDose`, in the same unit too, is rounded to 15 significant digits (`roundDose`), so that 1.005 g is exactly 1005 mg rather than 1004.9999999999999 and a dose typed on a boundary stays on it.
- **Estimates.** The deviation is one standard deviation, in the dose's unit (schema v1, `estimate_deviation`). An estimate classifies the interval from `dose - deviation`, at least zero, to `dose + deviation`: `lowest` comes from the low end and `highest` from the high end. Both ends go through `convertDose`, so they are rounded like any dose: 0.7 ± 0.1 mg reaches a `strongMin` of 0.8 mg, although 0.7 + 0.1 is 0.7999999999999999 in binary. Rounding the top down would understate the dose, the unsafe direction. An estimate without a deviation classifies its dose. One deviation is what PsychonautWiki Journal shows ("dose ± deviation") and is a range a user can read; a wider interval would spread most estimates over three classes.
- **Inputs.** A negative or non-finite dose or deviation throws an `ArgumentError`, like the `Ingestion` constructor (docs/adr/0014-domain-layout-and-purity.md). Custom units are resolved before classification (the application layer multiplies by the unit's dose and passes the result in the custom unit's own unit), so the classifier never sees them.

## Consequences

- The logging screen can show "light to common" for an estimate or for a route with a gap in its boundaries, and must not color or word a range as if it were one class.
- A dose in "mg" of a substance whose dataset unit is "mg THC" stays unclassified even though the user may mean the same thing; changing that needs a per-substance mapping in the dataset, not a guess in the app.
- Other domain code that needs a dose in the dataset's unit (the curve model, totals per substance) goes through `convertDose`, so every feature agrees on when a dose converts.
