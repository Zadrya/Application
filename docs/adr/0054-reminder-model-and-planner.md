# 54. Reminder model and planner

- Status: accepted (the points marked "owner" decided by the owner on 2026-12-23, the rest under the owner's delegated autonomy)
- Date: 2026-12-23
- Amended: 2026-12-25 (the reminder of planned doses, asked for by the owner)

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
| `planned` | none | none |

- **The columns of the table do not change.** They fit as they are; the types check what SQLite cannot. Only the list of kinds in its `CHECK` grew with `planned`, in place, since nothing has shipped (ADR 0010).
- **Hydration** has a shortest interval because drinking too much water is a risk of its own.
- **The redose alert** has no setting: it covers every substance the user takes.
- **The reminder of planned doses** has none either: it covers every dose the user plans. A choice for each dose would need a column, a migration and another export.
- **A frequency alert** is about one substance, with one rule per substance (owner).
- **Several rows of one kind** can exist, since imports merge by id. Only one enabled reminder may hold a slot: hydration, redose, planned doses, or the frequency of one substance. Supplements have no slot, because a routine can have several times.

### Export and import

- The export document holds `Reminder` values. `schedule` and `params` get their shape in `formatVersion` 1, in place: ADR 0040 allows it until a release ships an export, and there is none. The kind `planned` came the same way on 2026-12-25.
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

- **What counts**: only the user's own doses (owner), and never a planned one, except for the reminder of planned doses, which counts nothing else. A dose that is not planned but starts after now (the clock was set back) was taken all the same, so the redose alert uses it, for its time and for its silence: without it the alert would come early. Hydration and the frequency alert count it only from its start.
- **When**: only times after now, nearest first, at most 64, which is what iOS keeps pending. At the same moment the frequency alert goes first, then the planned dose, the redose alert, the supplement and hydration. A later notification can be left out until the next plan.
- **The places**: when there are more than 64, the frequency alerts, the redose alerts and the planned doses have theirs first, since hydration every 30 minutes would otherwise fill the list before the redose time of a long experience. Of the places left, supplements have half (the odd one too) and hydration the other half, nearest first in each, and what one of the two does not need goes to the other. Supplements do not simply come before hydration: they repeat every day without an end, so a single one would take every place and hydration would never come.
- **One per slot**: if two enabled rows hold one slot in spite of the repository, the one with the smallest id counts.
- **Hydration**: every interval, counted from the first dose of the stretch of reminders that is running, strictly before its end. The end is that of the effects, without the afterglow. When some phases are missing and there is no total, or one that the known phases disprove, nobody knows it (ADR 0017, Amendments 2026-12-23 and 2026-12-24), and it counts as active for 24 hours after the last moment taken, or for the known phases when they are longer: stopping at the known phases would leave the user of Datura without reminders after 4 hours, as the peak begins. A redose keeps the rhythm. The notification is about the experience of the last dose taken that is active then. A dose without any duration data, or with only an afterglow, gives no active time, so it gives no reminder.
- **Limits on hydration** (owner, 2026-12-24): "hydration reminders stop 24 hours after the first dose, and none comes between 23:00 and 08:00 unless a dose was logged in the last 6 hours". An active time that nobody knows the end of made them necessary: SAM-e every day joined into one stretch without an end, with nine reminders between 23:00 and 07:00 every night. On 2026-12-25 the owner decided that every new dose of a short one brings its own reminders, even late in a long session (below). They are read like this:
  - **A short dose brings its own reminders** (owner, 2026-12-25). Short means that its effects are known to end within 12 hours, the default window of ADR 0018. Its reminders come for as long as its own effects last, also when more than 24 hours have passed since the first dose of the session, but never 24 hours after its own start or later. That limit is not from the owner: it was added in review, as only a dose with a long time range reaches it, and a wrong month in the end of one of MDMA would otherwise bring hundreds of reminders, at night too. Before, two doses of tramadol, at 22:00 and 09:30, took the reminders away from MDMA at 21:00, because all of it was one session. So did gabapentin at 22:00, 07:30 and 14:00.
  - **For a longer dose, or one that nobody knows the end of, the 24 hours stay**, or SAM-e every day would have no end again. They count from the first dose of its session, and nothing comes for it 24 hours after that dose or later, also while its effects last. A dose belongs to the session when a dose of it is still active and one was taken in the 12 hours before, the default window of ADR 0018 (`defaultGroupingWindow`, inclusive, from the last moment taken). The user's own window is not used here either: it says how the journal is grouped, and must not change when a reminder comes. **A short dose asks this only of short doses**, so it starts a session of its own after a longer one. A longer dose taken after the short one then counts from it, so its limit comes later rather than earlier.
  - **Another session** while effects still last moves the limit for its own doses only: those before it keep theirs, so creatine, active for 36 hours, brings nothing after its own 24.
  - **A dose before the limit** does not move it within the session, and one at the limit or later starts another session.
  - **The rhythm is that of the running stretch**: a dose taken while reminders still come, or exactly when they end, adds none of its own times. Two rhythms would bring two reminders close together, and starting again at each dose would bring none to whoever takes doses less than an interval apart. A daily dose taken a few minutes earlier each day keeps its times too. A dose taken once the reminders have ended starts another stretch, with its own rhythm.
  - **The night** is that of the clock of the zone the device is in, with its changes of daylight saving time, and with the system's local offset when the zone is only the `UTC` fallback. 23:00 is quiet and 08:00 is not. A reminder in the quiet hours is dropped, not moved to 08:00: the rhythm brings one at most an interval later, and one for each dropped would come together.
  - **The last 6 hours** are measured at the time of each reminder, from the time the dose was taken and not from when it was written down: a late entry says nothing about a recent dose. A time range counts from its last moment. Exactly 6 hours still counts. Any own dose that was taken counts, also one without duration data, but never a companion's, a planned one or one after now. The effects must still be active too.
  - **What it does**, every hour, in the device's time:

    | Case | Reminders |
    | --- | --- |
    | SAM-e every day at 09:00 | 10:00 to 22:00 and at 08:00, every day; none at night |
    | A short dose every 5 hours, for two days | every hour until the effects of the last one end, the night too |
    | SAM-e, five minutes earlier every day | the same times every day |
    | MDMA at 21:00, whatever was taken since the evening before | at least five, until its effects end at 03:00 |
    | One dose at 22:00 | every hour until 04:00, if the effects last; with an unknown end again from 08:00 to 21:00 |

  - **What it costs**: whoever keeps redosing a short one, each dose while the one before is still active, has reminders for more than 24 hours, the night too while a dose is at most 6 hours old. The owner knows and accepts it. In a session of longer doses the limit can come later than 24 hours after the first dose of all, when a short one started another session. Late is the safer error.
  - **What stays silent**: a longer dose, or one without a known end, brings nothing after the 24 hours of its session, also when it was taken shortly before.
  - A test takes every bundled route at 22:00, and again at 09:30, or at 07:30 and 14:00, alone and with coffee, and fails when one takes a reminder from MDMA at 21:00 the next evening.
  - A daily dose late in the evening brings up to six reminders in the night after it, as the owner's words say.
- **Supplement**: every day at the wall clock time of the zone the device is in. A time the clock jumps over comes as much later as the jump, never earlier; a time that comes twice rings the first time only; a date the zone skipped does not ring twice.
- **Redose**: one alert per substance, over all routes and experiences, at the time the redose form suggests (`suggestRedoseTime`, ADR 0036): the latest start of the offset of all its doses, so another dose moves it later, rounded up to the next whole minute. The planner calls the form's rule instead of having its own, so the alert never has a time the form would not give. The form counts planned doses and the planner does not, since they have not happened. With an approximate curve the time is the end of the longest total (ADR 0017), and the notification is marked as an estimate. Its text never calls a redose safe: it only says that the effects are estimated to be wearing off (owner).
- **No redose alert on missing data**: the alert is silent whenever the form gives no time for lack of data: while a dose of the substance without a curve, or without a known end, counts. That is 24 hours without durations; with known phases that do not say when the effects end, 24 hours, or those phases when longer, and then the afterglow (ADR 0019, Amendment 2026-12-23). The planner also asks the form as of the start of the dose that sets the time. A dose that still counted then keeps the alert silent when the plan is made again later, so an alert never appears out of a silence that only time ended.
- **Frequency**: the count of Stats (ADR 0022), a redose included, by the local date of the zone each dose was logged in, from the first day of the window (today and the days before it that fill it). There is no last day: a dose that happened can be dated tomorrow, after a flight from Tokyo to Los Angeles or when its zone was read as `UTC`, and it was taken all the same. It fires at once when the count is at the threshold or above and a dose just logged (`justLogged`) is in the window, so every further use alerts again and planning again does not.
- **Planned doses** (owner, 2026-12-25): one notification for each dose the user planned for a time after now, at that time.
  - A dose that was taken has none, nor has a companion's. No data of the substance is needed.
  - The time is the start of the dose, also of a time range, and it is an instant: in another time zone it comes at the same moment, not at the same clock time. The text says the time as the journal does, on the clock of the zone the dose was logged in, or the device's when nobody knows that zone.
  - Two doses planned for one time bring two notifications: each is an entry of its own to look at or to mark.
  - It is the most specific thing a user asks for, so it has its place before supplements and hydration, also months ahead.
- **The output has no text**: identifiers, the kind and the estimate mark only. `substanceRef` is a dataset name in clear, so whoever writes the text asks the setting that hides names first. The label of a supplement is the user's own text and can name a substance too, so it follows the same setting: hidden, the notification does not show it.

### Scheduling

`ReminderScheduler` (`lib/features/reminders/application/`) joins the planner to the gateway of ADR 0055. `ZadryaApp` keeps it for the whole run.

- **When it plans**: each time the launch becomes ready, so also after a wipe that was cancelled in the same process, since the gateway forgets its plan when a wipe stops it; after a write to the reminders, the ingestions or the custom substances; when another dataset is in use; after the live display has asked for the permission to notify, which on Android the reminders use too (ADR 0062); and when the app comes back from the background, when the device can be in another zone and supplements can run out. Losing the focus for a moment is not a reason.
- **Bursts**: a change waits 300 ms for the ones that come with it. The wait is not extended, so changes that never pause are planned too.
- **Nothing is replaced without a reason**: replacing a plan loses a notification that is due and that the system has not shown yet. So a plan stays when what is still to come is the same, or when the new one only adds later notifications, at least half of the 64 places are still taken and the plan was filled in the last 12 hours. An alert about a dose is never such a later one that can wait: a dose planned months ahead is written at once. A plan that only gets later ones keeps one that is due and not shown yet, and shows it at once, unless its reminder is off or it was due a day ago or more: a clock that is set a year ahead would otherwise show the whole plan at once. It is lost when the system does not list what is pending: the plan is then cancelled and written again without knowing which ones were shown, and a missing reminder is better than one that comes twice.
- **Supplements are filled up when the app comes back**, at least 12 hours after the last time. With the half alone, one supplement opened on day 31 kept 32 days, and eight opened on day 4 kept 3. 12 hours are well under a day, so whoever opens the app once a day, at an hour that varies, has it filled each day, and long enough that whoever opens it often has the plan written twice a day at most: writing it takes a call to the system for each of the 64. They are measured, and not a change of the date, so no time zone is needed. With one supplement a day a plan lasts about two months, so opening the app once a month is enough. What a user with eight a day sees, each plan being eight days of them:

  | The app is opened | What comes |
  | --- | --- |
  | Every day | Every reminder, with seven to eight days always ahead |
  | Once a week | Every reminder, with one day to spare. If hydration is active when the app is opened, the plan can hold only about four days of supplements, and the others are missing until the app is opened again |
  | Once a month | The reminders of the first eight days after each opening, then none for about three weeks |

- **A redose alert is a reason of its own**: a write to the ingestions or the reminders, or another dataset, while one is pending cancels it (below), and a plan that has one again is written whole, also when it is the same as before.
- **A redose alert goes before the plan**: as soon as a write to the ingestions or the reminders, or another dataset, can have moved one, every pending redose alert is cancelled, a late one too (alarms are inexact), and the plan then puts back what still holds. A missing alert is safer than one that comes too early for the last dose. A late alert is never put back, because a plan holds only what comes after now, so it is also lost when the change was about something else. A late supplement or hydration reminder is lost with it when the new plan has a redose alert, since that plan replaces everything pending: with a supplement due at 14:00 and still not shown at 14:05, and a redose alert for 16:00, switching off an unrelated reminder brings back the alert of 16:00 and not the supplement. Writing back only the alert would keep it, but the gateway would need a second way to write a plan, with its own rules for the names, the permission and a plan that changes meanwhile. A reminder that is lost because it was already late does not justify that. A plan whose reads are older than such a change brings no redose alert, and the plan that follows it does. The return to the app and a new name of a custom substance move no alert and cancel none.
- **The reads are made for the plan**, after the changes that led to it, and not kept. With only supplements the journal is not read, and with no reminder on nothing but the reminders is: what is pending is then cancelled, and nothing else is written.
- **Doses just logged** come from the journal's own write (`IngestionRepository.logged`): a new dose, or a planned one that is marked as taken. An import, any other edit and a restore are not. The next plan that can be read takes them all, so one that was deleted before it is not logged again by its restore.
- **A frequency alert** is shown at once, apart from the plan. One that the system refuses is lost, never repeated.
- **Rows that could not be read**: with a skipped ingestion there is no redose alert, not even one that was pending. A reminder that cannot be read is skipped. A custom substance without a readable name gets the neutral text.
- **A read or a plan that fails** (the journal, the dataset, the custom substances) does not replace what is pending with an emptier plan: hydration and supplements stay, and so does a redose alert if nothing changed since it was planned. After a change the redose alerts are gone, and stay away until a plan succeeds. An earlier process may have ended before it saw to the last dose, and the ids do not tell the kinds (ADR 0055), so while this process has made no plan a failure, or a change, cancels everything pending. A plan has 30 seconds for its reads and its computation; one that takes longer has failed, and a late result is not used. It is tried again after 5 seconds, 30 seconds and 2 minutes, and so is a plan the system refuses. Then only a new reason to plan helps. Without the permission, or during a wipe, nothing is tried again.
- **The time zone** is read for each plan. When it is only the `UTC` fallback, or the time zone database does not know it, the system's local offset counts (ADR 0032).
- **In another isolate**: a plan with hydration and the redose alert takes about 150 ms for 5,000 ingestions and 600 ms for 20,000 on a desktop processor, compiled ahead of time, nearly all of it for the redose alert, and a phone is slower. Checking 5,000 stored rows takes about 30 ms more (not compiled ahead of time). A frame has 8 ms, so both happen in another isolate, and handing the journal over takes 1 to 2 ms. A plan with only supplements stays where it is.
- **Nothing waits for it**: a dose is stored before anyone is told, and no failure of a plan reaches the write or a log.
- **Nothing here asks for the permission** (UC-09: the first activation does).

## Consequences

- The redose alert of an earlier dose can still come at its old time, too early for the new dose, if the app dies in the moment between storing the dose and cancelling the alert, or if the system refuses to cancel it. The next start plans again.
- When planning keeps failing there is no redose alert after a change; the reminders screen says so (ADR 0063). In a new process hydration and supplements are missing too, until a plan succeeds.
- A change of the device's zone while the app stays in front is seen at the next plan.
- Supplements run out when the app is not opened: a plan holds 64 notifications at most, about two months of one supplement and a week of eight, counted from the last time the app filled them up. The hydration reminders of an active experience take up to half of the places, and each redose alert takes one, until the app is opened again after they have passed. A repeating system notification could replace them, if it keeps the rules above.
- A frequency alert is lost when the app dies between storing a dose and planning. Repeating one at every start would be worse.
- Times are instants. After travel west, a supplement planned before it would ring early on the local clock until the next plan, which the return to the app makes. Hydration keeps the quiet hours of the old zone until the app is opened again, so a reminder can come at night on the new clock. The system is given instants, not wall clock times.
- Without exact alarms a notification can come late, never early (owner). The text of a planned dose therefore says the time it was planned for, and not "now".
- A planned dose loses its reminder when, after its time and before the system has shown it, which can take some minutes on Android, the alerts about doses are cancelled and planned again, since a plan holds only what comes after now. That happens after each write to the ingestions, after a change of any reminder, and when another dataset is in use. It also happens without any change when the app is opened after its process ended: the first plan of a process does not know what is pending, and replaces it. Showing it from the new plan could bring it twice, because the system may show it at the same moment, and never twice matters more.
- With a planned dose pending, each write to the journal writes the whole plan again. A supplement or hydration reminder that is due and not shown yet at that moment is lost, as with a pending redose alert.
- Once a release has shipped an export, a new key or a wider limit is a new `formatVersion` (ADR 0040).
