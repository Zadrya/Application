# 29. Settings screen: theme, language, grouping window, custom units and about

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

The spec lists the Settings tab as "theme, language, alternate icons, Lock Screen visibility, reminders and alerts, data updates, custom units, export, import, wipe everything, licenses and attributions, legal notice" (docs/SPEC.md, "MVP functional scope"), with "system language by default with a Settings override" (Non-functional requirements, i18n), a grouping window that is "configurable, 12 h by default" (Logging an ingestion; Confirmed defaults), "custom units per substance" (Substances), a licenses screen with the dataset attributions (Legal and compliance, Attribution) and the "Not medical advice" notice "shown on first launch, substance pages and Settings" (Legal notice). Phase 4 builds the screen; export, import and wipe come in Phase 5 and the licenses screen in Phase 7.

ADR 0026 stores preferences in the encrypted `setting` table through `SettingsRepository`, with a `SettingsStorageException` on database errors and `SettingSource.invalid` for a stored value that cannot be read. ADR 0018 says changing the window "does not regroup past experiences ... and the settings screen must say so". The spec does not say which theme and language values exist, which grouping windows can be picked, how a custom unit is entered, what happens when a setting cannot be read, nor what the licenses entry shows before Phase 7.

## Decision

### Theme and language

- Two new keys in `setting`, both `"system"` by default:
  - `appearance.themeMode`: `"system"`, `"light"` or `"dark"`;
  - `appearance.language`: `"system"`, `"en"` or `"es"`. `"system"` keeps today's behaviour: the device language when it is English or Spanish, English otherwise.
- `ZadryaApp` applies both. Until the database is open (first launch, the setup screens) and whenever a key cannot be read, it uses the system values: a read failure never forces a theme or a language the user did not choose.
- The language names are written in their own language ("English", "Español") in both localizations, so a user who switched by mistake can find the way back.
- The icon of the app is chosen next to them, but it is no stored setting: the system keeps it (ADR 0059, Choosing an icon).

### Grouping window

- The screen offers presets: 1, 2, 3, 4, 6, 8, 12, 16, 24, 36, 48 and 72 h (`groupingWindowPresets`, `lib/features/settings/domain/grouping_window_choices.dart`). Zero, which ADR 0018 allows, is not offered: it would make almost every redose a new experience and split its dose totals, which then understate what was taken in one session.
- A valid stored window that is not a preset (from an import, or a zero) is listed in its place and stays selected; it is never rounded or replaced until the user picks another value.
- The value is written through `SettingKey.groupingWindow`, whose validation now uses `isValidGroupingWindow` (whole minutes from 0 to 72 h, unchanged). The key name and the existing providers do not change, so logging reads the same value.
- The screen says, next to the choice, that the window applies only to new ingestions and does not regroup past experiences.

### Read failures fail closed and visibly

- When a key's stream fails (`SettingsStorageException`, or the database is not open), its row shows the value in use and says that the setting could not be read: the last value read when one was (a failure after a good read keeps it, in the row and in the app), else the default. The row is disabled until the setting has been read and while it fails, a switch also while it is read again, and the choice is checked against the setting just before it is written: nothing is written while it is read again or fails, so no write can replace a stored value the app could not see. The rest of the screen keeps working.
- When a stored value is invalid (`SettingSource.invalid`), the row shows the default in use and says that the stored value could not be understood; the control stays enabled, and only the user's own choice writes a new value (as ADR 0026 allows), including choosing the default itself. Nothing is ever written to "repair" a value on its own.
- (Amended 2026-12-23) The switch that hides substance names is the one row whose value in use is not the default when its setting is invalid or cannot be read: names are then hidden, and it says so (ADR 0052).
- A failed write shows a message and leaves the previous value in place.

### Custom units

