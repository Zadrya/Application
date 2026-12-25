# 57. iOS widget extension

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23 (The file the widgets read, The widget, and The Live Activity, added 2026-12-24)

## Context

UC-10 asks for a widget of the active experience and a Live Activity (docs/SPEC.md, "Widgets and Live Activities"). On iOS both live in an app extension, which gets the app's data only through an App Group. There is no local Xcode (ADR 0003), so the extension came first, alone and empty: what CI said about it decided how the next slices share data.

## Decision

- **Target.** `ZadryaWidgets` is a WidgetKit extension, `io.github.zadrya.app.ZadryaWidgets`, embedded in Runner. It inherits iOS 17.0 and `TARGETED_DEVICE_FAMILY = 1` from the project (ADR 0006), and its version numbers are the app's (`FLUTTER_BUILD_NAME`, `FLUTTER_BUILD_NUMBER`). It uses no Flutter code and no package, and Swift links the system frameworks by itself.
- **Embedding.** "Embed Foundation Extensions" runs before Flutter's "Thin Binary" phase. That phase reads the `Info.plist` of the built app, so an embed phase after it closes a build cycle.
- **One widget**, that of the active experience (The widget, below). It replaced a placeholder that showed the app's name.
- **App group.** `group.io.github.zadrya.app`, in the entitlements of both targets. No other entitlement: no push, so Live Activities are updated by the app alone.
- **Permission check.** `make permissions` also reads every file that `INFOPLIST_FILE` and `CODE_SIGN_ENTITLEMENTS` name in the Xcode project, in any target and configuration (`tool/ios_privacy_files.py`). An entitlement is pinned with its value, so a second group fails too. The check also fails on a path it cannot follow (missing, with a variable, outside `ios/`, or set in an `.xcconfig`), on a privacy key or entitlement given by another setting, such as `INFOPLIST_KEY_NSCameraUsageDescription`, and on an entitlements file that no target names. It does not see what a build phase script changes in the built app.
- **How the widget gets its data** (decided by the owner, 2026-12-23): without `home_widget`. The app writes a small file of its own, through its own platform channel, and only while a widget is installed.

## The container and privacy

The database is encrypted, but **the group container is not**: a file there has only the protection of iOS, which by default ends at the first unlock after a restart. A widget has to be drawn while the phone is locked, so stricter protection may not be possible. **iOS also backs the container up by default**, to iCloud and to a computer, so what is written there leaves the device unless it is excluded. The channel of `BackupExclusion` also refuses it, as any path outside Application Support (ADR 0012).

Before anything is written there:

1. it is excluded from backups when it is created and at every start, and a failure stops the write, as in ADR 0012;
2. the UC-14 wipe deletes it, and the wipe that a start finishes does too;
3. it holds the least a widget needs, no substance name while names are hidden, and never the database or its key.

Shared `UserDefaults` are a file in the same container, which the system rewrites when it wants, so the exclusion of that file may not last. That is why the widget does not use `home_widget`, which stores its data there, but a file of the app's own in an excluded directory. With no widget installed there is no file at all: the slice that adds the data also deletes it when the last widget is removed.

The first two are met by the store below. The third is for the code that will write.

## The file the widgets read

`SurfaceStore` (`ios/Runner/SurfaceStore.swift`, `lib/features/surfaces/data/surface_store.dart`) writes, protects and deletes one file, over the channel `io.github.zadrya.app/surfaces`. Only `SurfaceWriter` calls the write, under the conditions of ADR 0053 (Keeping the file up to date), above all that a widget is installed. The start and the wipe called the rest first, so no version of the app can write the file without knowing how to delete it.

