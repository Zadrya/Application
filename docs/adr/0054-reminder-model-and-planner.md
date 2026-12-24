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
- No frequency alert outlives its custom substance: a replace by a file without reminders deletes the ones whose custom substance it takes away (ADR 0041). A row that is in that state all the same is left out of the export, like the color of a deleted substance, so it blocks neither an export nor a merge.
- A row that `Reminder` refuses is skipped and reported by a read, and refuses an export, like any other unreadable row (ADR 0040).

### Storage

`ReminderRepository` (`lib/features/reminders/data/`) follows the reads and writes of ADR 0026.

- A new reminder is refused (`ReminderSlotTaken`) when a stored one has its slot, on or off: the screen edits that one. The same holds for an alert that moves to another substance.
- Two rows an import left with one slot stay, and can be edited or deleted. Turning one on is refused while the other is on; the app never turns one off by itself.
- Deleting a custom substance deletes its frequency alert, as it deletes its color.

### Planner

`planNotifications` (`lib/features/reminders/domain/reminder_planner.dart`) is a pure function from the reminders, the ingestions, the curve model's results, the device's clock and the current time to the notifications to have pending. It keeps no state: the caller replaces everything pending with the new plan.

- **What counts**: only the user's own doses (owner), and never a planned one. A dose that is not planned but starts after now (the clock was set back) was taken all the same, so the redose alert uses it, for its time and for its silence: without it the alert would come early. Hydration and the frequency alert count it only from its start.
- **When**: only times after now, nearest first, at most 64, which is what iOS keeps pending. At the same moment the frequency alert goes first, then the redose alert, the supplement and hydration. A later notification can be left out until the next plan.
- **The places**: when there are more than 64, the frequency and redose alerts have theirs first, since hydration every 30 minutes would otherwise fill the list before the redose time of a long experience. Of the places left, supplements have half (the odd one too) and hydration the other half, nearest first in each, and what one of the two does not need goes to the other. Supplements do not simply come before hydration: they repeat every day without an end, so a single one would take every place and hydration would never come.
- **One per slot**: if two enabled rows hold one slot in spite of the repository, the one with the smallest id counts.
- **Hydration**: every interval, counted from the first dose of the stretch of overlapping effects that is running, strictly before its end. The end is that of the effects, without the afterglow. When some phases are missing and there is no total, or one that the known phases disprove, nobody knows it (ADR 0017, Amendments 2026-12-23 and 2026-12-24), and the reminders go on for 24 hours after the last moment taken, or for the known phases when they are longer: stopping at the known phases would leave the user of Datura without them after 4 hours, as the peak begins. One dose never makes them go on for more than 24 hours because of an unknown end alone, since drinking too much is a risk too. A later limit on hydration can cut them shorter and needs no change to this rule. A redose keeps the rhythm. The notification is about the experience of the last dose taken that is active then. A dose without any duration data, or with only an afterglow, gives no active time, so it gives no reminder.
- **Supplement**: every day at the wall clock time of the zone the device is in. A time the clock jumps over comes as much later as the jump, never earlier; a time that comes twice rings the first time only; a date the zone skipped does not ring twice.
- **Redose**: one alert per substance, over all routes and experiences, at the time the redose form suggests (`suggestRedoseTime`, ADR 0036): the latest start of the offset of all its doses, so another dose moves it later, rounded up to the next whole minute. The planner calls the form's rule instead of having its own, so the alert never has a time the form would not give. The form counts planned doses and the planner does not, since they have not happened. With an approximate curve the time is the end of the longest total (ADR 0017), and the notification is marked as an estimate. Its text never calls a redose safe: it only says that the effects are estimated to be wearing off (owner).
- **No redose alert on missing data**: the alert is silent whenever the form gives no time for lack of data: while a dose of the substance without a curve, or without a known end, counts. That is 24 hours without durations; with known phases that do not say when the effects end, 24 hours, or those phases when longer, and then the afterglow (ADR 0019, Amendment 2026-12-23). The planner also asks the form as of the start of the dose that sets the time. A dose that still counted then keeps the alert silent when the plan is made again later, so an alert never appears out of a silence that only time ended.
- **Frequency**: the count of Stats (ADR 0022), a redose included, by the local date of the zone each dose was logged in, from the first day of the window (today and the days before it that fill it). There is no last day: a dose that happened can be dated tomorrow, after a flight from Tokyo to Los Angeles or when its zone was read as `UTC`, and it was taken all the same. It fires at once when the count is at the threshold or above and a dose just logged (`justLogged`) is in the window, so every further use alerts again and planning again does not.
- **The output has no text**: identifiers, the kind and the estimate mark only. `substanceRef` is a dataset name in clear, so whoever writes the text asks the setting that hides names first. The label of a supplement is the user's own text and can name a substance too, so it follows the same setting: hidden, the notification does not show it.

## Consequences

- Nothing calls the planner yet. The slice that schedules must plan again at every start and after any change of the journal, the reminders, the dataset or the device's zone, and pass the ingestions logged since the last plan.
- The planner sees only the rows that could be read. When a read of the journal skipped one (`ReadProblem`, ADR 0026), it may be the last dose, so the caller must stay silent about redose: it plans without the redose alert until the journal reads whole.
- Open, to be decided by the owner before the slice that schedules lands: a limit on hydration. Doses with an unknown end that are 24 hours apart or less join into one stretch, so the reminders can go on day and night without a break: SAM-e every day, with a reminder every hour, gives nine between 23:00 and 07:00 each night. Too much water and broken sleep are harms too.
- A frequency notification has the time of the plan itself, so the caller shows it at once instead of scheduling it: a system refuses or drops a time that has passed.
- Supplements run out when the app is never opened: a plan holds 64 notifications at most, about two months of one supplement and less with several. The scheduling slice can use a repeating system notification instead, if it keeps the rules above.
- A frequency alert is lost when the app dies between storing a dose and planning. Repeating one at every start would be worse.
- Times are instants. After travel west, a supplement planned before it would ring early on the local clock until the next plan, so the scheduling slice should hand supplements to the system by wall clock time if it can.
- When the device's zone is only the `UTC` fallback, the caller passes the system's local offset, never the one of UTC (ADR 0032).
- Without exact alarms a notification can come late, never early (owner).
- Once a release has shipped an export, a new key or a wider limit is a new `formatVersion` (ADR 0040).
