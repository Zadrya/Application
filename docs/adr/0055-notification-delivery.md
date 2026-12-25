# 55. Notification delivery

- Status: accepted (the permissions decided by the owner on 2026-12-23, the rest under the owner's delegated autonomy)
- Date: 2026-12-23

## Context

The planner says which notifications should be pending (ADR 0054). Something has to give them to the system and take them back: when the plan changes, when substance names are hidden (ADR 0052) and when everything is wiped (ADR 0043). The spec asks for "local reminders without a server" through `flutter_local_notifications` (docs/SPEC.md, "Architecture and stack"). A notification puts text from an encrypted journal in the hands of the system, so what it says and what stays on the device are decided here.

This record covers the way to the system. `ReminderScheduler` gives it its plans (ADR 0054, Scheduling). Every reminder stays off until the settings screen, and nothing asks for the permission.

## Decision

### The plugin

`flutter_local_notifications` 23.2.0. Its Android, iOS and Dart sources were read:

- It opens no connection and declares no component. Its manifest adds two permissions, `VIBRATE` and `POST_NOTIFICATIONS`.
- It needs `compileSdk` 37 and core library desugaring (`desugar_jdk_libs`, GPL-2.0 with the Classpath Exception, compatible with GPL-3.0-or-later). `compileSdk` only chooses what the code is compiled against; `targetSdk` stays 36 (ADR 0006).

### Permissions

- `POST_NOTIFICATIONS`: without it Android 13 and later show nothing.
- `RECEIVE_BOOT_COMPLETED` (owner): Android forgets every alarm at a restart, and the plugin sets them again.
- **No exact alarm** (owner). Alarms are inexact, so a notification can be late, by minutes or more while the phone sleeps, and is never early. Both systems drop the fraction of a second, which would be early, so times are rounded up to the next second.
- `VIBRATE` is removed from the merged manifest. The vibration of a notification channel is played by the system, not by the app.
- No push permission or entitlement.

Both receivers of the plugin are declared by the app and are not exported.

### The gateway

`NotificationGateway` (`lib/features/reminders/application/`) is the only user of `LocalNotifications` (`lib/core/platform/`), apart from the wipe.

- **One run at a time.** Every request waits for the one before it. A plan replaces everything pending, also the alarms the plugin does not list (see "Alarms without a list entry").
- **The last plan wins.** A run whose plan is no longer the last one stops before its next notification.
- **A crash between cancelling and scheduling** leaves fewer notifications, the nearest ones, and never one of the old plan next to one of the new. The next plan completes them, so the scheduler plans each time the launch becomes ready. Once per process is not enough: a wipe makes the gateway forget its plan, and one that is cancelled brings the tabs back in the same process.
- **The redose alerts can go without a plan** (`cancelDoseAlerts`; when, is in ADR 0054, Scheduling): pending ones are cancelled one by one and leave the plan too, so that no rewrite for the language or the names brings them back, and the same plan is written again when it comes. What is on show stays. If the gateway does not know that what is pending is its plan, or the system refuses, everything pending goes, and what is left of the plan is written again. This does not wait for the names.
- **What is due is shown at once**, also when a newer plan follows.
- **The system can show one while its plan is replaced**, after the gateway has read what is pending and before that is cancelled. The gateway then finds it on show with the id it had, and does not show it again, also when that run fails and another one writes the plan. A new plan keeps these ids for the reminders that stay as they were, since the old one can still come when the system refuses to cancel it. That holds too for an alert about a dose that was cancelled before the new plan was made.
- **At most 64** are pending, the nearest first (ADR 0054).
- **Nothing before the names are known.** Until the launch is ready and the setting has been read, a plan waits and nothing is removed: it would replace names the user allows with neutral text. What is shown at once does not wait, and is neutral. A setting that cannot be read, once the database is open, counts as hidden.
- **Results are typed**: done, superseded, waiting, not allowed, held by the wipe, unknown, or failed. An error of the plugin can quote a notification, so its text is dropped where it is caught.
- **Without the permission** nothing is given to the system, and what was pending is cancelled: it would otherwise appear the day the user allows notifications.

### Alarms without a list entry

On Android the plugin sets an alarm, which holds the text, and writes its list afterwards, without waiting for the disk. A process killed in between leaves an alarm that the plugin neither reports nor cancels. So the app's `NotificationDataHandler` cancels alarms by their id, listed or not:

- when a plan is replaced, those of all 256 ids, so that no old notification comes next to the new ones;
- when names are hidden, also at the next start, those of ids 128 to 255, and what is on show with these ids;
- in the wipe, all of them.

The handler answers how many it found. Without an answer the run has failed: an alarm may be left. It runs also when the plugin fails or does not answer, for example because its list cannot be read, and the run has still failed then: the entry stays in the list. A list that cannot be read stops no removal, whether names are visible or not: the old plan is cancelled by its ids before the run fails, so an alert that a newer dose moved later never comes at its old time. What is on show stays while names are visible.

The Android integration test runs the handler on real alarms: it finds one by its id alone, for a removal and for the wipe. It does not cover the removal of a notification on show: `tool/android-integration-test.sh` gives the emulator of CI the permission, so one is shown there, but no test checks that a removal takes it away. docs/manual-checks.md covers it.

### A call that is not answered

The system may never answer a call, or answer after a minute. A call cannot be taken back: it can still do its work long after the app stopped waiting. The harm decides what then happens: an alert that comes **too early** for the last dose is the worst, a **missing** one is safer, and a **late** one is the least of the three.

Options weighed:

| Option | Early | Missing | Late |
| --- | --- | --- | --- |
| No limit, as before | An old redose alert stays pending, since nothing cancels it | Every later plan, until the app starts again | |
| A limit, and then nothing new until the late call answers | The old alert is cancelled if the system takes the cancel | The same as before when the answer never comes | |
| A limit for a whole run | As for the limit per call | A long plan on a slow phone is given up although each call is answered | |
| **A limit per call, then go on, and repair when the late call answers** (chosen) | Only when a late call sets an old alert, until its answer or the next plan | None, if the system answers the next calls | After the limit |

The second option seems safer and is not: what a late call can still do is the same whether something newer was written or not, and it only adds missing alerts.

- **The limit is 5 seconds for each call to the plugin or to the handler.** They answer in milliseconds. A limit that is too short costs little, because the answer repairs it. It is half of the 10 seconds the wipe waits, so the handler still gets its turn in the wipe when the plugin does not answer. Asking for the permission and opening the system settings have no limit: they wait for the user, and nothing waits for them.
- **What was given up goes no further.** After a call that is not answered, an operation makes no more calls, except the part of a removal that cancels by id. So only a single call to the system can still have an effect, and never the rest of a loop. An `initialize` that does not answer is asked again the next time, and the notification that waited for it is not given to the system.
- **A run whose call is not answered has failed**, and the next one starts. A plan cancels everything pending before it writes, and writes nothing if that is not answered.
- **When a late call answers, the plan in use is written again**, whole, after everything pending is cancelled. This removes an alert that the call set and brings back one that it cancelled. Without a plan, what a late call set is cancelled. The ids of late calls are not given to others, so none takes the place of a newer notification. An `initialize` that answers late counts as nothing done, since the notification that waited for it was never sent.
- **A repair that the system refuses is made again after 5 seconds**, and so is any other writing of the plan that nobody waits for, such as the one after the names are hidden. The late answer that caused it does not come twice, and `ReminderScheduler` only repeats its own plans, so an old alert would otherwise stay, or a plan stay away. A call that is still late and can change something puts it off until its answer, a late read does not, and a newer plan or the wipe ends it.
- **An old alert that cannot be cancelled without a plan** is told after the third refusal: the state is `failed` until everything is cancelled, a plan is written or the wipe runs. Not earlier, since the next try mostly cancels it.
- **After three failures in a row** the plan is not written again, and the state is `failed`: a system that is late with every call would otherwise be asked for ever. What a late call set is still cancelled, with three attempts of its own. Any writing of the plan that succeeds starts the count again, and so do a new plan and a change of the names or the language.
- **Removing names and removing old alerts do not wait for each other**: when names cannot be removed, everything pending is cancelled all the same.
- **What is pending is read once at the end**, after a plan was written and after the redose alerts were cancelled. iOS answers a removal before it has removed anything (`cancel`, `cancelAll` and `cancelAllPendingNotifications` of the plugin have no completion there), so its answer proves nothing. An old notification that is still listed, or a new one that is not, makes the run a failure, which is tried again. It costs one call after up to 64.
- **`unknown`**: while a call that changes something is late, nothing counts as done. The outcome is then `unknown` where it would be `done`, or `notAllowed`, which says that nothing is pending. The gateway does not say that the system has the plan. Its state, for the screens, is how the last plan ended: a failure, or `unknown`, tells them that reminders may not come as planned.
- **The wipe waits for every call, given up or not.** `stop()` completes only once the system has answered them all, so the wipe is unfinished if one never does, as before. A late answer during the wipe writes and cancels nothing, and after it only the plan of the new journal is written.

Reference cases, each with a call that hangs for longer than the limit:

| Call that hangs | Meanwhile | Then | Expected |
| --- | --- | --- | --- |
| a list or the permission | a newer plan | never answers | the newer plan is written, and is `done` |
| `cancelPending` | a newer plan | never answers | the newer plan is written, and is `unknown` |
| `cancelPending` | a newer plan | works late and removes it | the newer plan is there again, and is `done` |
| `schedule` of a redose alert | a newer plan without it | works late and sets it | the alert is gone, the newer plan is there |
| `schedule` of a redose alert | the redose alerts are cancelled | works late and sets it | the alert is gone, the rest is there |
| `schedule` | nothing | works late | it is pending once |
| none: one that is due is shown by the system between the list of what is pending and `cancelPending` | the plan is filled up | the run ends, or fails and the plan is written again | it is shown once |
| `schedule` with the id of one that was shown, when a plan is filled up | nothing | works late, or is refused and sets it all the same | it is pending once, and the one that was shown does not come again |
| `show` of one that came due while the plan was written | nothing | works late | it is shown once |
| the same | nothing | fails late | it is shown then |
| every call, each time | nothing | answers late | it is not asked for ever |
| every `schedule` | nothing | works late | it is not asked for ever, and no alert is left |
| `schedule` of an old alert | a newer plan | works late, and the repair's `cancelPending` is refused once | the alert is gone 5 seconds later, the newer plan is there |
| the same | a newer plan, and names are hidden | works late, and the repair's `cancelFrom` is refused once | the alert is gone at once, the newer plan is there 5 seconds later, without names |
| `schedule` of an old alert | no plan, and a text changes before the 5 seconds end | works late, and the `cancelPending` after it is refused once | the alert is gone with that change |
| `cancelPending` | a newer plan | works late, and the first `schedule` of the repair is refused once | the newer plan is there again 5 seconds later |
| `initialize`, for one that came due | nothing | answers late | it is shown then |
| `show` with a name | names are hidden | works late | no name is on show |
| `cancel` of a redose alert | nothing | works late | the alert stays gone, the rest is there |
| any | the wipe starts | answers | `stop()` ends only then, and nothing is written |
| any | the wipe starts | never answers | `stop()` never ends |

### What a notification says

| Kind | Names visible | Names hidden |
| --- | --- | --- |
| Hydration | a reminder to drink some water | the neutral text |
| Supplement | the user's label | the neutral text |
| Redose | the effects of the substance are estimated to be wearing off | the neutral text |
| Frequency | the threshold the user set for the substance was reached | the neutral text |
| Planned dose | a dose of the substance was planned for that time | the neutral text |

- The title is always "Reminder". The neutral text only invites to open the app, and is the same for every kind (owner: hidden means neutral text, with no hint). Hydration has it too, although its own text names nothing, because it tells that an experience is active. What is left is that a notification exists, and when.
- A redose text never says or implies that taking more is safe, and says so when its time is approximate.
- The text of a planned dose says that it was planned, and for when: it can come late, so "now" could be wrong. It never says that it is time to take it, nor that it is safe, and it holds no amount.
- A setting that is unread or unreadable counts as hidden, as in ADR 0052.
- **Ids say whether a text is neutral**: 0 to 127 for the neutral one, 128 to 255 for any other. So the others are removed without reading any text, also by a process that did not write them. When names are hidden, everything pending is cancelled and written again and what is shown with another text is removed; if the app ended first, the next start does it. Neutral ones on show stay, unless the channel is cleared (The notification history).
- The ids do not tell the kind. A range for redose would let a new process cancel only those, but it would change the numbering that alarms already set and the Android handler share, and tell the kind of a neutral notification to whoever reads the plugin's file. So a process that did not make the plan cancels everything pending instead.
- When names are shown again, pending ones are written with them. Ones on show are left as they are.
- On Android every notification has private visibility, so a Lock Screen set to hide sensitive content shows only that the app has one. iOS has no such choice per notification: the user's "Show Previews" decides.
- **The payload** is a link of ADR 0056 or empty. Its type is `AppLink`, so a name cannot be put there. An experience link holds the id of the experience, a UUIDv7, whose first 48 bits are the time it was created, in clear. So a neutral notification has no link, and a tap on it only opens the app. While names are visible the link is there, and that time with it.
- On Android the text uses the big text style, so a long one can be opened in full: "The time is approximate." comes last and would be cut off.
- One Android channel, `reminders`, with a neutral name in the language of the app. A channel per kind would list the kinds in the system settings. The app makes it itself before it gives any notification to the plugin, a scheduled one too, and a failure to make it is a failure of that call. That also gives the channel its name in the language of the app. The plugin makes one that is missing when a scheduled notification comes (`channelAction: createIfNotExists`). With `update` it makes none, Android drops a notification without a channel, and neither says so: that was the case until 2026-12-25. The user can block the channel alone, and Android then still says that the app may show notifications, so a channel without importance counts as a missing permission. A missing one tells nothing of a block, which comes back with it. So the app makes it before it looks whether it may show a reminder: when the first one is turned on, and before it gives one to the system. Without a reminder it makes none.
- The small icon is a plain clock, drawn for the app, instead of the launcher icon. It stays a clock now that the app has its icon: at 24 dp and in one color, the sun over the hill reads as the head and shoulders of a person (ADR 0059). The resource shrinker cannot see that it is used, so `res/raw/keep.xml` names it.

### The notification history

From Android 11 the user can turn on a history of notifications in the system settings. It keeps the title and the text of each one for 24 hours, whatever the app does with the notification afterwards. The sources of Android 11 to 16 say what an app can do about it:

- From Android 12, deleting a channel also deletes its history, and the list of its notifications that were dismissed. Making it again with the same id does not bring them back, but does bring back what the user chose for the channel, a block included.
- On Android 11 (API 30) it does neither, and nothing else an app can do reaches the history.

So, for the channel of the reminders and that of the live display (docs/adr/0062-live-display.md):

- **While names are shown the history is left alone.** The user allows names on this phone, and its history is part of it.
- **When names are hidden**, a channel in which a name may have been is deleted and made again at once. Without the channel nobody could tell that the user had blocked it.
- **A file** without any name in the private storage, `named-channels/<channel>`, says that a name may have been there. It is written before the system gets the name, also for one that is only pending, and a name that cannot be noted is not given. It is deleted only after the channel. So an app killed in between clears it at the next start, and later starts leave it alone.
- **The wipe always deletes the channels**, and does not make them again. Only the wipe does: "Turn everything off" (ADR 0063) cancels the reminders and leaves the channel, its history and the file, so names that are hidden later still clear it.
- **A channel that the system refuses to delete does not stop the wipe**, unlike a notification that it does not cancel. The names can then stay in the history for up to 24 hours, and the user is not told. A wipe that never ends would lock the user out of the app for it. It is very unlikely: in the sources of Android 12 to 16 an app may not delete the default channel, one that a foreground service or (from Android 14) a user-initiated job uses, or (on Android 16) one that the system reserves for itself, and the app has none of these. Only the Android of a maker could refuse for another reason.
- `NotificationHistory.kt` does this. For the reminders, `cancelFrom` is the call that hides names. Before Android 12 hiding names leaves the channels as they are, since it would delete nothing.

What it costs: with a channel, Android takes away everything on show in it, and every notification of the app that the user had snoozed, of the other channel too. One with a name should go anyway. A neutral one can go with it, when it came before names were shown, or in the other channel. It happens only when names are hidden after a name was given, and in the wipe.

What stays: on Android 11, names for up to 24 hours. There, and only there, the app says so under "Hide substance names", on the wipe screen and with the outcome of a wipe. It says that the phone can keep them, not that it does, since an app cannot know whether the history is on; and what the user can do: turning the history off deletes it (there is no button that clears it, read in the sources of Android 11), under Apps & notifications > Notifications > Notification history. Makers can call these menus something else. From Android 12, only the name in a notification whose alarm Android had already sent when names were hidden: it can come after the channel was cleared, and then be in the history for a day.

### Taps

- The plugin gives the link of a tapped notification to `notificationTapsProvider` (`lib/navigation/`), which hands it to `AppLinkInbox.receive`, the one way in (ADR 0056): it refuses any text that is not a link, and any link while the launch does not lead to the tabs.
- The app starts to listen at every start, also with no reminder on, since a notification of an earlier process can be tapped. That initializes the plugin, which writes only the name of the icon and, on iOS, how to present in the foreground.
- It initializes first and asks then which tap started the app: iOS keeps a tap for that question only until the plugin is initialized, and gives the later ones to the callback.
- A tap whose link never arrives, or not in time, still opens the app.

### What stays on the device

| Where | What | Protected by |
| --- | --- | --- |
| Android, `shared_prefs/scheduled_notifications.xml` | the whole of each pending notification, text included, as plain JSON | the app's sandbox and the device's encryption, not the database key |
| Android, the system's alarms and shown notifications | the same text, in memory | the system |
| Android 11 and later, the notification history of the system, if the user turned it on | the title and the text of each one shown, for 24 hours (The notification history) | the system |
| Android, `named-channels/reminders` | nothing: that it exists says that a name may have been given | the app's sandbox |
| Android, `shared_prefs/notification_plugin_cache.xml` | the name of the icon | nothing private in it |
| iOS, the system's store of pending and delivered notifications | the text and the link | the system |
| iOS, `UserDefaults` | how to present in the foreground | nothing private in it |

So a name that is visible in notifications is also outside the encrypted database while the notification is pending, which hiding names ends. Android's backup rules exclude the whole `sharedpref` domain (ADR 0012), and `make backup` checks it.

### The wipe

- The gateway registers its stop with `workInFlightProvider`: the run under way ends before its next notification, the plan is forgotten, and nothing requested before or during the hold is written after it, also when a call of the system outlasts the wipe. A plan asked for meanwhile is refused, not kept.
- The step that deletes the files first cancels every reminder through the plugin. On Android it does not use the `cancelAll` of the system, which would also take the live display (ADR 0064). On Android `NotificationDataHandler` then cancels the alarm of each of the 256 ids, cancels what is shown with one of them, deletes `scheduled_notifications.xml`, waiting for the disk, and, only for the wipe (`cancelAll(forWipe: true)`), deletes the channel with its history (above). It does so even when the plugin fails or does not answer.
- The alarms are cancelled by id because the plugin's own "cancel all" only knows its list.
- `shared_prefs/` is never emptied: the wrapped database key is in it.
- A failure, or no answer in 10 seconds, does not stop the other files from being deleted. The wipe stays unfinished and the next start repeats the step, as after a crash. The erase of a journal that cannot be read is the same wipe (ADR 0061), and one that its last check stops leaves the notifications as they were.
- Left behind: on Android 11 the history of the last 24 hours, if the user turned it on; the icon's name, and the permission the user gave.

## Consequences

- An overdue notification appears late: several can come together after a restart of the phone.
- A notification that was due but that the system had not shown yet is lost when a new plan replaces it, since a plan holds only what comes after now, unless the new one only adds later ones: it is then shown at once, if it was due within the last day. Also then it is lost when the system does not list what is pending: everything pending is cancelled, and nobody knows whether it was shown. So the scheduler leaves a plan alone while it holds (ADR 0054, Scheduling, which also says when a late one is lost because a redose alert is written again). It cannot in the first plan of a process, which does not know what is pending: a supplement that was due five minutes ago, and that the system had not shown yet, is lost when the app is opened after its process ended.
- A reminder that the user dismisses in the moment the plan is written again can come a second time: nothing on show proves then that it came.
- **A late call can bring back an old redose alert**, too early for the last dose, in the time between its effect and its answer, and if it takes effect and never answers, until the next plan. Android runs the calls one after the other, so there the cancel of the newer plan comes after it; iOS promises no order. The app cannot prevent it, as it cannot take a call back.
- On iOS the reading at the end can come before a removal has its effect, and what happens after it is not seen. Such a removal takes the new notifications with it, and the state says `done` wrongly: reminders are then missing, but no old one is there. A plan that differs brings them back, or the next start of the app: the same plan is not written again. The wipe does not read, so there it counts on the answer.
- When repairs keep failing, an old redose alert can stay until the next reason to plan, and a return to the app from the background is one. The state is `failed` then, and the reminders screen can say so.
- A `cancelAll` of the wipe that works only after a second wipe has finished in the same process can remove the first plan of the new journal, which then misses until the next reason to plan. Nothing old can come back that way.
- While a call never answers, every new reason to plan writes the plan again, which loses a notification that is due and not shown yet, and a wipe ends as unfinished and is completed at the next start (ADR 0043).
- If the app is killed right after names are hidden, before they were removed, and is not opened again, a notification with a name can still appear, or stay on show. This holds a moment longer than the removal itself: the plugin saves its list with `apply()`, which reaches the disk later. If the process dies before that, any removal (hidden names, a new plan, a cancel) is undone in the list, the next restart of the phone sets the old alarm again, and it can appear until the app is opened. The next start removes names that are hidden, and the next plan removes the rest. The wipe is not affected, because it waits for the disk. The same holds while the launch fails: nothing is removed until the database opens, or until it is erased.
- In a wipe that ends after the key is gone and before the files step, notifications can still appear until the app is opened again.
- An alarm that Android had already sent when names were hidden or the wipe ran can show its notification once. After hiding names the next start removes it. After a wipe no start does, because the wipe is over by then: the plugin makes the channel again for it.
- An update of the plugin can move its preferences: a test compares the names with the pinned source, and fails first.

### Not proven

There is no device or emulator where this was written, and iOS builds only in CI. On the Android emulator of CI the integration test finds a reminder that is shown, and one that was scheduled, in the list of the system. Unproven until docs/manual-checks.md is run: that notifications appear on iOS and on a real phone, that a channel vibrates without `VIBRATE`, the look of the icon, the delay of inexact alarms in Doze, the restart, the Lock Screen, and the wipe with something pending and shown on a real phone.