- **Where.** `surfaces/content.json` in the container of the app group. The directory exists only while there is a file. The Dart side never learns the path.
- **Backups.** The directory is excluded, and the flag read back, before every write. `SurfaceStore` gives `BackupExclusion` the container as its base; the channel that Dart calls keeps Application Support as its only one. Every start excludes the directory again if it exists, and deletes it if it cannot. **The start fails closed**, at the step of the backup exclusion and with a retry: when the delete fails too, and also when nobody can say, because the channel gives no usable answer (`unavailable`) or none in 10 seconds, although there may be no file at all. An unprotected file in a backup cannot be taken back; a start can be tried again. "No container" is a clear answer and stops nothing, since a build without the app group has to start.
- **Protection.** `completeUntilFirstUserAuthentication`, set on the file and not left to the default. It is the strictest that works: with `complete`, and with `completeUnlessOpen`, the file cannot be opened while the phone is locked, and WidgetKit asks for a new drawing then too, so the widget would go empty on the Lock Screen. The price: from the first unlock after a restart on, the content can be read from a locked phone by whoever gets past iOS. That is why the file holds so little. Before that unlock the widget has nothing to show.
- **Replacing it.** A file of a fixed name next to it, then `rename`. One that a killed app left is replaced by the next write and deleted with the directory.
- **A write that fails leaves no file**, not even the one before it: that one may hold a name that has been hidden since. Only `deleteFailed` and `unavailable` say that something may be left. `noContainer` and `notRecorded` say that the write did not start, and nothing about an earlier file.
- **Reading** (`ios/Shared/`, compiled into both targets). The extension reads it as strictly as Dart, over the same vectors (ADR 0053), with a small parser of its own, since `JSONSerialization` accepts a repeated key and `1.0`. A missing, damaged or unreadable file, or one of another version, is nothing to show.
- **Is a widget installed?** `installed`, `none` or `unknown`, from `getCurrentConfigurations`. An error, or no answer in 10 seconds, is `unknown`. Whoever writes must not take it for `installed`, nor delete as if it were `none` without deciding so. Only a widget of the kind `SurfaceWidget.kind` counts, since no other reads the file. A new widget that reads it has to be added there.
- **Drawing again.** WidgetKit is asked to after every write and every delete, also a delete that found nothing: the app may have been killed between the two.
- **Errors** are a code. No text of the system and nothing of the content leaves the handler, and nothing is logged.

It uses no `UserDefaults`, no file dates and no other API for which Apple requires a declared reason, and no new entitlement, privacy key or library.

**A duty of the slice that writes.** Before every write it checks that a widget is installed that shows this content, which is what `presence` answers.

### The record

Whether a file exists cannot always be asked: without a container the system says nothing about it. So the app keeps a record of its own, `database/widget-file` (`SurfaceRecord`), next to the database, in the directory that is excluded from backups (ADR 0012).

- It is written, with a flush, before every write of the file. If it cannot be, the file is not written.
- It holds `may exist` or `out of reach`, nothing of the journal. Any other content is a write cut short, and means `may exist`, and so does a record that cannot be read.
- It goes after the system confirmed a delete, and after a write that found no container when there was no record before it: the handler looks for the container before it writes anything, so there never was a file. Without that, a build without the App Group would say after a wipe that a file may be left. An app killed between the record and that answer can still say so.
- In every other case it stays. One that cannot be removed then is ignored, at the start and in the wipe: the file is gone, and that is what counts. At worst a later start or wipe looks for it again, and without a container says that it may be left. A record without a file costs one more delete; a file without a record would be forgotten. As for the markers (ADR 0043, Consequences), the flush does not sync the directory entry, so a power loss just after the first write can still lose the record.
- Writes, deletes and the protection of the start run one at a time, in order, so that a late answer to a delete never removes the record of a newer write.

### In the wipe

The files step of ADR 0043 deletes the directory first, once the key is gone. While the file may still be there the wipe is unfinished: a failure, or no answer in 10 seconds, stops no other deletion, keeps the marker, and the next start repeats the step.

**No container, with the record, is no delete.** The Swift side answers `noContainer`, never "deleted". We assume that iOS gives nil only when the build does not have the entitlement, but nobody has shown that it never does so for a passing reason, and a wrong "deleted" would leave a file with a name behind a wipe that says it is complete. So:

