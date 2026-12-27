# 36. Planning a redose

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

UC-04: "from the experience, 'Plan' adds an ingestion with a dashed stroke and shows the resulting curve; one tap turns it into a real one" (docs/SPEC.md). `ingestion.is_planned` set to 1 marks an ingestion that has not happened yet; turning it into a real one sets it to 0 (docs/SPEC.md, Local data model). The pieces exist: the experience screen and its undo (ADR 0034), the logging form and its edit mode (ADR 0027, ADR 0034), the timeline that draws planned doses dashed (ADR 0031), the curve model and its redose time, which errs late (ADR 0017), the logging interaction check (ADR 0019), and dose totals that leave planned doses out (ADR 0018, ADR 0034). The spec does not say what the plan starts from, which time it suggests, what a redose of several substances offers, or what time a planned dose gets once it is taken.

## Decision

### Plan

- The experience screen offers "Plan a redose" below its ingestions. A redose is one of the experience's substances for the same consumer, so the choices are the distinct pairs of substance and consumer among its ingestions. With one pair the form opens directly; with several, a sheet lists them (substance, consumer, route) and the user picks one.
- The form is the logging form in a plan mode. It is filled in with the substance, consumer, route, unit and custom unit of the latest ingestion of that pair (planned ones included). The dose is left empty: the app never suggests an amount. The substance and the consumer cannot be changed (another substance, or another person's dose, is not this redose; the "+" button logs it), the route and unit can. An archived custom unit is not offered again (Settings archived it). The plan then starts with no unit, and so does one whose custom unit is not found or cannot be read: the form names the unit, says that it is not offered, gives no dose class and is not saved until the user picks one (amended 2026-12-26: it started in the base unit without a word, so that 1 typed for one pill meant 1 mg).
- The ingestion is always planned: the "Planned" switch is on and locked. It goes into the same experience (`ChooseExperience`), so the experience section is replaced by a line that says so.
- The interaction check runs on "Save" exactly as in logging (ADR 0027): against every stored ingestion, which includes the experience's other ingestions, at the planned time and for the plan's consumer. Fail closed as there: nothing is saved until the journal and the companions are read.
- The snackbar says "Redose planned" and offers a 5 s undo, which deletes the planned ingestion (never the experience: the plan did not create it).

### Suggested time

`suggestRedoseTime` (`lib/features/journal/domain/redose_plan.dart`, cases in `test/fixtures/journal/redose_plan.json`):

- It reads every stored ingestion of the substance (same `substance_ref`) and consumer, in any experience, so an earlier dose that the grouping window put in another experience still counts. Planned ones count too, so a second plan follows the first instead of defaulting to the same time.
- A dose whose effects and after effects ended before now (`activeEndOf`, ADR 0019) cannot move the time and is left out; so is a dose without duration data taken more than 24 h ago (the 24 h of docs/SPEC.md, Confirmed defaults). Known phases are not the end when others are missing and there is no total: such a dose counts for 24 h, or its known phases when they are longer, and then its afterglow (ADR 0019, Amendment 2026-12-23). While it counts there is no suggested time, since it has no curve: silence is better than a time that may be early. (Until 2026-12-23 it was left out once its known phases had passed, so 2C-E insufflated 12 h ago was ignored and an oral dose alone set the time.)
- The rest are built as curves per route. The time is the latest `redoseAt` of every dose (ADR 0017: the latest offset start with every phase at its maximum, or the end of the longest total for an approximate curve), or now when that is already past, rounded up to the next whole minute. Never earlier than either: late rather than early. The rounding also means a time picked again on the clock (to the minute) is never "earlier than suggested".
- "Now" says that the earlier doses are past their redose time, which only a curve can tell. So when every dose was left out and one of them has no curve (no duration data and more than 24 h ago, or durations that shape no curve, past the time above), there is no suggestion, with that dose's reason, rather than "now", unless a later dose with a redose time was taken after that dose had stopped counting. A planned dose never lifts that silence into "now" (Amendment 2026-12-24).
- When a counted dose has no curve (a custom substance or route, no durations, durations that shape no curve), or a curve without a known end (Amendment 2026-12-24), or there is no earlier dose, there is no suggested time. Nor is there one when the journal has rows that could not be read (ADR 0026, `SkippedRow`): an earlier dose may be among them, and the form says so. The form then starts without a time, says why, and cannot be saved until the user picks one. Such rows can also appear while the form is open, after the suggested time was filled in: that time is then cleared the same way, unless the user had already picked a time of their own. A time is never invented.
- The form says where the time comes from (the offset, the total duration, or now), and that it is an estimate, not a recommendation to take more. A picked time earlier than the suggestion is allowed, with a notice that it is earlier than the suggested time.

### Mark as taken

- A planned ingestion on the experience screen has, below its "Planned, not taken yet" line with its icon, a "Mark as taken" button.
- A single dose is marked with one tap, and its time becomes now (`markTaken`). Of keeping the planned time, using now or asking, now is the safe choice for a single dose: a planned time in the future must never be recorded as taken, and a planned time in the past may be earlier than the real one, which would end its effects, the interaction window and the next suggested redose early. Now is the latest time that is not in the future, so every estimate built on it errs late. Asking would add a step to the one tap UC-04 asks for; the snackbar says the time was set to now, and the time can be edited afterwards in the logging form.
- The dose, the notes, the person and the stomach fullness of the plan stay when it is marked as taken; the user can edit them. A new plan starts without a stomach fullness (ADR 0027), so one it has was given for that dose (added 2026-12-27).
- A time range is not marked with one tap: "now" errs late only for a single dose. Shifting a range to end now would move its start too, and a range that really started earlier (an infusion) would then look shorter in the past than it was. So the button opens the edit form with "Planned" turned off and locked, and a notice that asks when it really started and ended. As for any taken dose (ADR 0034), the form refuses an end in the future, and a 5 s undo writes the planned ingestion back.
- The interaction check runs again at the new time, against every other stored ingestion: other doses may have been logged since the plan. When it has entries, the warning screen of ADR 0027 comes first (with the explicit confirmation for dangerous) and "Back" changes nothing. When the catalog, the journal or the custom substances (which name the substances the check resolves) cannot be read, also after an error that follows data, nothing is changed and a snackbar says why (fail closed, as the logging form).
- The change is an edit of the ingestion (`IngestionRepository.edit`), which keeps it in its experience and updates the sort time. A 5 s undo writes the planned ingestion back as it was.
- A planned ingestion that was not read exactly as stored (ADR 0034) has no "Mark as taken", as it has no edit.

### Totals and delete

- Dose totals already leave planned doses out (`doseTotals`, ADR 0034); a planned dose counts once it is marked as taken. Tests check both.
- A planned dose is deleted like any ingestion, with the exact undo of ADR 0034.
- The planned state is shown with an icon and text on the ingestion, and the timeline's legend names the dashed curve (ADR 0031); never by the dashes alone.

## Consequences

- A redose suggestion is never earlier than the curve model's redose time and never invented without data; it can be later than needed, which is the intended direction.
- A single dose marked as taken late is recorded later than it was taken until the user edits it. Its effects then look later than they were, which errs on the safe side. A time range takes the times the user gives, since no single choice errs late for both its start and its end.
- Substances are matched by `substance_ref`: a custom substance named like a catalog one is not counted as the same substance for the suggestion (the interaction check does resolve it, ADR 0019).

## Amendment 2026-12-24: a curve without a known end

A route can have a curve, drawn from its total, and still not say when the effects end: a phase is missing and the known ones outlast the total (ADR 0017, Amendment 2026-12-24; Kratom, oral, among 17 bundled routes). The form suggested the end of the known phases, which can be early by the missing one. Such a dose now has no redose time (`redoseAt` is null) and is treated as one whose durations shape no curve:

- it counts for 24 h, or its known phases when longer, and then its afterglow, and while it counts there is no suggested time;
- when every dose was left out and one is like this, there is none either, never "now";
- the form gives the existing reason, that the duration data of an earlier dose is incomplete.

### An old dose without data

When every dose was left out, one without a redose time took the suggestion away however old it was. A dose with only a total, taken at 20:00:30, gave 22:01; at 22:01 it no longer counted, and a dose without data 300 days earlier made the form say "no duration data" just as the alert for 22:01 came (ADR 0054).

A dose without a redose time now silences the form only if it still counted when the last dose that has one was taken: 24 h, or its own active time when longer, the same limit as while a dose counts. That is conservative:

- a dose without data that is alone, or that came after the last dose with a redose time, still gives no time, however long ago;
- "now" rests on doses that were taken. A planned dose with a redose time never turns silence into "now", whether it still counts or not, since it may never have been taken: when the answer would be "now", the other doses are asked without it, and if they give no time, the form gives their reason. While its redose time is still to come, a planned dose sets the time as before (see Suggested time), also next to an older dose without data that has stopped counting: a time in the future after a plan is not "now". With planned doses only, all with a redose time, there is no other dose to ask, and a past one still gives "now", as before;
- a dose without data also keeps it when taken less than 24 h before that dose, which says nothing about it;
- the planner asks the same question before it sets an alert, so when the alert comes the form still gives a time.