- A "Custom units" screen lists every unit by substance, active units first, then archived ones under an "Archived" heading, each labelled as archived in text (not only by color). Each unit shows its name, the unit, and the dose of one unit with every significant digit it has (rounded only to the 15 significant digits every dose keeps, ADR 0016), "The dose is an estimate" when flagged, or "dose unknown". Rows that could not be read are counted in a visible note, and a unit whose custom substance is missing is listed under "Unknown custom substance".
- Units are created and archived, archived units can be restored, and a unit no ingestion counts in can be deleted. Archiving keeps every value, so ingestions counted in the unit keep their dose; an archived unit only leaves the logging screen's list (ADR 0026). The screen does not edit units: `CustomUnitInUse` makes a unit that ingestions count in unchangeable in meaning, so the only path for such a unit is "archive it and create a new one", which never changes the meaning of a past dose. A unit that is not used can be deleted, active or archived, after a short confirmation and without an undo. (Amended 2026-12-27: until then no unit could be, so a custom substance whose only unit was never used could not be deleted either.) Planned ingestions and rows that cannot be read count as use, and the use is checked again in the transaction of the delete. A used unit has no delete button and says why; when the use cannot be read, no unit has one and the screen says so.
- The form asks for the substance, the unit's name ("blue pill"), the unit ("pill"), the dose of one unit and the estimate flag (`lib/features/settings/domain/custom_unit_input.dart`). The dose is read with `parseDoseText` (`lib/features/substances/domain/dose/dose_text.dart`), the one dose parser the logging form uses too (ADR 0027):
  - an empty dose is "unknown" (null), never zero;
  - zero is refused, because every dose counted in that unit would then read as nothing;
  - digits with at most one separator, `.` or `,`, with digits on both sides. A decimal keypad follows the device region, not the app's language (on iOS a Spanish-region keypad shows only `,` in an English app), so either separator is read as decimal, except where it could be a thousands separator: a separator followed by exactly three digits is refused whatever the language (`1.000`, `1,000`, `12.500`, `1.500`, `1,500`), with a message asking for a form that can only mean one thing, such as `1.5` or `1500`, rather than guessed. Reading `1.500` as 1.5 in English would understate the dose a thousand times for someone used to European grouping, and the same holds for `1,500` in Spanish. A whole part of 0 cannot be grouping, so `0.125` and `0,250` are accepted, as are fractions of other lengths (`1.25`, `1.2500`). Two separators (`1.000,5`) are refused too. The text keyboard was not chosen: it would show letters on a numeric field;
  - at most 15 significant digits (leading zeros and trailing decimal zeros do not count): any such decimal reads back from the nearest double as the same text, so what is stored is what was typed, never silently rounded;
  - a value from 0.000001 to 1000000 in the base unit. The bounds are far beyond any dose of one pill, drop or tab in µg, mg, g or mL, and keep a positive value from ever reading as 0 or overflowing;
  - names are trimmed and white space collapsed; blank is refused.
- Doses are shown with `formatDoseText`, as the logging form and the experience show them (ADR 0027): the shortest text that reads back as the stored double rounded to 15 significant digits (`150.2`, `8,03` in Spanish), with the language's decimal separator and no grouping separator, never padded with binary noise. A value outside the accepted range (from an import) is written in plain digits (`0.00000000000000000001`), never as 0 and never with an exponent, which reads as a dose of 1 at a glance. (Amended 2026-12-12: this screen used to keep the exponent and show binary noise; one formatter now shows every dose alike.)
- **Base unit.** A dose per unit is counted in the substance's base unit (ADR 0027: a custom substance's units, or the dataset's dose units of the route logged). The form and the list show it next to the dose ("1 pill = 100 mg"). A unit is refused for a catalog substance whose dose ranges use different units on different routes (mg orally, µg on another route) or that has no dose range at all, with an explanation in words: its dose per unit would mean a different amount on another route, or nothing the logging screen can offer. A dose that was typed keeps its unit: when the substance is counted in another one afterwards (its own page changed it, or another substance was chosen), the form says so and does not save until the dose is entered again.
- The substance picker lists the user's custom substances whose name contains the search, then the dataset catalog through ADR 0025's search. A unit stored before this rule, or imported, whose substance has no single base unit is listed with its dose and "no single base unit" instead of a guessed one.
- A unit whose custom substance is missing (an import, a failed read) is listed under "Unknown custom substance" without the archive action, and says in words that it cannot be archived or restored until its substance is back (an unused one can still be deleted): the data layer refuses to write a unit whose custom substance is not stored, so offering the action would only fail.

### Export, import, wipe and licenses

- Export, import and "Wipe everything" are listed, disabled, with "Available in a later version" (Phase 5). (Amended 2026-12-16: Export is built and opens its screen, ADR 0045. Amended 2026-12-22: "Wipe everything" opens the wipe, ADR 0043, "The screen".)
- "Licenses" opens Flutter's `showLicensePage`. The spec does not forbid it: it is offline, localized, and lists every package license plus Inter's OFL notice (`registerFontLicenses`). Its legal text names the app's license and the dataset attribution. The Phase 7 licenses screen replaces it with the full attributions of `DATA_LICENSES.md`. (Amended 2026-12-26: it now opens the app's own screen, ADR 0068.)

### About and legal notice

- An "About" section shows the version (`appVersion`), "GPL-3.0-or-later", the dataset attribution (substance data derived from PsychonautWiki, CC BY-SA 4.0; base file curated from PsychonautWiki Journal, GPL-3.0-or-later), and that the journal never leaves the device (the optional dataset download is the only connection, and it sends no journal data).
- The "Not medical advice" notice reuses the welcome screen's text, so the two never diverge.

## Consequences

- Two keys join the four of ADR 0026; export (UC-11) and wipe (UC-14) must include and delete them like the others.
- The licenses page is Flutter's until Phase 7. (Amended 2026-12-26: ADR 0068.)