| The system says | The record | The wipe |
| --- | --- | --- |
| deleted, or nothing there | any | goes on, and the record is removed |
| no container | none | goes on: this app wrote no file |
| no container | `may exist` | is unfinished (`WidgetFileOutOfReach`): the record becomes `out of reach` and the marker stays |
| no container, again in the same process | `out of reach` | is still unfinished, also after a retry; the message says to close the app |
| no container, in a later process | `out of reach` | ends, and does not say that everything was deleted |
| no container | `out of reach` cannot be written, or not read back | ends at once, and does not say that everything was deleted: no later process could know that this one tried, so waiting for one would lock the user out. The likely cause is a full disk. The price: a container that was missing only for a moment gets no second try from the wipe, only from the onboarding and the later starts (below) |

**A later process that finds no container either ends the wipe, and the user is told.** A build that lost the group for good would otherwise be locked out at every start. The outcome is `WipeCompleted` with `WidgetRemains.file`: the welcome screen says that one file may be left, what it can hold, and that removing the app deletes it (iOS deletes the container with the last app of the group). A process is told apart by the memory of the one `SurfaceStore` it has: no process number or time is stored.

**The record then stays**, the only thing a wipe leaves in `database/`. A later start that does get a container deletes the file before anything else is done with it, and then the record. A later wipe without a container ends at once, with the same words.

**The message survives a kill.** The outcome is only in memory, so an app killed between the end of the wipe and the welcome screen would lose it. The record does not: a start that ends on the welcome screen has no journal, so any record there, whatever it says, speaks of an earlier one. That start tries to delete the file once more, for 10 seconds at most, and shows the same card if it cannot. The message counts as seen when the onboarding is done, after which the welcome screen no longer comes. Until then every start repeats it, also after Continue: telling it twice is better than never, and nothing more has to be stored.

**A new journal never takes the old file for its own.** A start only protects a file whose record says `may exist`, and deletes one that is `out of reach`. A wipe that ended early could leave the first, and then the content of the wiped journal, not encrypted, would be kept for good. While the onboarding is not done, nothing can have written the file, so any record is of an earlier journal. So every initialization that finds the onboarding not done ends by trying to delete the file, and both ways out of the onboarding, "Start fresh" and an import, come after one. The user cannot reach the new journal around it, in the same process or after a restart. The record becomes `out of reach` before the delete is tried, and goes when it worked. So a delete that fails, one that never answers, and an app that is killed during it all leave the note, and the first start that can deletes the file. A delete that never answers also holds up `protect()`, which waits for its turn behind it and times out: Continue then fails at the step of the backup exclusion (`backupExclusion`), with a retry that needs a new process. This runs after the database was written, so the disk probably has room for the note by then. We chose this moment over asking again on the welcome screen right after the wipe: it covers the time that screen is open too, and it does not depend on what the wipe said.

Two costs remain:

- If the note cannot be written, neither before the delete nor after it failed, and the file can be reached only later, later starts protect the old file, until the next write replaces it or the next wipe deletes it. The user was told that a file may be left.
- The note may now also stand for a delete that failed with the container there. A later wipe that finds no container then ends after one process and not two, and says that a file may be left.

What the system has already drawn is not a file of the app: a widget can show the old content for a moment, until the system draws it again.

On Android the same step deletes a file in the private storage of the app, without a record (ADR 0058, In the wipe).

## The widget

`ActiveExperienceWidget` (`ios/ZadryaWidgets/`) draws the file and adds no rule to ADR 0053. What it draws and when (`SurfaceTimeline`) and the strokes of the curve (`CurveLine`) are plain Swift in `ios/Shared/`, with Swift tests. The views have none.

