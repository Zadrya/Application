# 27. Logging an ingestion

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

UC-02 logs an ingestion: "+" opens a form with the substance (catalog, recents, custom), the route, the dose or "unknown" with its unit and the dataset ranges and class visible while typing, the time or a time range, the consumer, notes and a custom unit; the ingestion is assigned to the ongoing experience or a new one, which the user can change; substances within the interaction window are checked, and "dangerous" needs explicit confirmation (docs/SPEC.md, "Logging an ingestion", "Interactions", UC-02). The domain rules exist (ADR 0016 dose classes, ADR 0018 grouping, ADR 0019 the logging check) and so does the data layer (ADR 0026). The spec leaves open:

- how a typed dose is read in each locale;
- which units the form offers, and what a dose counted in a custom unit means in schema v1, whose `custom_unit` has a dose per unit "in the substance's units" but no column naming that unit;
- when the interaction check runs and what it shows when nothing is known;
- how the form handles a future time and a time range that is still running (ADR 0026 refuses both unless planned);
- how the user sees and overrides the experience assignment, and how a log is undone.

## Decision

### Dose field

`parseDoseText` (`lib/features/substances/domain/dose/dose_text.dart`) reads the dose (and the deviation of an estimate). It is the one parser of the app: the custom units of the Settings slice read a dose per unit with it too (ADR 0029), so both screens read and show a number alike:

- White space around the number is ignored; the rest must be ASCII digits with at most one separator, "." or ",", with digits on both sides. No sign, exponent, space or second separator ("1,000.5" is refused).
- A decimal keypad follows the device region, not the app's language, so either separator is read as the decimal one ("1,5" is 1.5 in English).
- A separator followed by exactly three digits could group thousands in either language: "1.000" is one thousand to a European habit and one to an English one, and reading the wrong one understates the dose a thousand times. So it is refused as ambiguous, whatever the language and whichever separator ("1.000", "1,000", "12.500", "1.500"), and the message asks for a form that reads only one way ("1.5" or "1500"). A whole part of zero groups nothing, so "0.125" and "0,250" are accepted, and so are two or four decimals ("1.25", "1.2500").
- At most 15 significant digits (any such decimal reads back from the nearest double as the same text, so storing never rounds it) and a value from 0.000001 to 1000000. Zero is refused: a dose of zero is not an ingestion (nothing was taken, so there is nothing to log), and a user who is unsure of the amount turns "Unknown dose" on, which stores no dose. A stored zero would instead read as a known amount of nothing, and understate every total, curve and tolerance estimate that counts it. Within that range a typed dose never shows with an exponent; `formatDoseText` writes any other value, from older data or a custom unit's product, in plain digits. The form words a zero like a value out of range; the deviation of an estimate follows the same rule.
- An empty field is no dose yet, never zero; "Unknown dose" is a separate switch that stores a null dose; a custom unit is never stored without a count. The form refuses to save an invalid or empty dose unless "Unknown dose" is on, and each refusal says why in words (not a number, ambiguous, too precise, out of range).

### Route

(Added 2026-12-27.) The form offers every route: the dataset's for the substance first, in its order, then the others (`routeChoices`). The dataset lists the routes it has data for, not the ways a substance is taken, and 209 of its 292 substances have only one. Until then insufflated MDMA could only be logged as oral, with the class and the curve of an oral dose. A route of a catalog substance without a dose boundary is marked "(no dose data)" in the menu, also one the dataset lists without doses; a substance of the user's own has no data for any route, so nothing is marked.

A dose by such a route is shown as what it is:

- it has no class and no ranges, and the form says that this does not mean it is safe;
- it has a marker and no curve, with the reason (ADR 0017), no suggested redose time (ADR 0036) and no hydration reminder (ADR 0054), and the calendar keeps it at its start (ADR 0032);
- it counts in the totals, the statistics and the tolerance like any other dose, because those do not depend on the route;
- the interaction check keeps it for as long as the substance can last by any route (ADR 0019, Amendment 2026-12-27).

