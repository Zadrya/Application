# 64. The live display on Android, an ongoing notification

- Status: accepted (no exact alarm, no new permission, no foreground service and what hidden names leave decided by the owner; the rest decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-25

## Context

UC-10 asks for an ongoing notification on Android while an experience is active. ADR 0062 decides when it is on show and gives the native side a port, `LiveDisplayPort`. ADR 0053 says what it may show. This record is about the Android side of the port, where the system has rules of its own: it takes notifications away without a word, and lets the user do it.

## Decision

`LiveDisplay` (`LiveDisplay.kt`) decides, in Kotlin without Android, and is tested. `AndroidLiveDisplay.kt` is the thin layer over `NotificationManager`, and `AndroidLiveDisplay` in Dart (`lib/features/surfaces/data/android_live_display.dart`) is the port, on the channel `io.github.zadrya.app/live_display`.

`LiveDisplayPort.forPlatform()` gives it to the app on Android. Only a stored yes starts one (ADR 0062): before it the app only looks, no notification channel is created, and the system asks nothing.

### What it shows

- **Names shown**: the substance as the title, "Since the last ingestion", and the elapsed time, which Android counts by itself (`setUsesChronometer`). Opened, it has the active layout of the widget, with the curve, its words and its dates, in a card of the widget's own colors: those are known to reach their contrast, and the background of a notification is not. `WidgetPlan` and `CurveLine` draw it (ADR 0058).
- **Only when all of it fits.** Android does not tell an app how much room a notification has. `LiveDisplayRoom` counts with the least: 144 dp of height, and the smallest width of the screen less 100 dp. On a common phone at a common text size the curve fits. Where it does not, the opened notification is text: until when the effects may last, or that it is not known, always with a date. So a curve is never without its words.
- **Names hidden**: "Since the last entry" and the time, and nothing else. No layout of ours, no dose, curve, end or link.
- **A tap opens the app** as its icon does, and nothing in it.
- **A button, "Remove"**, in both. Before Android 14 an ongoing notification cannot be swiped away, so without it only Settings could end it.
- **Silent**: a channel of low importance, without a badge. The channel is called "Elapsed time": a long press on the notification shows that name, with names hidden too, and in the system settings, where it is listed from the first one until a wipe. The system keeps what the user chooses there, for 30 days also after the channel was deleted (below).
- **Texts are in the language of the system**, as in the widget, and change with the next change of the content.
- **Only on the phone** (`setLocalOnly`): the question speaks of the Lock Screen, not of a watch.
- **It is not one of the "Live Updates" of Android 16.** They need another permission.

### On the Lock Screen

The answer of the user in Zadrya never overrides the choice made for the whole phone:

| The phone shows on its Lock Screen | With names | Without names |
| --- | --- | --- |
| all notifications | the whole of it | the neutral one |
| notifications, without what is sensitive | the neutral one (`setPublicVersion`) | the neutral one |
| none | nothing | nothing |

So with names its visibility is private, not public: public would show the name on a phone set to hide what is sensitive. The neutral one is public, since it has nothing to hide.

### At its end

`setTimeoutAfter` has the system take it away at `showUntil`, without the app, an alarm of ours or a permission. Every change sets it again. A content that is over, or later than now because the clock was set back, is not shown at all, and a change to one ends what is there. Android has no longest life, so `maxLife` is null.

**No foreground service.** It is not needed: an ongoing notification stays without a process, counts by itself and ends by itself. The app only has to run to change it, and then it is open or was just used.

### Why it is gone

Android does not say why a notification is not there any more. It sends the delete intent when the user swipes one away, and also when the time given to `setTimeoutAfter` is over: seen on the emulator of CI, Android 15 (API 35), on 2026-12-25. So the intent alone is no proof.

| What happened | How it is known | `look` answers | What ADR 0062 makes of it |
| --- | --- | --- | --- |
| the button "Remove" | the app hears it, for sure | `endedByUser` | stays away until a later dose |
| swiped away (Android 14 and later) | the delete intent | `nothing` | before its end, the same; after its end, it was over |
| its end | the delete intent | `nothing` | it was over |
| a forced stop of the app | nothing tells | `nothing` | as swiped away |
| the phone restarted, or the app was updated | another boot count, or another time of the last update | `endedBySystem` | starts again when the app is opened |
| notifications were forbidden | the permission or the channel | `notAllowed` | comes back once they are allowed |

- **`nothing` for a swipe is on purpose.** To tell a swipe from the end the app would have to keep the end of the experience outside the encrypted database. The rule of ADR 0062 already has it there, and reads `nothing` before the end as "by hand". What is lost: when it was swiped away and the app is opened only after its end, another experience that is still active may be shown.
- **A receiver hears it**, `LiveDisplayReceiver`, not exported and without a process that is always there. It writes one of three words to a file. The intent only has a random number that says which start it is about, so late word of an earlier one does not touch the one on show.
- **The file**, `live-display` in the private storage, has the word, that random number, the boot count and the time of the last update of the app. Nothing of the content, no time of the journal. It is there from a start to the next end, and backups exclude it like everything else (ADR 0012). If it cannot be written, the live display is shown all the same and only the reason is lost.
- **A removal by hand wins over a later restart.** With the word of the button or of the delete intent in the file, the boot count and the update no longer matter: `look` still says `endedByUser`, or `nothing` after a swipe. Only one that was still on show, as far as the app knows, is `endedBySystem`. Android cannot tell these from a restart, and they start again when the app is opened: a phone that loses power before the receiver wrote the word, and a forced stop of the app that is followed by a restart or an update.
- **Swiped away while a change is on its way**, Android can show it again. The receiver then takes it off, since the user meant it.

### In the notification history

From Android 11 the user can turn on a history of notifications. It keeps the title and the text of each, so a name, for 24 hours, whatever the app does with the notification. From Android 12 it is deleted with the channel; on Android 11 nothing the app can do deletes it. What this means for every notification of the app, and what the user is told, is in ADR 0055.

- **While names are shown, the history is left alone**, also at the end: the user allows names on this phone, and the history is part of it.
- **When names are hidden** the channel is deleted and made again, if a name may have been in it. The one with the name goes with it, and the neutral one is a new notification: for a moment there is none.
- **A file says that a name may have been in it**, `named-channels/live_display` in the private storage, empty. It is written before the name is given, and a name that cannot be noted is not given. It goes only after the channel. So an app killed in between does it again: with the next change without a name, or at the next start, when names are still hidden and nothing of the live display is on show.
- **While one is on show the channel is not deleted under it.** The change without a name does it, or, when it is ended instead, its end: the file is no longer empty then, which says that names were hidden meanwhile. An end that only failed to clear the channel is `failed` too, although nothing is on show: it errs towards not showing.
- **The wipe always deletes the channel** and does not make it again. A missing channel says nothing of a block by the user, which comes back with it: so a start makes the channel first, and then looks whether it may show anything. The price: after a wipe, a yes with only this channel blocked gives no message at once, since the look before the start finds nothing blocked. Settings says it once the start was refused.
- **What it costs**: with a channel, Android also drops every notification of the app that the user had snoozed, those of the reminders too, and one without a name that was snoozed before names were shown and hidden again. It happens only when names are hidden after one was shown, and in the wipe. A live display that was snoozed goes that way too when the channel of the reminders is cleared. `look` then says `nothing`, which ADR 0062 counts as ended by hand, so it stays away until a later dose.

### An answer comes when the system has done it

`notify` and `cancel` return before the system has acted, and it drops changes without an error when an app sends too many. A dropped change could leave a name on the screen that is hidden now. So each drawing has a random number of its own, and an answer waits until the list of active notifications has it, or has none after an end: for two seconds at most, and then it is `failed`, which ADR 0062 follows with an end. That list also has what was accepted and is not drawn yet, so `done` means accepted, not drawn: a notification that the system cannot draw is taken away a moment later, without a word. The calls run in one queue of the process, off the main thread, with what the receiver hears.

### Next to the reminders

The reminders of ADR 0055 have ids below 256 and no tag. The live display has the id 1000 and a tag, on a channel of its own.

- **`LocalNotifications.cancelAll` used Android's own `cancelAll`**, in the plugin and in `NotificationDataHandler`, which also takes the live display. The app would then have read that as ended by hand. On Android it now cancels what is pending, what the list of the shown ones has, and every id of a reminder. `shownIds` leaves the live display out.
- **Ending the live display** cancels that one notification, and no reminder.
- **The wipe does both**, each in its step.

### In the wipe

`end` is the first step that deletes files (ADR 0043), also in a process that starts only to finish a wipe: it needs nothing that is remembered. It deletes the file too, and the wipe empties the directory afterwards. While the `wipe-pending` marker authorizes a wipe, or cannot be read, `start` and `update` are `refused`, and the receiver writes nothing (`WipeMarker.kt`, as in ADR 0058).

### What the system gets

The notification itself, as with the reminders. No intent has anything of the journal, nothing is logged, and the content is written to no file.

## Consequences

- In battery saver or with the phone asleep the end can come some minutes late. The elapsed time is then still right, and the opened one names an end that has passed.
- After a restart it is not there until the app is opened. To bring it back alone, its content would have to be in a file.
- A snoozed notification is still in the list of active ones, so it counts as on show, and comes back by itself with the latest change.
- A foldable phone opened or closed while one is on show keeps the drawing made for the other width until the next change, and a curve can then be cut. The app is not told of it while it is closed. The time and the text are laid out by Android.
- Turning notifications off and on again without opening the app in between looks like a swipe.
- The Kotlin tests replace the system. The integration test shows a real one where the app has the permission, which `tool/android-integration-test.sh` grants in CI and nowhere else, and otherwise proves the refusals. Told of the grant, it fails without the permission. It also answers the question of the app with names after the first dose, once the permission is there, sees one on show, and sees that the wipe leaves none. Without the grant it answers "not at all", since no test can answer the dialog of the system. The emulator of CI is too narrow for the curve, so it shows the text. Read in the sources of Android 11, 12, 13, 14, 15 and 16, and not tried on a phone: the history, that a snoozed one is listed, that the delete intent also comes at the time-out on the other versions, and that an update of the app removes notifications. Makers change Android, so docs/manual-checks.md covers them.
