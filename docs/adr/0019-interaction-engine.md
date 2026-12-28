# 19. Interaction engine

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

On logging, the substances within the interaction window ("ingestions whose effects or after effects are still active, or the last 24 h") are checked against the dataset's dangerous, unsafe and uncertain fields, "including chemical and psychoactive classes"; "dangerous" needs explicit confirmation; the substance page groups interactions by severity, and the manual checker (UC-06) shows a risk matrix with its explanation (docs/SPEC.md, "Interactions", UC-02, UC-06, "Confirmed defaults").

Zadrya/Data ADR 5 ("The contract for the app") fixes what the dataset means. A target is a `substance` by name, a `group` of `interactionGroups` by id, or an `other` name outside the catalog (Lithium, Grapefruit). Substance targets are made symmetric by the pipeline; group targets are not expanded. Classes reach the data only through the groups: the pipeline builds each group's members from categories, psychoactive and chemical classes, name patterns and names, and resolves every class name of the sources to a group. No target is a class. The dataset has known gaps: 85 bundled substances list no interaction at all (among them Etizolam, Lorazepam, Temazepam, Midazolam, Flunitrazepam, the barbiturates, Zolpidem, Zopiclone, Eszopiclone, Phenibut, Promethazine, Ibogaine, Ayahuasca and PMMA), so there is no warning between any opioid and the barbiturates, for example (Zadrya/Data ADR 5, "Known limitations": the app "must not present the absence of a warning as a sign that a combination is safe"). A substance the user created is not in it. Durations are often partial: Ibogaine's oral route has an onset, a peak and an afterglow (up to 72 h) but no come-up, offset or total, so the curve model draws no curve for it (ADR 0017).

The spec leaves open how the result is ordered and explained, how a missing duration or a substance outside the dataset is handled, and whether an `other` target can match a custom substance (Zadrya/Data ADR 5, "Open for the app").

## Decision

The engine is pure Dart in `lib/features/substances/domain/interactions/`, with reference cases in `test/fixtures/substances/interactions/`.

