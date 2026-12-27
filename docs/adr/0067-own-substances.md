# 67. The user's own substances

- Status: accepted (decided under the owner's delegated autonomy)
- Date: 2026-12-26

## Context

The spec asks for custom substances with a name, a unit and a description (docs/SPEC.md, Logging an ingestion and Substances). The data layer had them (ADR 0026), and an import can bring them (ADR 0041, ADR 0042), but no screen offered to create, change or delete one, so a substance outside the catalog could not be logged. The spec does not say what a name may be, what happens when it is a catalog name, or what may change once doses are logged. ADR 0019 asks for a warning on a catalog name.

## Decision

### Where they are

- **In the logging picker**, a button under the list adds one, with the search as its name. It is there with other matches too, but below them and never as one of them: the catalog entry has the data, so it comes first. After saving, logging goes on with the new substance.
- **In the Substances tab**, the same button, and the user's own substances above the catalog's, found by the same search. A class filter leaves them out, since nobody knows their class.
- **Each has its own page** (`/substances/own/:id`), with its unit, description and color (ADR 0066), and the way to edit and delete it. The forms are pages the navigator owns, without a link of their own.
- Every place that offers one says that it has no data, and its page says that no data does not mean safe.

### Names

- A name or unit is one line, trimmed, with every run of white space made one space, and without the characters nobody sees that reorder the text or make two names look the same (zero-width spaces, marks of writing direction, controls). It needs something to see: a symbol or an emoji is enough.
- **Limits**, in code points: a name 60, what a widget or a notification shows whole (ADR 0053); a unit 20; a description 1000. A longer text is refused with the limit, never cut. A value an import brought longer is kept until the user changes it.
- **Two of the user's own never get the same name**, compared as in the search: without case, accents, spaces and punctuation. They could not be told apart in the lists, a notification or a warning, and the doses of one substance would split in two histories. The form refuses the name and offers the substance that has it. An import can still bring two (ADR 0041), and each can be edited without a new name.
- **A catalog name or alias is a warning, not a refusal**, compared in the same way. The form names the catalog substance, says what the user's own would lack, and offers the catalog one; the button to save then says "anyway". Refusing would take away the names of what the user really has, such as a product sold under a street name. The comparison is wider than the one of the interaction check (ADR 0019, exact but for case and outer spaces): "2CB" is not checked as 2C-B, so there the warning matters most.

### What the page says about interactions

The check on logging does find something for some of them (ADR 0019): a name that is a catalog name is checked as that substance, and a name such as "Lithium" is in the lists of others. A page that only said "no data" would contradict the warning, so it names the catalog substance it is checked as, or the substances that list it, by severity, through the same `InteractionIndex`. A name that is almost one of those ("Lithium carbonate") is still not found; that known false negative stays.

### Change and delete

- **The unit cannot change while an ingestion or a custom unit, an archived one too, refers to the substance** (`CustomSubstanceInUse`, ADR 0026), and the form says why. A custom unit's dose is counted in it, and the import already treats another unit as another substance (ADR 0041). The name and the description can change: an ingestion refers to the substance by its id, so its name is never lost, and past doses show the new one.
- **One in use cannot be deleted.** The page says how many ingestions and custom units use it instead of offering the button. Deleting the doses with it was not made: that would remove history from a page that does not show it.
- Deleting asks first, and takes its color and its frequency alert with it.

### Logging with one just created

The form uses the name of the chosen substance itself for the interaction check, not only the list from the database, which can arrive later: without the name, a "Lithium" just added would be logged without its warnings.

## Consequences

- Names outside the app follow the rules that exist: hidden with "Hide substance names", and cut to 60 (ADR 0053, ADR 0055). The export, the import and the wipe need no change.
- The limits are the form's, not the database's: a file with a longer name is still imported.
- Renaming a substance changes what the check finds for it, in both directions.
