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
- **The redose alerts can go without a plan** (`cancelRedose`; when, is in ADR 0054, Scheduling): pending ones are cancelled one by one and leave the plan too, so that no rewrite for the language or the names brings them back, and the same plan is written again when it comes. What is on show stays. If the gateway does not know that what is pending is its plan, or the system refuses, everything pending goes, and what is left of the plan is written again. This does not wait for the names.
- **What is due is shown at once**, also when a newer plan follows.
- **At most 64** are pending, the nearest first (ADR 0054).
- **Nothing before the names are known.** Until the launch is ready and the setting has been read, a plan waits and nothing is removed: it would replace names the user allows with neutral text. What is shown at once does not wait, and is neutral. A setting that cannot be read, once the database is open, counts as hidden. The gateway listens to that setting itself too, not only through the providers of ADR 0052: those pause it when they rebuild, and a read that fails would then be tried again without any pause.
- **Results are typed**: done, superseded, waiting, not allowed, held by the wipe, or failed. An error of the plugin can quote a notification, so its text is dropped where it is caught.
- **Without the permission** nothing is given to the system, and what was pending is cancelled: it would otherwise appear the day the user allows notifications.

### Alarms without a list entry

On Android the plugin sets an alarm, which holds the text, and writes its list afterwards, without waiting for the disk. A process killed in between leaves an alarm that the plugin neither reports nor cancels. So the app's `NotificationDataHandler` cancels alarms by their id, listed or not:

- when a plan is replaced, those of all 256 ids, so that no old notification comes next to the new ones;
- when names are hidden, also at the next start, those of ids 128 to 255, and what is on show with these ids;
- in the wipe, all of them.

The handler answers how many it found. Without an answer the run has failed: an alarm may be left. It runs also when the plugin fails, for example because its list cannot be read, and the run has still failed then: the entry stays in the list. A list that cannot be read stops no removal, whether names are visible or not: the old plan is cancelled by its ids before the run fails, so an alert that a newer dose moved later never comes at its old time. What is on show stays while names are visible.

The Android integration test runs the handler on real alarms: it finds one by its id alone, for a removal and for the wipe. It does not cover the removal of a notification on show: the emulator of CI has not been given the permission, and an app cannot give it to itself. docs/manual-checks.md covers it.

### What a notification says

| Kind | Names visible | Names hidden |
| --- | --- | --- |
| Hydration | a reminder to drink some water | the neutral text |
| Supplement | the user's label | the neutral text |
| Redose | the effects of the substance are estimated to be wearing off | the neutral text |
| Frequency | the threshold the user set for the substance was reached | the neutral text |

- The title is always "Reminder". The neutral text only invites to open the app, and is the same for every kind (owner: hidden means neutral text, with no hint). Hydration has it too, although its own text names nothing, because it tells that an experience is active. What is left is that a notification exists, and when.
- A redose text never says or implies that taking more is safe, and says so when its time is approximate.
- A setting that is unread or unreadable counts as hidden, as in ADR 0052.
- **Ids say whether a text is neutral**: 0 to 127 for the neutral one, 128 to 255 for any other. So the others are removed without reading any text, also by a process that did not write them. When names are hidden, everything pending is cancelled and written again and what is shown with another text is removed; if the app ended first, the next start does it. Neutral ones on show stay.
- The ids do not tell the kind. A range for redose would let a new process cancel only those, but it would change the numbering that alarms already set and the Android handler share, and tell the kind of a neutral notification to whoever reads the plugin's file. So a process that did not make the plan cancels everything pending instead.
- When names are shown again, pending ones are written with them. Ones on show are left as they are.
- On Android every notification has private visibility, so a Lock Screen set to hide sensitive content shows only that the app has one. iOS has no such choice per notification: the user's "Show Previews" decides.
- **The payload** is a link of ADR 0056 or empty. Its type is `AppLink`, so a name cannot be put there. An experience link holds the id of the experience, a UUIDv7, whose first 48 bits are the time it was created, in clear. So a neutral notification has no link, and a tap on it only opens the app. While names are visible the link is there, and that time with it.
- On Android the text uses the big text style, so a long one can be opened in full: "The time is approximate." comes last and would be cut off.
- One Android channel, `reminders`, with a neutral name in the language of the app. A channel per kind would list the kinds in the system settings.
- The small icon is a plain clock, drawn for the app, instead of the launcher icon. It stays a clock now that the app has its icon: at 24 dp and in one color, the sun over the hill reads as the head and shoulders of a person (ADR 0059). The resource shrinker cannot see that it is used, so `res/raw/keep.xml` names it.

### Taps