- **Sizes.** Small and medium on the Home Screen. Not the families of the Lock Screen: anyone can read a locked phone, and at that size, in one color, a dashed line cannot be told from a solid one, so an incomplete curve would look complete. Android keeps its widget off the lock screen too (ADR 0058); offering it is a matter for the "Lock Screen visibility" setting. StandBy and the Mac are marked as disfavored, which is a hint to the system and not a block. iOS can also show Home Screen widgets in the Today View of a locked phone, unless the user turns that off in the system settings.
- **Nothing to show** is one picture, "Open Zadrya", for every reason: no content, no file, a damaged one, one of another version, a content past its end, and a phone not unlocked since its restart. The list of widgets shows it too, or the real content: an invented experience could be taken for a real one.
- **Names visible**: the substance, the time since the last ingestion, and the curve with a line at the present time. A curve that is an estimate is dotted and says so under it, at both sizes; where that text does not fit, the curve goes too (ADR 0053). The medium size adds until when the effects may last, or that this is not known. The small size does not show it, but VoiceOver reads it at both, with or without a curve. The curve has no base line, which would read as zero in a gap.
- **Names hidden**: the time, under "Since the last entry". No curve and no end.
- **While the system hides private content** the whole content gives way to "Open Zadrya". `privacySensitive` alone covers the texts, and we do not rely on it to cover a shape.
- **Time.** The system counts the elapsed time by itself, and only up to `showUntil`. The timeline has at most 48 steps of the line of the present time, five minutes apart or more, and always ends with an entry at `showUntil` that shows nothing, so the content ends without the app. Then it waits for the app, which asks for a new drawing after every write and delete. Only a file that is there and cannot be read, as before the first unlock, is read again after 15 minutes. The system may draw an entry late.
- **A tap only opens the app**, with names visible or hidden. The file has no id of the experience, and it stays that way for now: it would be one more identifier in a file that is not encrypted, and a new version of the format. The link to log an ingestion (ADR 0056) needs no id, but an empty dose form, one tap from a running curve, nudges towards taking more. Opening the experience is left to a later slice.
- **Large text.** What does not fit is left out whole, first the curve with its notes, then the name; the time stays.
- **Colors and texts.** `WidgetColors.swift` repeats those of `NightPalette`, and `Localizable.xcstrings` has the texts in English and Spanish. `test/core/theme/ios_widget_resources_test.dart` checks both. They follow the system, not the theme and language chosen in the app. Nothing is drawn weaker than its color, and the test also reads that from the views. In the tinted look the system replaces the colors: only the line of the present time takes the tint of the user, which can be a dark one, and the curve keeps the color of the texts.

To draw the entries ahead, the system keeps them itself, with the name, until the next reload. No API deletes that copy: hiding the names or a wipe asks for a new drawing, and the system decides when.

## The Live Activity

The iOS side of the live display (ADR 0062, which decides when there is one). `LiveActivityChannel` (`lib/features/surfaces/data/`) is the port, `LiveActivity` (`ios/Runner/LiveActivity.swift`) does the work over the channel `io.github.zadrya.app/live_activity`, and `ActiveExperienceLiveActivity` (`ios/ZadryaWidgets/`) draws it. `LiveDisplayPort.forPlatform` gives it to the app on iOS. Nothing is shown before the user has answered the question of ADR 0062 with a yes.

**What the system gets.** The fixed part of the Live Activity (`ActiveExperienceAttributes`) is empty: it can never be changed, not even to take a hidden name off. The state is the bytes of ADR 0053, the same as in the file of the widget, so the strict reader and its vectors serve both. The largest is under 1 KB, and ActivityKit takes 4 KB; one that would not fit is refused before the system sees it. As bytes, a description of the state in a log shows only its length.

**The system keeps the state** itself, to draw it, outside the app and its encryption, and after a restart we do not know for how long. No API deletes that copy; ending the Live Activity is all the app can do. With iOS 18 and watchOS 11 or later the system also shows Live Activities on a paired Apple Watch, and newer systems on a Mac and in CarPlay, where passengers see it. StandBy fills the screen of a charging phone with what the Lock Screen shows. The app cannot turn that off, only the user can. So "with substance names" can put the name on all of those.

**One that is ended gets neutral content as its last state**, without a name or a time, not only the order to go: it is then all that the system still has to keep, and to draw if it leaves one there.

**What is drawn.**

- On the Lock Screen, and as a banner on a phone without a Dynamic Island: the medium widget. With names visible the substance, the time since the last ingestion, the curve with its notes, and until when the effects may last. With names hidden only the time, under "Since the last entry".
- In the Dynamic Island, held open: the same, in the colors of the dark look, as the island is always black. Compact: a clock and the elapsed time. Minimal: the clock. Neither has the name, also when names are visible: they stay over other apps, for anyone who sees the phone.
- **No line at the present time.** The system draws a Live Activity again only when the app changes it or when it goes out of date, so the line would stand still and point to the wrong place. Only the elapsed time moves, counted by the system.
- **Out of date** (`staleDate`, the end of the content): "Open Zadrya", with no time, name or curve. The same for a state that cannot be read, or is past its end by the clock of the phone, and while the system hides private content.
- The date is written next to the end when that is a day or more after the last dose. The widget counts from the time it is drawn for, which here is not known.

