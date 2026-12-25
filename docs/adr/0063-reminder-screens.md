# 63. Reminder screens

- Status: accepted (decided under the owner's delegated autonomy; what the owner had settled before is marked "owner")
- Date: 2026-12-24
- Amended: 2026-12-25 (planned doses, asked for by the owner)

## Context

UC-09 asks for a place to "enable each type, set times and thresholds; the first activation asks for notification permission", with one edge case, "permission denied (visible state and a link to system Settings)" (docs/SPEC.md). The model, the plan and the way to the system exist (ADR 0054, ADR 0055). The spec does not say what a refused permission does to the switch, what the user sees when a reminder may not come, or how the limits of the reminders are told. A reminder the user trusts and that never comes is worse than none, so these screens say what does not work.

## Decision

### The screen

- Settings has one row, "Reminders and alerts", which opens a screen of its own (`/settings/reminders`, `lib/features/reminders/presentation/`). Everything about reminders is there, so the shared Settings screen stays short.
- Every kind is off until the user turns it on (docs/SPEC.md). The screen says what each one does and does not do: the redose alert never says that another dose is safe (owner), only the user's own doses count (owner), and hydration has its limits (ADR 0054).
- It says that notifications can be late, since the app asks for no exact alarm (owner).
- **One switch for the redose alert, one for hydration.** An import can leave several rows of one kind (ADR 0054). The switch then stands for the one the planner uses, the enabled one with the smallest id, or the first when none is on. Turning it off turns off every one of them at once. A new interval is written to that row only: another one keeps its own, and shows it when it is the one in use.
- **The interval of hydration** is one of 30, 45, 60, 90, 120, 180, 240 and 360 minutes. Another valid one, from an import, is listed in its place and never rounded, as the grouping window (ADR 0029).
- **A reminder that cannot be read** is shown as such and can be deleted, without a guess of what it was. It never fires.
- **Turn everything off** switches every row off, also one that cannot be read, and then takes back the reminders that are pending and on show (`cancelAll`). The live display is not one of them, so the text speaks of reminders and alerts only. It deletes nothing, so it asks for no confirmation. If the system does not confirm, the screen says that a notification may still appear. If the rows cannot be written nothing is cancelled, and it says that nothing changed: the next plan would bring everything back.

### Supplements

- There can be many, since a routine has several times. They are listed by time of day, each with its switch and a button to its form.
- **The form** has a time, which starts empty and must be chosen, and the user's own words, which may be empty: the notification is then the neutral one (ADR 0055), as every one is while names are hidden, and the form says which of the two holds. A form that filled in a time would let a user save one nobody chose.
- **Saving a new one turns it on**, and the button says so: whoever writes a reminder wants it. A change keeps it on or off.
- The clock is that of the place where the device is (ADR 0054), and the screen says so.
- **The screen says that these reminders run out**: 64 notifications is all iOS keeps, so without the app being opened one supplement stops after about two months, and eight after about a week. Hydration reminders can take up to half of the places while an experience is active. Coming back to the app fills the places up (ADR 0054, Scheduling), and nothing can while it is closed. The screen also says to open the app once after a trip, since the times follow the new clock only then.
- **A switch and a form change different things**: the switch writes only whether the reminder is on, and a form never writes that. The question for the permission can take a while, and a form can be open meanwhile, so neither undoes the other.
- Deleting one asks first, since its text cannot be brought back. One that is already gone counts as deleted. Two can have the same name, so the question and the button to the form say the time too.
- The forms are pages the navigator owns, without a link of their own: nothing opens one from outside.

### Frequency rules

- One rule for each substance (owner), so they are listed by its name, each with its switch and a button to its form. A second rule for a substance is refused with a message that points at the first.
- **A substance is chosen once.** The form of a stored rule changes only its numbers: another substance is another rule.
- **What a number is**: a whole number, from 1 to 100 uses and from 1 to 365 days (ADR 0054). Anything else is refused with the limits, never rounded or cut to them.
- **The app suggests no number**, and both fields start empty: a value filled in would read as a recommendation. The form says that no number is known to be safe, also while it shows an error. The screen says that staying below the number does not make a use safe.
- The screen says when it alerts: as a dose is logged, and again with each further use while the count is at the number or above, a redose counted too (ADR 0054).

### Planned doses

- One switch of its own (owner, 2026-12-25), off at first like the others, for every planned dose of the user's own.
- **The form of a planned dose has the same switch**, right under "Planned", while the dose is still to come and is the user's own: that is where someone thinks of a reminder. It is there for a new dose, a planned redose and a stored planned dose, and not when one is marked as taken. It is the same setting, and the text under it says that it holds for every planned dose. It is stored at once, not with the form, as a switch of settings is.
- A choice for each dose was not made: it needs a column, a migration and another export (ADR 0054), and a second place to look when a reminder does not come.
- Turned on there, it asks for the permission in the same way, and the form says so while notifications are not allowed. The way to the system settings stays on the reminders screen.
- While the reminders cannot be read the form shows no switch, and the dose can be logged all the same.
- The texts say that the notification is about a plan. None says that it is time to take the dose or that it is safe.

### The permission

- It is asked for when a reminder is turned on while no other is, and never at another time. The question comes before the row is written, so the plan that follows the write already has the answer.
- **A refusal does not undo the choice.** The reminder is on, and the screen says that nothing can appear, with a button to the page of the system settings. Switching it back off would hide the reason, and the user would have to find the switch again after allowing notifications.
- The app does not ask again while a reminder is on: the systems show their question once or twice and then answer by themselves. The button is the way.
- On Android the permission is also that of the channel: a user who blocks only "Reminders" there gets the same message (ADR 0055).
- **A question that is never answered** keeps the switch disabled until the screen is left. The question is the system's own dialog, so it is in front of the app until then, and a second one would ask twice.
- The permission is read when the screen opens and each time the app is in front again. If it was allowed meanwhile and the last plan had ended without it, a new plan is made.

### What the screen says when a reminder may not come

One message at the top, the first of these that holds, while any reminder is on. A reminder that is turned on without the permission says so at once too, since the top may be out of view:

| State | Message | Action |
| --- | --- | --- |
| The permission is `notAllowed` | nothing can appear | the system settings |
| The last plan could not be made, or the system refused it (`failed`) | reminders may not come as planned | try again |
| The system did not answer a call in time (`unknown`) | reminders may not come as planned | none: the gateway writes the plan again by itself |
| The permission could not be read | reminders may not appear | the system settings |

- With no reminder on, a plan that could not be made, `failed` and `unknown` mean that an old notification may still appear, and the screen says so. The gateway is `failed` without a plan once the system has refused three times to cancel an old alert (ADR 0055).
- `ReminderScheduler` keeps whether its last plan could be made: until now nothing told the user (ADR 0054, Consequences).
- **Doses that cannot be read** silence the redose alert (ADR 0054), bring no hydration reminder of their own, and are missing from the count of a frequency rule, so its alert can be missing. Each of the three says so while it is on. So does the reminder of planned doses: a planned dose that cannot be read has none.
- When the system settings cannot be opened, the screen says where to look.

### Hidden names

While substance names are hidden, every notification has the same neutral text (ADR 0055), so a hydration reminder and a redose alert look alike. The screen says that, and that names inside the app are not hidden: whoever hides names could take the names on this screen for a failure of that setting.

## Consequences

- A user can have a reminder on that never appears, if the permission was refused and the message ignored. The message is on the reminders screen only, not on the Settings row.
- A frequency alert or a due reminder that the system refuses when it is shown is lost without a message (ADR 0054).
- Turning everything off forgets which reminders were on.
