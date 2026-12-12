# 20. Tolerance model

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

The spec asks for an "estimated tolerance chart based on history, per substance and per cross-tolerance class" (MVP scope, Tolerance) and shows it in UC-08 next to frequency and total dose. The substance page also lists tolerance (full, half, zero) and cross-tolerance as the dataset words them.

The dataset gives very little to build on. For each substance, `tolerance` has `full`, when tolerance develops, in words only; the most common wording, "develops with prolonged and repeated use" (91 substances, and 58 more say much the same), means it needs repeated use, while 73 say "almost immediately after ingestion". It also has `half` and `zero`, the time until tolerance is back to half and to zero, each as text and, when the text reads as a time, a range in minutes (`min`, `max`). In the bundled dataset (292 substances):

- 223 have a tolerance; 186 have half and zero times, 33 only a zero time, and 4 only the `full` text (DMT, Ephylone, Ketamine, Mephenaqualone);
- many times are ranges (Cannabis: half 1 to 2 weeks, zero 2 to 3 weeks), and for 2-FA, 3-FA and 3-FMA the zero range (1 to 10 days) starts before the half range ends (3 to 7 days);
- nothing depends on the dose, and nothing says how repeated use adds up;
- 19 cross-tolerance groups list their members, and each substance lists its groups; both lists agree.

PsychonautWiki Journal v11.11 for Android (the reference the plan allows) shows the tolerance text on the substance page but has no tolerance chart, and its FAQ says that every ingestion is treated on its own "because the information on tolerance and cross tolerance does not yet allow to do this reliably" (`app/src/main/java/com/isaakhanimann/journal/ui/tabs/settings/FAQScreen.kt`, a string in the code, at commit 73f013752cea2f05558c1ed091cdccd3dfcde62b). The spec still asks for the chart, so the model must be simple, explain itself, and never claim more than the data says.

## Decision

The model lives in `lib/features/substances/domain/tolerance/` (pure Dart, ADR 0014). Its reference cases are in `test/fixtures/substances/tolerance/tolerance_cases.json`.

### Inputs

- A `ToleranceCatalog`: each substance's `Tolerance` by canonical name, and the cross-tolerance groups, built from the active dataset.
- The ingestions, and the consumer: `null` (the user, the default) or one companion's name. Only that consumer's ingestions count. Names are compared by the one consumer name rule (ADR 0038: trimmed, white space collapsed, ignoring case), the same rule as the stats consumer filter, so a spelling stored before names were normalized, or imported, still counts for its person. There is no "everyone" option: tolerance belongs to one body, and mixing people would draw a curve nobody has.

### Decay times

- The estimate uses `min` of each range, the shortest time the wiki gives: tolerance is assumed lost sooner, never kept longer. A longer window would **overstate** tolerance, and that is the lethal direction: someone back from a break who believes they are still tolerant takes their usual dose (opioids: half "3 - 7 days", zero "1 - 2 weeks"). So a returning user is never told to expect more tolerance than the short figure supports.
- The `max` of the zero time is kept apart: from the shortest to the longest zero time, a **recovery time uncertain** window (`recoveryTimeUncertain`) marks where the dataset's times disagree. Its unrecovered share is 0: people must assume no tolerance there. It is a hint to space ingestions, never a hint about a dose. The kind is not named "may not have recovered", because read literally that suggests some tolerance remains, the deadly reading for opioids between days 7 and 14.
- A time is unknown unless both bounds are finite numbers, `min` is positive and `max` is not below `min`.
- No zero time means no estimate: the result is "no data", never a guessed curve.
- A shortest half time that is not before the shortest zero time is dropped (2-FA: half "3 - 7 days", zero "1 - 10 days"), and the substance is treated as having only a zero time.

### One ingestion

An ingestion starts at `startAt` and its times count from its end (`endAt`, or `startAt` for a single instant): nothing has recovered while a time range lasts, and recovery starts only after it. Its dose is not used, because the dataset times do not depend on it; an unknown dose, or a dose of zero, counts like any other. Planned ingestions (UC-04) never count: they have not happened.

The model describes **recovery** from whatever tolerance the ingestion built, never how much it built. The ingestion gives:

- a **recovering** window from its start until the half time, and a **partly recovered** window from the half time until the zero time;
- with only a zero time, one **recovering, halfway point unknown** window until the zero time, because the dataset does not say when half is reached;
- an **unrecovered share** for the chart, a straight line through the points the dataset gives: 1 from the start to the end, 0.5 at the half time, 0 at the zero time (1 to 0 with only a zero time), and 0 before the start and after the zero time. The straight lines are a drawing convention, not a measured decay.

### Build-up

The `full` text says when tolerance develops, and for most substances (149 of the 223 with a tolerance) it needs prolonged, repeated or continuous use; only 73 say "almost immediately after ingestion". The model does not parse that free text. A single dose therefore still opens a recovery window, which overestimates tolerance for those substances. To offset it, the timeline carries the `full` wording as is (`buildUp`, of the asked substance and of each contribution's substance) so the screen shows it next to the chart, and no window or value is ever called "full tolerance".

### Several ingestions

The unrecovered share at an instant is the **highest** of all counted ingestions, and the window kind is the least recovered kind active then (recovering, then recovering with an unknown halfway point, then partly recovered, then recovery time uncertain). Neither adds up. For one substance this means a new ingestion restarts the clock, which is what the dataset describes ("back to half after N days" after use). A sum, with or without a cap, would need a dose response and an accumulation rate that the dataset does not have. The cost: tolerance that builds over weeks of repeated use ("develops with prolonged and repeated use") is underestimated, and the screen must say that the estimate ignores it.

### Cross-tolerance

- A substance's estimate also counts, as **cross** contributions, the ingestions of the other members of its groups. Each contributes with its own substance's times (the tolerance it built), and once even if it shares several groups with the target.
- Cross contributions stay marked: the timeline gives the unrecovered share and windows with or without them, so the chart can draw them apart and label them as cross-tolerance.
- An ingestion of a group member without usable times is not counted and is listed as **uncounted**, so the screen can say that some ingestions were left out.
- A group's estimate counts the ingestions of every member the same way. A group none of whose members has usable times, or an unknown group, is "no data".
- A substance without usable times is "no data" even when other members of its groups were taken: the dataset says nothing about how its own tolerance recovers.

Cross-tolerance in the dataset is a group label, not a measured fraction, so the model treats a member's ingestion as if it were the target's. It is an estimate, and often an overestimate. It must never be read as protection: cross-tolerance between opioids, for example, is incomplete, and switching substances at the "same" tolerance can be fatal.

### Results

`estimateSubstanceTolerance` and `estimateGroupTolerance` return a sealed `ToleranceEstimate`:

- `NoToleranceData`, with the reason: not in the dataset (a custom substance, or one a dataset update removed, UC-13), or no usable times;
- `ToleranceTimeline`, with the counted contributions (ingestion, start, half, shortest and longest zero, direct or cross, build-up wording), the uncounted ingestions, the asked substance's build-up wording, `unrecoveredAt(instant)` and `windows()`, each with or without cross contributions. Windows are merged when they touch and have the same kind. Contributions and uncounted ingestions are listed by start, then by identifier, whatever the input order.

### What was taken from PsychonautWiki Journal

Nothing: v11.11 for Android has no tolerance model. Its FAQ answer above (`FAQScreen.kt`, question "Why does the timeline treat every ingestion independently?") is the reason this model stays this simple and says it is an estimate. `NOTICE` is not changed.

## Consequences

- Every tolerance screen must call the chart an estimate of recovery, show the dataset's build-up wording next to it, say that it ignores dose and build-up from repeated use, label cross-tolerance as such, and never suggest a higher dose to make up for tolerance. Those are presentation rules for the UC-08 slice.
- A gap between windows, or an unrecovered share of 0, is shown as "no estimated tolerance", never as "safe" or "no tolerance".
- The screen must warn that tolerance may be lower than shown, especially for opioids and depressants, and must never suggest a dose. The "recovery time uncertain" window is drawn as a reason to wait, never as remaining tolerance, and its copy must tell people to assume no tolerance.
- If a later dataset adds dose-dependent or cumulative tolerance data, this ADR is superseded and the cases change with the code.