The route the form starts with (`startingRoute`) is the one of the user's own latest dose of the substance, by its start; planned doses and those of a companion do not count. Without one, it is the only route the dataset lists. Otherwise none is chosen: the first of a list is not a choice (DMT started as intravenous, heroin as insufflated). The form then says that a route is needed and why, shows no dose fields, and "Save" is off. The same holds while the journal is not read, because a later dose could say another route. Picking the same substance again keeps the route chosen for it; an edit and a redose start with the route of their dose.

### Units

`unitChoices` offers the unit of the chosen route first (the dataset's dose units for that route, or a custom substance's units), then the mass units it does not already stand for (µg, mg, g; µg written with the Greek mu is not offered twice). For a route without doses that is the one dose unit the substance's other routes share (`startingUnit`: mg for MDMA). Without any, the form offers the mass units and starts with none (changed 2026-12-27). Custom units follow their own base unit (below), which may not exist even when the route has a unit. A unit other than the dataset's is allowed and converts only between masses (ADR 0016): mg against "mg THC" shows "these units do not convert", not a class.

A typed number keeps its unit (added 2026-12-26). From the moment a dose or a deviation is typed, only the user changes the unit next to it: another route, another substance or a new dataset never does, also when the unit was only the default. Until then 2 g became 2 mg when the route changed, and was saved so. The rule when the substance changes (`unitKept`): a mass (µg, mg, g) stays, since it means the same for every substance; any other unit stays only when the new substance counts in it too; otherwise the form has no unit, names the earlier one, gives no dose class and is not saved until the user picks one. Without a number, the unit follows the substance. Nothing is ever converted for the user: the number they typed is the number they see.

No unit is ever guessed (added 2026-12-27). When neither the route nor the other routes say the unit (no doses at all, or different units), the form starts without one, asks for it, gives no class and is not saved until the user picks one. Until then it started with the first unit of the list, and 50 of ketamine was stored as 50 µg. A number typed while there was no unit still has none after another route or substance brings one: only the user can say what it counts. An unknown dose needs no unit: when nothing says one it is stored with an empty `units`, as the import does (ADR 0042), and the statistics then name no unit.

### Custom units

- **Meaning in schema v1.** An ingestion in a custom unit stores the count of units as `dose`, the base unit as `units` and the unit's id as `custom_unit_id`, like PsychonautWiki Journal v11.11 for the count (its `Ingestion.dose` counts custom units). v11.11 stores the custom unit's own `unit` ("pill") as `units`, not its original unit; the import replaces it with the unit's `originalUnit` (docs/adr/0042-pwj-import-mapping.md, Custom units in ingestions; corrected 2026-12-12). This is what ADR 0018 already assumes for totals ("its total counts custom units and its unit is the custom unit's base unit").
- **Shown** (added 2026-12-26). A dose in a custom unit is "2 × Pill" on every screen, never "2 mg". When the unit cannot be found or read, the screen says so ("2 × a custom unit that could not be found") and does not fall back to the base unit.
- **Base unit** (`customUnitBaseUnit`): a custom substance's own units, or else the one dose unit that every route of the catalog substance with doses uses, compared as written. When there is none, or the routes use different units ("mg" on one route and "mg THC" or "g" on another), a dose per unit would mean different amounts on different routes: the form offers no custom unit for that substance, and a unit of such a substance met in older data is never converted. This matches the custom units rule of the Settings slice (ADR 0029), which refuses to create such a unit and shows each unit's dose with its base unit ("per unit: 100 mg").
- **Conversion** (`resolveCustomUnitDose`): the count times the dose per unit, rounded to 15 significant digits like every dose (ADR 0016); an estimated count's deviation is multiplied the same way; the dose is an estimate when the count or the unit is; an unknown count or dose per unit (an empty dose per unit; Settings refuses zero) is an unknown dose, never zero: the form shows the dose as unknown and classifies nothing. The result is what the form classifies and shows ("= 200 mg"); the stored row keeps the count (above).
- **Never from a count to an amount** (added 2026-12-26). A custom unit that is chosen and then no longer offered (it is archived, deleted or unreadable, or the substance changes) leaves the form without a unit: it says so, gives no dose class and is not saved until the user picks one. It never falls back to the base unit, which would turn 2 pills into 2 mg. An unknown dose stores no custom unit, and the unit is back when the dose is.
- **A changed base unit** (added 2026-12-26). A stored count whose `units` are no longer the substance's base unit is not offered its custom unit in an edit or a redose: the dose per unit was entered in the other unit, and 100 mg would read as 100 g. The timeline reads such a dose as unknown (ADR 0031). Known gap: a custom unit does not store the base unit its own amount was entered in, so a dataset update that changes a substance's dose unit would change what the custom unit means in a new log. The only dataset bundled so far, 1.0.0, cannot do that; before another one could, Zadrya/Data must refuse such a change or the schema must store the base unit.
- **Offered units**: only the non-archived units of the ingestion's own substance (the repository refuses another substance's unit, ADR 0026). The form does not create or edit units (Settings does); a `CustomUnitInUse` refusal is worded as "archive it and create a new one".

