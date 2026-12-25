# 52. Substance names outside the app

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23
- Amended: 2026-12-24 (When a file replaces the journal, decided by the owner)

## Context

"Substance names visible by default; a Settings toggle hides them in widgets, Live Activities and notifications" (docs/SPEC.md, "Widgets and Live Activities"), and "the user decides what is visible outside the app" (Principles, Discretion). The Settings tab lists it as "Lock Screen visibility". The choice is stored as `privacy.hideSubstanceNames` (ADR 0026).

A setting whose stored value cannot be understood, or that cannot be read, shows its default (ADR 0026, ADR 0029). Here the default means visible: a damaged value would put the names of someone who hid them on their Lock Screen. The spec does not say what happens then, nor what "hidden" leaves on show.

## Decision

### When names may be shown

One pure rule, `mayShowSubstanceNames` (`lib/features/surfaces/domain/name_visibility.dart`):

| What reading the setting gave | Names outside the app |
| --- | --- |
| nothing is stored | shown, the default of the spec |
| a stored `false` | shown |
| a stored `true` | hidden |
| a stored value that cannot be understood | hidden |
| an error, or no value yet | hidden |

It fails closed because the two mistakes are not equal: a name hidden by mistake is an inconvenience the user sees and can undo, a name shown by mistake on a Lock Screen cannot be taken back. An absent value is not a failure: it is what every user has who never touched the switch.

### One way to know it

`substanceNamesVisibleProvider` (`lib/features/surfaces/application/`) is the only thing a widget, a notification or a Live Activity asks. Nothing else decides from `hideSubstanceNamesSettingProvider`, whose value is the default when the stored one is invalid. It is false until the setting has been read, so what puts names outside the app listens to it, instead of reading it once, and updates what is already on show when it changes.

### What hidden means

Hidden means neutral text only: that something is active or due, and when. Not only the name goes, but whatever tells the substance or the session apart: the experience's title, the route, the dose, a companion and the substance's color. A color or a dose is enough for someone who has seen the app.

### One switch

One switch, "Hide substance names", in a section of Settings called "Lock Screen visibility", for every surface. A switch per surface would let someone hide names in one place and believe they are hidden in all. Its text says what is hidden and where, and is as true while the app shows nothing outside itself as once it does. It speaks of the Lock Screen, widgets, notifications and Live Activities only: the app switcher shows the app's own screen, which this does not hide (docs/SPEC.md, Non-functional requirements).

It holds for what was shown too: names go from what is on show, from what is pending, and from the notification history of Android, except on Android 11, where no app can delete them and the text under the switch says so (ADR 0055, The notification history).

The question about the live display has an answer without names, which turns this switch on: it is not a second one (docs/adr/0062-live-display.md, The answer).

The switch follows ADR 0029, "Read failures fail closed and visibly", with one difference: the value in use while the setting loads, and when it is invalid or cannot be read, is "hidden", not the default. So it shows as on, and when the setting is invalid or cannot be read it says in words that the names are hidden and why. An invalid value is replaced only when the user moves the switch; a setting that cannot be read cannot be changed.

### When a file replaces the journal

Replacing the journal from a file keeps substance names hidden, unless the file clearly says to show them (decided by the owner, 2026-12-24). The rule is `hidesNamesAfterReplace` (`lib/features/backup/domain/import_replace.dart`), for a file that has settings:

| The file says | The device hides them, or its setting cannot be understood or read | The device shows them, or nothing is stored |
| --- | --- | --- |
| `false` | shown | shown |
| `true` | hidden | hidden |
| nothing, or anything else | hidden | shown |

Until then a file that said nothing put the setting back to its default, which shows the names: the mistake that cannot be taken back. A file without settings (PsychonautWiki Journal) leaves the setting as it is.

The setting is read, and `true` stored, in the transaction that replaces the journal, so what is outside the app never sees anything in between. When the database fails on that read, the whole replace fails and rolls back: the setting is as it was, and the names are hidden while it cannot be read.

## Consequences

- Widgets, notifications and Live Activities (the next slices of Phase 6) each need a neutral form, and a test that nothing listed above is in it.
- To replace an invalid value with a stored "hidden", the switch goes off and on again. Doing nothing keeps the names hidden.
- An export writes a value it cannot understand as hidden (ADR 0040), which is what it means here. That holds for files written since 2026-12-24: an earlier one left the setting out, and an import cannot tell that from a setting nobody touched.
