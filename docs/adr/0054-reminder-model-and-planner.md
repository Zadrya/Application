# 54. Reminder model and planner

- Status: accepted (the points marked "owner" decided by the owner on 2026-12-23, the rest under the owner's delegated autonomy)
- Date: 2026-12-23

## Context

The spec has two reminders, "hydration during an active experience, and a supplement routine at a configurable time", and two alerts, the redose time "when the curve enters offset" and a "configurable threshold of uses per substance within a window of days", all off by default (docs/SPEC.md, "Reminders and alerts", UC-09). The `reminder` table exists since schema v1 with a kind and two JSON columns whose content nothing defined (ADR 0010, ADR 0040), and an import can already bring rows (ADR 0041). The spec does not say what the columns hold, which limits the values have, or when exactly each kind fires.

## Decision

### Model

`Reminder` (`lib/features/reminders/domain/reminder.dart`) is one type per kind. The JSON columns hold exactly these keys, all required, and a key of another kind is refused:

| Kind | `schedule` | `params` |
| --- | --- | --- |
| `hydration` | `everyMinutes`: 30 to 360, 60 offered first | none |
| `supplement` | `minuteOfDay`: 0 to 1439, every day | `label`: the user's words, may be empty |
| `redose` | none | none |
| `frequency` | none | `substanceRef`; `uses`: 1 to 100; `windowDays`: 1 to 365 |

- **The database schema does not change.** The columns fit as they are; the types check what SQLite cannot.
- **Hydration** has a shortest interval because drinking too much water is a risk of its own.
- **The redose alert** has no setting: it covers every substance the user takes.
- **A frequency alert** is about one substance, with one rule per substance (owner).
- **Several rows of one kind** can exist, since imports merge by id. Only one enabled reminder may hold a slot: hydration, redose, or the frequency of one substance. Supplements have no slot, because a routine can have several times.

### Export and import

- The export document holds `Reminder` values. `schedule` and `params` get their shape in `formatVersion` 1, in place: ADR 0040 allows it until a release ships an export, and there is none.
- A frequency alert refers to a substance as an ingestion does, so the same rules hold: a custom substance must be in the file, and a merge follows the reference to the device's substance or its copy (ADR 0041).
- A file may hold two reminders with one slot, since a merge can leave a journal with two and that journal must still be exported. Imports arrive switched off, so they never notify twice by themselves.
- A row that `Reminder` refuses is skipped and reported by a read, and refuses an export, like any other unreadable row (ADR 0040).

### Storage

`ReminderRepository` (`lib/features/reminders/data/`) follows the reads and writes of ADR 0026.

- A new reminder is refused (`ReminderSlotTaken`) when a stored one has its slot, on or off: the screen edits that one. The same holds for an alert that moves to another substance.
- Two rows an import left with one slot stay, and can be edited or deleted. Turning one on is refused while the other is on; the app never turns one off by itself.
- Deleting a custom substance deletes its frequency alert, as it deletes its color.