### Dose class while typing

The form shows the route's dataset ranges (each boundary, or "no data") and the class from `classifyDose`, as a range when it is one ("light to common"), with an icon and a word, never a color alone. A route without dose data, an unknown dose and units that do not convert are named as such; none is worded or styled as safe.

### Time

- The time is now by default, in the device's zone (`currentDeviceZoneProvider`); a past date and time can be picked. When the zone is the UTC fallback, the form says so. Picking another zone is left to a later slice.
- **Future time.** When the start, or the end of a time range, is after now, the ingestion can only be logged as planned: the form turns "Planned" on, locks it, and says why (UC-02).
- **Running range.** A time range that started but has not ended is a future time too (ADR 0026). The form offers "End now", which sets the end to the current time; otherwise it is logged as planned.

### Experience

The form shows where the ingestion goes before saving: `assignExperience` over the stored ingestions with the user's grouping window (`journal.groupingWindowMinutes`). The user can keep it automatic, force a new experience, or choose one of the recent experiences. The repository decides again at save time with the same rule, so the preview and the result agree unless the journal changed in between. The preview never guesses the window: it is hidden until the setting is read, and when the setting cannot be read the form says so instead of showing a preview with the 12 h default. A stored window that is invalid is read as the default by the repository too, so the preview stays and the form says the default is used.

### Interaction warning

- **When.** On "Save", before anything is written, so that the time, the consumer and the custom names are known (the window depends on the time, ADR 0019). The spec's order (warnings right after the substance) is kept in spirit: nothing is saved before the user has seen them.
- **What.** `LoggingCheck.run` over every stored ingestion, at the start time, for the same consumer, with the 24 h default window. When it has at least one entry, a warning screen lists each other substance with its level as a word and an icon, the reasons (naming the group behind a group match), whether it is still active, only within 24 h, or only more than 24 h later within the reach of the logged substance (ADR 0019, Amendment 2026-12-23), and the substances without interaction data. `noneKnown` reads "No known interaction. The data has gaps: this does not mean the combination is safe"; `noData` reads "Unknown: no interaction data". When the window is empty nothing is shown, since there is no combination.
- **Fail closed.** The check needs the whole journal, the custom substances (a custom substance named like a catalog one is checked as that substance, ADR 0019, so without them a combination could go unchecked) and the companions' names (a consumer typed "alex " is the stored "Alex", `normalizeConsumerName`, and only then are Alex's ingestions checked). "Save" stays disabled until all three are read; when any cannot be read the form says so and nothing can be saved, when logging, editing, planning a redose or marking a planned dose as taken. Rows skipped while reading (`SkippedRow`) cannot be checked: the form says how many, in words, before saving.
- **Dangerous.** The "Log anyway" button stays disabled until the user ticks "I understand this combination is dangerous" (ADR 0019, `requiresConfirmation`). Other levels need only "Continue". "Back" returns to the form without saving.

