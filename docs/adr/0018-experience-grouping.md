# 18. Experience grouping, sort time and dose totals

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

The spec assigns a new ingestion "to the ongoing experience (ingestion within a configurable window, 12 h by default, since the last ingestion) or creation of a new one; the user can change it" ("Logging an ingestion"; "Confirmed defaults"), sorts the journal newest first ("Journal"), and shows a "summary of total doses per substance within the experience" ("Experiences") with "no implicit conversion, only between mass units" (UC-02). It does not say which ingestion is "the last" when ingestions have a time range, are planned, or are logged retroactively inside or before an older experience, nor what the sort time of an experience is, nor how unknown and estimated doses enter the totals.

## Decision

They are pure functions in `lib/features/journal/domain/`: assignment and sort time in `experience_grouping.dart`, the totals in `dose_totals.dart`. Reference cases are in `test/fixtures/journal/experience_grouping.json`.

- **Interval of an ingestion.** `[startAt, endAt]`, or the single instant `startAt` when there is no end. The distance between two ingestions is zero when their intervals touch or overlap, and otherwise the gap between the end of the earlier and the start of the later.
- **Anchors.** Only ingestions that happened count: planned ingestions (`isPlanned`) are left out, because they may never happen and would stretch an experience into the future. An experience with only planned ingestions therefore attracts nothing.
- **Automatic assignment.** The new ingestion joins the experience of the anchor nearest to it in time when that distance is at most the window (inclusive: exactly 12 h still joins). The window applies both ways, so:
  - logging now, the nearest anchor is the last ingestion, which is the spec's rule;
  - a retroactive ingestion that falls inside an older experience (distance zero) joins it, even if a newer experience exists;
  - a retroactive ingestion logged before the first ingestion of an experience joins it when it is at most the window before it and no other experience is nearer.

  Ties go to the anchor that ends later, then to the larger experience id (UUIDv7, so the newer one), so the result never depends on the order of the input. Two experiences are never merged: a new ingestion between them joins only the nearer one.
- **Time zones.** Instants are UTC, so grouping ignores the zone: an ingestion logged in another zone joins an experience exactly as one in the same zone would (UC-02 edge case).
- **Consumers.** Grouping ignores the consumer: an experience is one session, shared with companions. The totals keep consumers apart.
- **Window.** A parameter, 12 h by default (`defaultGroupingWindow`); a negative window is refused with an `ArgumentError`. Zero joins only overlapping or simultaneous ingestions.
- **Override.** The user can choose an existing experience (`ChooseExperience`) or force a new one (`ForceNewExperience`); either wins over the window. The result is `ExistingExperience(id)` or `NewExperience()`.
- **Edits.** Automatic assignment applies only to new ingestions (`assignExperience`). An edited ingestion keeps its current experience whatever its new time (`reassignExperience`), unless the user explicitly chooses another one or forces a new one: the screen may offer a move when the new time is far from the rest, but the domain never moves an ingestion silently. When a move leaves the old experience without any ingestion (a planned one still counts), the result names it (`emptiedExperienceId`), so the screen asks before deleting it (UC-03).
- **Sort time.** The earliest `startAt` of the experience's ingestions that happened; if all are planned, the earliest planned one; null when it has none (UC-03 deletes such an experience). A retroactive ingestion therefore moves the experience earlier in the journal.
- **Dose totals.** Planned ingestions are left out. Doses are grouped by consumer (me first, then companions by name), then by substance, then by unit, ordered within a consumer by the first ingestion of each group:
  - µg, mg and g (the mass units of the dataset) are one group, summed after conversion and shown in the unit of the group's first ingestion with a known dose; as in ADR 0016, µg may be written with the micro sign (U+00B5) or the Greek mu (U+03BC), and each converted dose and the sum are rounded to 15 significant digits, so 0.1 g + 50 mg is exactly 0.15 g;
  - any other unit is its own group, matched exactly, and so is each custom unit (by `customUnitId`), since the conversion of a custom unit lives in another table: its total counts custom units and its unit is the custom unit's base unit, so a custom unit in mg never adds to plain mg;
  - unknown doses are counted (`unknownDoses`) and never added; a group with only unknown doses has a null total;
  - a total that includes at least one estimate is flagged (`includesEstimate`); an unknown dose marked as an estimate adds nothing, so it is counted with the unknown doses and never flags the total; estimate deviations are not summed yet, the way the screen shows the uncertainty of a total is decided in Phase 4;
  - substances compare exactly as stored; consumers compare by the one consumer name rule (ADR 0038: ignoring case and white space), so "Alex" and "alex " are never two people by accident, even in rows stored before names were normalized, and every total of a person shows the same spelling: the journal-wide one of the companions list (ADR 0038, counted over every row of the journal), or, for a person the list lacks, the one most of the experience's rows that happened use; so a person never gets two headers, and the experience shows the spelling the rest of the app shows.

  The conversion and the rounding are those of ADR 0016: `convertDose`, `roundDose` and `MassUnit` in `lib/features/substances/domain/dose/mass_unit.dart`, so a total and a dose classification never disagree about a unit.

## Consequences

- The data layer must keep `experience.sort_at` equal to the derived sort time whenever an ingestion is added, moved or deleted.
- Changing the window setting does not regroup past experiences; it only affects new assignments, and the settings screen must say so.
- A companion's doses are never added to the user's, so the totals cannot overstate what one person took.