- **Resolution.** A substance_ref is the catalog substance of that name. Otherwise, the name of the custom substance (or the ref itself, for a ref the dataset no longer has) is compared with every catalog name and alias, ignoring case and surrounding spaces; a match is checked as that catalog substance, so a custom "MDMA" or "molly" gets MDMA's warnings, and with MDMA it is a redose, not a pair. The screen that creates a custom substance should warn when its name is a catalog name or alias, and offer the catalog entry instead.
- **Pair.** `InteractionIndex.pair(first, second)` reads both substances' lists, every severity, and keeps every entry that matches the other substance: a `substance` target naming it, a `group` target whose members include it (the substance's own group included: Alcohol lists Depressants, so Alcohol and GHB match through it too), or an `other` target (below). The level is the highest severity among them. Both directions are read even though the pipeline guarantees symmetry: a one-sided dataset (an older release, a pipeline bug) must not hide a warning. A substance with itself is refused: a redose is not a combination.
- **Classes.** The engine does not compare `classes`: the dataset carries class interactions only as groups, and two substances that share a class without a group target between them have no interaction in the data (Psilocybin mushrooms and Ayahuasca are both psychedelics, in the same group, and neither lists it). Matching classes directly would invent warnings the data does not state.
- **Explanation.** Each match is an `InteractionReason`: which substance's list has it, its severity, the target and, for a group, the group, so the warning can say "MDMA lists MAOIs as dangerous, and Ayahuasca is one" (Zadrya/Data ADR 5 asks that a broad group be named). Reasons are ordered by severity, then the first substance's list before the second's, then the dataset's order.
- **Missing data.** A substance has no interaction data when the dataset does not know it (a custom substance, or a ref a newer dataset dropped) or lists no interaction at all for it (all three lists empty, Zadrya/Data ADR 5, "Known limitations"). Such a substance still matches through the lists of others and their groups (Alcohol lists Depressants, so Ibogaine with Alcohol is dangerous), but its own silence says nothing. `missingData` lists every such substance of a pair, even when a reason matched.
- **Levels.** `noneKnown < noData < uncertain < unsafe < dangerous`. `noneKnown` means both substances have interaction data and nothing matched; it is never shown as "safe", only as "no known interaction", because the data has gaps. `noData` means nothing matched and `missingData` is not empty (Heroin with Pentobarbital, Zolpidem with Phenibut): it ranks above `noneKnown`, so a matrix or a logging check with such a substance never reads as clear.
- **`other` targets** match only a substance outside the dataset whose name (the custom substance's name, or the reference itself when it is not a custom one) equals the target, ignoring case and surrounding spaces. A user who creates "Lithium" gets the Lithium warnings of the dataset. This only adds warnings, and an `other` target never matches a catalog substance. The match is exact: a custom "Lithium carbonate" or "grapefruit juice" gets no warning, a known false negative left to the custom-substance screen (which can show the `other` names) rather than to fuzzy matching here.
- **Logging check (UC-02).** `LoggingCheck.run` takes the substance being logged, the logging time and the journal's ingestions, and keeps only real ones (planned ingestions have not happened), of other substances, by the same consumer (null for the user, compared by the one consumer name rule of ADR 0038, so an older spelling of the same person is checked too); `allConsumers` widens it. An ingestion is in the window when:
  - it was taken within the window (24 h by default, a parameter) before or after the logging time, bounds included, counting a time range from its start to its end; or
  - the logging time falls after its start and before the end of its effects and after effects, exclusive: the later of the curve's `afterglowEndAt` (ADR 0017: the longest phases, then the longest afterglow, measured from the end of a time range) and the durations end, which is, whatever the route has, the larger of the sum of its known phase maxima and its total maximum, plus its afterglow maximum, from the same point (`longestActiveMinutes`), with the exception of an end that is not known (Amendment 2026-12-23). Without a curve only the durations end applies. The durations end matters when a phase is missing and the known ones sum to more than the total: the total is then wrong, and nobody knows the end (ADR 0017, Amendment 2026-12-24). A route with an onset of 30 to 60 minutes, a peak of 600 to 900, a total of 240 to 360 and an afterglow of 600 counts 24 h and then the afterglow, 2040 minutes. Ibogaine taken 30 h ago is still active by this rule (up to 39 h of phases plus 72 h of afterglow); or
  - it starts after the logging time and before the longest that the logged substance's effects and after effects can last by any of its routes, computed the same way from the logging time (a backdated entry; the route is not chosen yet when the warning shows, UC-02).

  Only when no route of the substance has a duration (or it is outside the dataset) does the 24 h rule apply alone (Amendment 2026-12-27). Reaching 24 h after the logging time also checks a backdated entry against what followed it. The result has one entry per other substance in the window, with its pair, its ingestions (latest first) and whether one is still active by its curve, ordered by level, then the most recent ingestion. Entries with `noneKnown` and `noData` are kept so the screen can show them. `requiresConfirmation` is true when any entry is dangerous.
- **Matrix (UC-06).** `InteractionMatrix.of` takes two or more different substances and gives every pair, in the order picked, and the highest level; `pairOf` finds a pair in either order. Picks that stand for the same dataset substance (a custom "molly" next to MDMA) are merged into the first of them rather than paired or refused, and `merged` lists them so the screen can say so; when merging leaves one substance, there is no pair and no highest level.

## Consequences

- The window errs long: an afterglow can keep a substance in it for days (MDMA's lasts up to 48 h after its effects), and the 24 h rule counts from the end of a time range. More warnings are the lesser harm; the entries say whether a substance is still active or only within 24 h, so the screen can tell them apart.
- The warning screen and the matrix need wording for "no known interaction" and "no data" that never says "safe", and must name the group behind a group match.
- The matrix screen must show each pair's `missingData`, not only `highest`: a dangerous pair elsewhere in the matrix hides a `noData` pair in `highest`, and a matched pair can still have a substance without data.
- Resolving custom names to catalog entries means a custom substance that happens to share a name with a catalog substance gets its warnings, even if the user meant something else. That errs toward warning; the custom-substance screen should make the match visible.
- Every rule is tested against reference cases; the bundled cases (MDMA with an MAOI, an opioid with a benzodiazepine, alcohol with GHB, a group that outranks a pair) are checked against the raw dataset JSON by a test that does not use the engine, so a dataset update that changes them fails and names the case.
- A dataset whose group id is missing from `interactionGroups` (which the pipeline refuses) gives no match for that target rather than an error.

## Amendment 2026-12-23: effects whose end is not known

### Context

`longestActiveMinutes` took the sum of the known phases for the end of the effects even when others were missing and there was no total. That sum is only a lower bound (ADR 0017, Amendment 2026-12-23), so a route with some data was over before one with none: Datura, taken 5 h ago, read "Taken within 24 hours" instead of "Its effects may still be active", and Pethidine, whose afterglow alone lasts up to 10 h, left the check 24 h after the dose. A route with only an afterglow counted it from the dose, as if there had been no effects.

### Decision

- When the end of the effects is not known (`EffectDuration.isEndKnown` is false, or only an afterglow is known), the effects count as lasting 24 h (`unknownEffectsDuration`, the time docs/SPEC.md falls back to, Confirmed defaults), or the sum of the known phases when that is longer (Ibogaine, 39 h). The afterglow follows, as it follows known effects.
- The same holds for the logged substance's own reach forward over a backdated entry.
- An entry can be in the check only because the logged substance reaches forward past 24 h: with a backdated Pethidine, a substance taken 33 h 50 min later. "Taken within 24 hours" is false there, so such an entry says that it was taken more than 24 hours later, when the effects of the dose being logged may still be active (`WindowEntry.onlyFollows`). One ingestion of the entry within 24 h, or still active, is enough to keep the other two texts.
- Since 2026-12-24 the end is not known either when a phase is missing and the known ones outlast the total (ADR 0017, Amendment 2026-12-24): 18 more bundled routes, listed there.
- (Replaced for a substance with durations by another route: Amendment 2026-12-27.) A route with nothing known (no durations, a custom route, a substance outside the dataset) keeps the 24 h rule alone and still reads "Taken within 24 hours": nothing in the data says that anything lasts.

### Consequences

- The window never closes earlier than before, and a dose with some durations never leaves it before one with none. For the ten bundled routes it now ends after 24 h (Datura, SAM-e, Sufentanil), 28 h (2C-E, insufflated), 30 h (Dextropropoxyphene), 32 h (DET), 34 h (Pethidine) or 36 h (Carisoprodol, Efavirenz smoked); Ibogaine keeps its 111 h.
- For a short substance this warns for longer than its effects last (Sufentanil, intravenous): more warnings are the lesser harm.
- 24 h is an assumption, not an end: effects of Datura can outlast it, and the entry then leaves the check as one without durations does. Only a total or the missing phases in Zadrya/Data can fix that.

## Amendment 2026-12-27: a dose by a route without durations

### Context

Since the form offers every route (ADR 0027, Route), a dose by a route the dataset does not list is no longer rare. The window kept it for 24 h only, also when the substance stays active for days by the routes that have data.

### Decision

- An ingestion whose route has no duration data (not listed, listed without durations, or a custom route) counts as active for as long as the substance can last by any of its routes, from the last moment taken (`interactionEndOf`): the longest `longestActiveMinutes`, the rule the logged substance's own reach already follows. It then reads "Its effects may still be active".
- A route with durations keeps its own, also when another one lasts longer.
- Only when no route of the substance has durations does the 24 h rule apply alone.
- Only the interaction check does this. The curve, the calendar and the redose suggestion say that there is no data (ADR 0017, 0032, 0036): a longer time would be a guess there, and here it only warns for longer.

### Consequences

- The window never closes earlier than before. A dose by another route can really last longer than every listed one; the 24 h rule still holds then.