- The plugin gives the link of a tapped notification to `notificationTapsProvider` (`lib/navigation/`), which hands it to `AppLinkInbox.receive`, the one way in (ADR 0056): it refuses any text that is not a link, and any link while the launch does not lead to the tabs.
- The app starts to listen at every start, also with no reminder on, since a notification of an earlier process can be tapped. That initializes the plugin, which writes only the name of the icon and, on iOS, how to present in the foreground.
- It initializes first and asks then which tap started the app: iOS keeps a tap for that question only until the plugin is initialized, and gives the later ones to the callback.
- A tap whose link never arrives still opens the app.

### What stays on the device

| Where | What | Protected by |
| --- | --- | --- |
| Android, `shared_prefs/scheduled_notifications.xml` | the whole of each pending notification, text included, as plain JSON | the app's sandbox and the device's encryption, not the database key |
| Android, the system's alarms and shown notifications | the same text, in memory | the system |
| Android, `shared_prefs/notification_plugin_cache.xml` | the name of the icon | nothing private in it |
| iOS, the system's store of pending and delivered notifications | the text and the link | the system |
| iOS, `UserDefaults` | how to present in the foreground | nothing private in it |

So a name that is visible in notifications is also outside the encrypted database while the notification is pending, which hiding names ends. Android's backup rules exclude the whole `sharedpref` domain (ADR 0012), and `make backup` checks it.

### The wipe

- The gateway registers its stop with `workInFlightProvider`: the run under way ends before its next notification, the plan is forgotten, and nothing requested before or during the hold is written after it, also when a call of the system outlasts the wipe. A plan asked for meanwhile is refused, not kept.
- The step that deletes the files first cancels everything through the plugin. On Android `NotificationDataHandler` then cancels the alarm of each of the 256 ids, cancels what is shown, and deletes `scheduled_notifications.xml`, waiting for the disk. It does so even when the plugin fails.
- The alarms are cancelled by id because the plugin's own "cancel all" only knows its list.
- `shared_prefs/` is never emptied: the wrapped database key is in it.
- A failure, or no answer in 10 seconds, does not stop the other files from being deleted. The wipe stays unfinished and the next start repeats the step, as after a crash. The erase of a journal that cannot be read is the same wipe (ADR 0061), and one that its last check stops leaves the notifications as they were.
- Left behind: the channel with its neutral name, the icon's name, and the permission the user gave.

## Consequences

- An overdue notification appears late: several can come together after a restart of the phone.
- A notification that was due but that the system had not shown yet is lost when a new plan replaces it, since a plan holds only what comes after now. So the scheduler leaves a plan alone while it holds (ADR 0054, Scheduling, which also says when a late one is lost because a redose alert is written again). It cannot in the first plan of a process, which does not know what is pending: a supplement that was due five minutes ago, and that the system had not shown yet, is lost when the app is opened after its process ended.
- **A call of the system that never returns blocks the gateway until the app starts again**, because its runs never overlap. No later plan is written and nothing is cancelled, so an old redose alert can stay pending and come too early for a new dose. A wipe waits 10 seconds for the gateway, deletes the data all the same, ends as unfinished and is completed at the next start (ADR 0043). **A time limit for these calls is to be decided before the settings screen for reminders ships.** Such a limit must not let `stop()` report that the work has ended while a call is still open: the call could still give the system a notification after the wipe has cancelled them all.
- If the app is killed right after names are hidden, before they were removed, and is not opened again, a notification with a name can still appear, or stay on show. This holds a moment longer than the removal itself: the plugin saves its list with `apply()`, which reaches the disk later. If the process dies before that, any removal (hidden names, a new plan, a cancel) is undone in the list, the next restart of the phone sets the old alarm again, and it can appear until the app is opened. The next start removes names that are hidden, and the next plan removes the rest. The wipe is not affected, because it waits for the disk. The same holds while the launch fails: nothing is removed until the database opens, or until it is erased.
- In a wipe that ends after the key is gone and before the files step, notifications can still appear until the app is opened again.
- An alarm that Android had already sent when names were hidden or the wipe ran can show its notification once. After hiding names the next start removes it. After a wipe no start does, because the wipe is over by then.
- On iOS the removal is asynchronous and the system does not say when it is done.
- An update of the plugin can move its preferences: a test compares the names with the pinned source, and fails first.

### Not proven

There is no device or emulator where this was written, and iOS builds only in CI. Unproven until docs/manual-checks.md is run: that notifications appear at all, that a channel vibrates without `VIBRATE`, the look of the icon, the delay of inexact alarms in Doze, the restart, the Lock Screen, and the wipe with something pending and shown on a real phone.