**The calls.** They run one at a time, in order.

- `done` means that the system was seen to hold it: after a start or a change, one on show with exactly this state; after an end, none left. The app looks for up to two seconds, then answers `failed`, and the controller ends what is there. A look of the controller (`look`) has two seconds in all, after which it counts as no answer, so within one the app looks for one second at most.
- A start asks for the new one first and ends the others only once it is on show. If they cannot be ended, the answer is `failed`, although a new one is there: the others may have a hidden name.
- **The first call of a process waits up to 0.4 seconds while the system lists none.** Apple calls `Activity.activities` the current ones and says to check it when the app launches, but not that it is complete at that moment. A wipe that is finished at a start must not take an empty list for proof that all is gone.
- **A call that the system never answers holds up every later one in that process**, also the one that would hide a name: it stays until the app is started again. The wipe is safe: it stops waiting after 10 seconds, deletes the key and the files, and stays unfinished until a later start has ended the Live Activity (ADR 0043).
- An earlier process can leave several, when it was killed between the two. A look says that there is one, and the next change leaves only one.
- What the system says no to is `notAllowed` when the user forbids Live Activities and `refused` otherwise: the app is not in the foreground, or there are too many. `notAllowed` also says that nothing is on the screen, so each call that finds them forbidden ends what is still there first. If that does not work, a look says what it sees, and a change or a start is `failed`.
- **ActivityKit does not say who took one off**, the user or the system, so the app never says that the user did: it answers `nothing`, and ADR 0062 decides by the time it lived. For that the longest life is given as 7 hours and 45 minutes, a quarter of an hour less than the system's: one that the system ends must never look as if it had been taken off by hand, or it would stay away. The price: one taken off by hand in that last quarter comes back.
- **One taken off by hand while the app was closed, and then a restart of the phone**: `look` answers `nothing`, whatever came after the removal, so before its end and its longest life it counts as ended by hand and stays away until a later dose.
  - Certain, from the code here: with none left the answer is `nothing`, never `endedBySystem`. ADR 0062 then keeps only the last dose it was about, so it stays away until the next later dose and no longer, also over more restarts.
  - Certain too, and a limit: the app learns of a removal only when it runs. When it is opened for the first time after those 7 hours and 45 minutes, `nothing` reads as the end of its life, and a new one starts if the experience is still active.
  - Not known: whether iOS keeps a Live Activity over a restart. If it does, the app goes on with it. If iOS takes it off, the app cannot tell that from a hand, and it stays away until the next dose although nobody removed it. ActivityKit gives no reason, so we do not guess: showing one again that the user took off would be worse. Counting restarts would not help, since iOS does not say whether the removal came before the restart.
- One that is ended and still there is `endedBySystem`, because the app only ends with immediate dismissal. Apple's description of that state also names a person, but taking one off the Lock Screen makes it `dismissed`, which is gone.

**The wipe** ends every one in the step it has for that (ADR 0043). While the system still lists one, the wipe is unfinished, also when it is one that the system had ended before.

**What cannot be done while the app is closed.**

- End it on time. It goes out of date at its end and says "Open Zadrya" until the app is opened, or the system or the user removes it.
- Renew it. The system ends one after eight hours, and may leave it on the Lock Screen for up to four more. What is drawn in that time is up to the system: we do not know whether one that was ended still goes out of date.
- Take a name off. That needs the app to run; hiding the names is done in the app, which then changes it at once.
- Start one, or bring it back after a restart of the phone.

**What only a phone can confirm.** Apple documents the eight and four hours, the 4 KB, that a start needs the foreground, and that a stale or a dismissed one is told apart. The Swift tests started, changed, replaced and ended one with ActivityKit itself on a simulator (job 159877613149, 2026-12-25), and there each change was seen within the two seconds. A phone may differ, and neither Apple nor a test here says:

- that ending with immediate dismissal takes off one that the system had ended before. We rely on it for the wipe, and for a hidden name on one that the system left on the Lock Screen;
- that `Activity.activities` also lists one that the system ended and that is still on the Lock Screen. If it does not, the app cannot see it: a wipe would say that everything was deleted, and hiding the names would do nothing, while a name stays there for up to four hours;
- that the list is complete 0.4 seconds after the first call of a new process. If it takes longer, a wipe finished at that start would miss one that is still on show, and the app sees it at a later look, also on the welcome screen, and ends it then (ADR 0062, The wipe);
- that a change can be read back at once. If it takes longer than two seconds, the Live Activity is ended and not left with what it said before;
- what becomes of one that is on show when the user forbids them, and after a restart;
- whether one that was ended still goes out of date.

**How long the calls take.** `areActivitiesEnabled`, `Activity.activities` and `Activity.request` are synchronous and run on the main thread, the first two also at every start of the app. We know of no report that they block, and cannot rule it out, least of all right after a restart of the phone. So a release waits for a measurement on the oldest iPhone the app supports (docs/manual-checks.md, iOS: the Live Activity, 16). Above about 50 ms for one call, which is a rule of thumb, or with a large spread, they move off the main actor.

`NSSupportsLiveActivities` in the `Info.plist` of the app declares the feature. It is no privacy key and no entitlement, and `tool/permissions.allowed` does not list it. The user allows or forbids Live Activities on the Lock Screen and in the system settings; the app has no question of its own to show.

## Whether the container resolves in CI

`AppGroupTests` asks for the container and **its result is the answer**: it fails when the container does not resolve, and is not skipped. It also asks for a group that no entitlement names, which tells whether the simulator checks entitlements at all. `tool/ios-native-test.sh` shows what it found; for that the Swift tests run in one simulator instead of parallel clones, whose output xcodebuild leaves out.

**In an unsigned build it does not resolve** (run 51343151213, 2026-12-23): both groups gave nil, and the simulator logged "client is not entitled". With `CODE_SIGNING_ALLOWED=NO`, Xcode's build system (published as swift-build) stops before it handles entitlements, also those it puts in a simulator binary.

**So the Swift tests are signed ad hoc**, with the identity `-`, in `tool/ios-native-test.sh` only. That needs no Apple account, certificate, team or profile. The simulator build and the release build of CI stay unsigned. The alternative was to give the code that shares data its directory from outside: tests would then never touch the real container.

**In the signed tests it resolves** (run 51375328417, attempt 4, 2026-12-23): the app's group gave a directory that exists, and the group that no entitlement names still gave nil. So a pass does say that the app has its entitlement.

## Consequences

- Nothing here shows the widget as drawn: the Mac job builds it and tests the logic, and its look needs a device (docs/manual-checks.md).
- Later Swift files of the extension are added to the project file by hand, as the project has no synchronized folders. One in `ios/Shared/` is added to both targets.
- The Swift tests start, change and end one real Live Activity in the simulator. Where the system refuses to start it that test is skipped, and a skipped test fails the iOS job, with its name and reason (`tool/ios-native-test.sh`): so a green job means that it ran.
- The Swift tests read their vectors from the checkout, so `tool/ios-needed.sh` runs the iOS job when that file changes.
- The integration test of iOS runs unsigned, so the start and the wipe run there without a container. It answers the question with names after the first dose and looks at what iOS says: nothing before the answer, and nothing after the wipe. Whether one was on show in between is in the log of the iOS job, in the step of the integration test ("The live display: onShow", which `tool/ios-integration-test.sh` lets through), and not demanded, since a simulator may refuse to start one. The Swift tests are signed, and write, read and delete in the real one.
- Publishing needs the App Group and a second bundle identifier registered in the Apple Developer account, which does not exist yet. A build for a device cannot be signed before that.
- No CI run proves that a signed app on a device resolves the container, nor the protection of the file: a simulator may not apply it.