### Saving and undo

`IngestionRepository.log` writes the ingestion (with the override). The form closes and a snackbar offers "Undo" for 5 seconds; undo deletes the ingestion and, when this log created the experience, that experience (`deleteEmptiedExperience` only then). The outcome of an undo is always told in a second snackbar: removed; not undone, when the ingestion is now the last of an experience this log did not create (emptying it needs the journal's confirmation, which a snackbar cannot ask for); already removed, when the ingestion was deleted meanwhile (from the experience screen, for example: the repository answers `RecordNotFound`, which is not a failure); or failed, when the ingestion stays logged and its experience, opened from the journal, can delete it. A typed `JournalException` keeps the form open with its message, and so does any other failure (`logSaveFailed`); either way "Save" is enabled again and nothing is logged, since the repository writes in one transaction.

The 5 seconds follow UC-03. A screen reader announces the snackbar, but reading it and reaching its action can take longer than 5 seconds, so undo is a convenience and never the only way back: the ingestion can always be deleted from its experience, opened from the journal list, which the failure messages say.

### Substance picker

The accent- and typo-tolerant catalog search (docs/adr/0025-catalog-search-and-substance-screens.md) over the catalog names and aliases, with the custom substances and up to five recent substances (from the stored ingestions) on top. The custom names are searched with the same folding, tiers and typos (`searchSubstances`), and a substance found by an alias says which one. The recent ones stay in the order they were logged.

The first row is the one that is tapped, so a substance that is only near the search never stands above the one it names:

- **What the search names comes first**, under "Exact match": every substance whose whole name or alias it is, the catalog's before the user's own, because the catalog has the data.
- **A substance only a typo away is neither recent nor in the user's own section** as soon as anything matches better, in the catalog or not. Otherwise a full "MDMA" listed MDA, MDEA and MDAI first when they were logged lately. In the catalog section they stay, last.

The Substances tab and the picker of a custom unit follow the same two rules, without the headings.

## Consequences

- A custom unit of a catalog substance means a dose in the substance's one dose unit, on every route; a substance whose routes use different units gets no custom unit at all, which is a known limit until the dataset names one unit per substance.
- `Ingestion.dose` holds a count when `customUnitId` is set, so every reader of a dose must resolve custom units through `resolveCustomUnitDose`, and a reader that cannot resolve the unit (or meets a unit without a base unit or without a dose per unit) treats the dose as unknown: it never reads the count as the dose, which could understate it a hundredfold. The intensity curve does so (`_knownDose`), and the timeline layout has a rule (`timelineDose`) that resolves a custom unit before building the curves when the unit's dose per unit and base unit are known (docs/adr/0031-timeline-painter.md, Custom units, amended 2026-12-12); the experience screen passes the custom units and each substance's base unit to it, so such a dose shows its amount on the timeline when both are known, and stays unknown otherwise; the dose totals of an experience keep custom units in their own groups and total the count.
- Doses are shown from the shortest round-trip representation of the value rounded to 15 significant digits (`formatDoseText`), so 150.2 reads as 150.2, never 150.199999999999989.
- The warning appears at save time; the user can fill in the whole form before learning of a dangerous combination. More warnings are the lesser harm, and the form keeps every value when the user goes back.
- The stomach fullness is an optional choice of five levels, the words `ingestion.stomach` stores (ADR 0042), "Not given" unless the user picks one, for every route. It is only kept and shown: no curve, class or time changes with it, and the form says so, because the app has no sourced rule for its effect. A redose does not copy it, since the stomach is not the same hours later. A word of another version of the app stays offered in an edit (added 2026-12-27).
- Left for later slices: substance color (done: docs/adr/0066-substance-colors.md), a zone picker and creating custom units from the form.
