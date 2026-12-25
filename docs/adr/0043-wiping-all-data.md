# 43. Wiping all data

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

UC-14 (docs/SPEC.md) reads: "Settings → long press → confirm by typing a word → the key is destroyed; database, downloaded dataset, preferences, notifications, widgets and Live Activities are deleted, and the app returns to first launch. Edge case: failure midway (key destruction goes first, so the data stays unreadable even if the rest fails)."

The spec does not say which files count as the user's data, how an interrupted wipe is finished, how it fits the first launch (ADR 0013) and its marker of an unfinished onboarding (ADR 0015), what happens when the key cannot be deleted, or how the typed word is compared. ADR 0013 also names the wipe as the only way out of `KeyMissingForExistingDatabase`, a database whose key is lost.

This record covers the core of the wipe (domain, data and application layers) and its screen (The screen, added 2026-12-22).

## Decision

### What is deleted

- **The database key**, from `KeyStore` (the Keychain on iOS, the encrypted shared preferences of the Android Keystore), whatever it holds: a valid key, a malformed value, or nothing.
- **Everything in `database/`**: `zadrya.db` and its `-wal`, `-shm` and `-journal` files, and any other file there. Every app setting lives in the database (`setting`), and so does `dataset_state`, so they go with it.
- **Everything else in Application Support**: `dataset/` (the downloaded datasets, ADR 0011) and any other file or directory, whoever wrote it. The app writes nothing else there today; a later feature or a plugin that does is covered without a change here.
- **The contents of the temporary and cache directories** (`getTemporaryDirectory`, `getApplicationCacheDirectory`, and on iOS also the process temporary directory, `NSTemporaryDirectory`) and of the documents directory: the export staging file and the share and picker copies of ADR 0044 (`share_plus/`, `file_picker/`, `flutter_file_picker/`, `io.github.zadrya.app-Inbox/`), and anything else a crash left there. The directories themselves stay; the app writes nothing to the documents directory, so emptying it only removes what a plugin left.
- **What the Android file picker keeps about a lost pick.** When Android ends the activity while its picker is open, file_picker stores the name and the address of the picked file in preferences of its own, `shared_prefs/flutter_file_picker_lost_data.xml`, and a file name can be sensitive. The app never uses them, since the user starts the import again (ADR 0050), so every start deletes them too (`lostPickSweepProvider`). See A lost pick below.
- **Notifications**, pending and shown, with the text the plugin keeps on Android in `shared_prefs/scheduled_notifications.xml` (ADR 0055). Their channels go too, and with them, from Android 12, what the notification history of the system has of them.
- **The file the iOS widgets read**, unencrypted and in the container of the app group, with its directory (ADR 0057, In the wipe).
- **The file the Android widgets read**, unencrypted and in the private storage of the app, with its directory (ADR 0058, In the wipe).
- **The two markers** next to the database, last (see the order below).

The live display (the iOS Live Activity, the Android ongoing notification) has its step first of the file deletion step below, before any file. What a wipe may leave of it is in ADR 0062, The wipe ("What a wipe may leave").

### A lost pick

`shared_prefs/` is not in Application Support, and it also holds the encrypted key and the values `flutter_secure_storage` needs to read it, so it is never emptied: a channel of the app (`LostPickData`, answered by `LostPickHandler.kt`) deletes that one file by name.

- **Why not the plugin's own call.** `retrieveLostData` is not part of the API of `file_picker`, brings the file name into Dart, and removes it with `apply()`, which writes to the disk later: a process killed after the marker was retired would leave the name for good. The channel deletes the file itself, after a `commit()` that lets every earlier write of the plugin end, and answers whether it is gone.
- **A copy still under way.** The plugin copies the file of a lost pick after the app is back, and stores its name only then. The channel first asks the plugin (`LostDataStore.retrieve`), which answers once that copy has ended, so neither the name nor the copy of a lost pick can appear after the wipe deleted them. The wipe waits 10 seconds at most. While the plugin still copies the file of a lost pick after 10 seconds, the outcome is `WipeUnfinished` at the files step, with `WorkStillRunning`, like any work that is not known to have ended: the other files are deleted, and closing the app ends the copy.

  One copy is not waited for: that of a normal pick, already answered by the system, whose activity (not the process) was destroyed while the plugin copied its file. The plugin does not count it as lost, so `LostDataStore.retrieve` answers at once, and the import that waited for it went with the activity. A wipe in the new activity can then end before that copy does, and the copy stays in the app's private cache until the sweep of the next start (ADR 0044) deletes it.
- **When the plugin never answers.** It would leave `LostDataStore.retrieve` without an answer in two cases, and the app avoids both:
  - A new pick during that copy. The plugin gives the copied file to the new pick and goes on believing, until the process ends, that it still copies. So the import waits for the start's deletion before it opens the picker (ADR 0050, A picker that is busy).
  - Two questions at once: the plugin keeps only the last one. So calls at once share one question (`MethodChannelLostPickData`), and the start's deletion and the wipe get the same answer.

  Should it still never answer, nothing waits for ever: the wipe and the import each stop waiting after 10 seconds.
- **On the main thread.** The handler has no background task queue, although it writes a small file: the plugin learns of the lost pick on the main thread before any call of the new Dart side runs there, and on another thread the handler could answer just before the copy starts.
- **It is required**, like the files of Application Support: if it cannot be deleted the wipe is unfinished.
- The handler uses a class of the plugin and the name of its file. An update that changes either fails the build or `test/core/platform/lost_pick_data_test.dart`.

On iOS the picker keeps nothing but its copies in the temporary directory. Of the other plugins, only `flutter_secure_storage` stores anything outside the directories above: the key, which the wipe deletes, and on Android what it wraps its values with (What stays).

### When a file cannot be deleted

Every entry is tried, and the first failure is reported only after the last one, so one file that cannot be deleted does not protect the others. The same holds inside a directory: one that cannot be deleted at once is emptied entry by entry. What is already gone is no failure. Then:

- **Required.** Everything in Application Support, and in the temporary, cache and documents directories the entries that can hold a copy of the journal, known by name (`journalCopyNames` in `lib/core/platform/scratch_files.dart`: `export-staging/`, `share_plus/`, `file_picker/`, `flutter_file_picker/`, `io.github.zadrya.app-Inbox/`). While one of them is left the wipe is unfinished: the marker stays and every start tries again.
- **Best effort.** Any other entry of those three directories. The app did not write it (a web view or another plugin, or the system), so after it was tried and could not be deleted, the wipe goes on.

The trade-off: requiring everything would be stricter, but an unfinished wipe keeps the app closed, so one foreign file that the system refuses to delete would lock the user out of the app forever. The price is that a file nobody knows about may stay in a directory the system empties by itself. A feature that writes journal data there must therefore write it into `export-staging/`, or add its name to `journalCopyNames`.

A directory that cannot be listed counts as a failure, never as empty, in all of these places, because nothing is known about what it holds. The same rule decides whether a marker or the database file exists: the code reads the directory listing, not `existsSync`, which answers false on any error. Only a directory that does not exist counts as empty.

### What stays

- The bundled dataset, which is part of the app (`assets/dataset/`), read-only and not the user's.
- What iOS or the Android home screen has already drawn of a widget, until it is drawn again, which the wipe asks for (ADR 0057). On Android the app draws it itself. If the system refuses, the last drawing stays, with what it showed, until the user removes the widget or a later drawing works; the user is told, also at the later starts, from the record in `database/widget-file` (ADR 0058, In the wipe).
- The file the iOS widgets read, when this build finds no container to delete it from, in two processes one after the other: for example a build without the App Group entitlement, installed over one that had it and wrote the file. One process is enough when the note for the second cannot be written, most likely because the disk is full. The user is told that it may be left, and removing the app deletes it. The record that says so, `database/widget-file`, stays with it, and holds nothing of the journal (ADR 0057, In the wipe).
- On Android 11, what the notification history of the system has of the last 24 hours, if the user turned it on. No app can delete it, and there the wipe screen and the outcome say so (ADR 0055, The notification history).
- From Android 12, the same if the system refuses to delete a notification channel. The wipe ends all the same and the user is not told, because no reason for Android to refuse applies to this app (ADR 0055, The notification history).
- The icon of the app, when the system does not change it back to the main one. The user is told (ADR 0059).
- On Android, after a wipe that changed the icon back: `database/wipe-completed`, until the user goes on from the welcome screen. It holds one fixed word, so that the next start can tell the outcome after Android closed the app (ADR 0059, The wipe).
- The empty `database/` directory, which the next start excludes from backups again before writing into it (ADR 0012).
- The Android Keystore entry that `flutter_secure_storage` wraps its values with. It holds no user data, and the plugin creates it again when needed.

### The crash-safe order

The wipe is the state machine `DataWipe` (`lib/features/onboarding/domain/data_wipe.dart`) over `WipePorts`, which `InitializationPorts` extends. Its steps, in order:

0. **Read the marker.** A wipe that was already pending is never cancelled and its marker is never written again: step 2 is skipped, and any failure leaves it pending. Its key may already be gone, and cancelling it would forget the files that are left, such as a plain export. A marker that cannot be read is a failure with a retry, never "no wipe pending".
1. **Close the database.** The launch leaves the tabs first, so nothing reads or writes the journal from here on. Closing waits for the database's own isolate, which answers only when the statement it runs has ended (an open transaction does not hold it), and never if that isolate is stuck. So the wait has a limit, 10 seconds: past it the step fails with `WorkStillRunning`, like any close that fails, before anything was deleted. The connection that did not close is remembered, and no later attempt deletes a file before it has closed: its late write could leave a journal file of the old database next to a new one. Closing the app ends it. The app's own reads do not hold it back: `AppDatabase.close` ends them, also those that are paused (Amendment 2026-12-24).
2. **Write the `wipe-pending` marker**, `database/wipe-pending`, holding `pending` (see The marker), with a flush. From here on the wipe is the user's confirmed request, and the device remembers it. The Android widget reads it too, without Dart, and shows nothing while it is pending (ADR 0058): its path and content are also in `WipeMarker.kt`.
3. **Delete the key**, then read the key store back and require it to be empty. From here on the app cannot read the data: the key store no longer returns the key the database is encrypted with. On Android that does not yet prove that the key has left the disk (see Consequences).
4. **Delete the files**: the live display (ADR 0062), the file of the widgets (ADR 0057, ADR 0058), every notification (ADR 0055) and what the picker keeps about a lost pick, then `database/` except the markers, the record of the widgets' file and the note of a completed wipe that an earlier process left (ADR 0059) (SQLite's side files before `zadrya.db`, as ADR 0015 does), the rest of Application Support, then the temporary, cache and documents contents. The data layer checks again that no key is stored and that the database is closed before deleting anything.
5. **Change the icon back** to the main one (ADR 0059, The wipe). A failure does not stop the wipe: it is only told. On Android a change leaves the note of a completed wipe, since the system closes the app a moment later.
6. **Remove the markers**: `onboarding-pending` (ADR 0015: a wipe deletes it together with the database, after it), then `wipe-pending`, last: it is retired first, durably, and only then removed. The data layer checks again that no key is stored and no database file is left.

Every operation is idempotent, so the same steps finish an interrupted wipe.

**Work in flight ends before step 1.** Closing the database stops everything that goes through it, but not work that writes elsewhere: a dataset being installed, an export being written to its staging file, or an import reading the picker's copy. Such work could create its file after step 4 and leave it, maybe with a copy of the journal, behind a completed wipe. So `LaunchController.wipeAllData` ends that work itself, through one registry that the features and the launch share without knowing each other, `WorkInFlight` (`lib/core/work/work_in_flight.dart`):

- A feature whose work writes files, or holds journal data outside the database, registers one stop, in the `build` of the notifier all of that work goes through. The stop cancels what it can and completes once nothing of that work can write any more. It can be called again while an earlier call still waits, and then waits for the same work.
- The wipe calls every stop first, while the tabs are still there, because the providers the stops read end with them; then the launch leaves the tabs, and step 1 waits until every stop has completed.
- From that moment `WorkInFlight.isHeld` is true, and no feature starts such work. It is released when the start finds no wipe pending: after a completed wipe, after a cancelled one, and after the retry that finishes an unfinished one.
- **A stop that throws, or that has not completed after 10 seconds**, says nothing about its work. Work that is not known to have ended does not hold back the key or the files, but the marker stays: a wipe the user confirmed always destroys the data, and is only called complete when no late file can follow. The outcome is `WipeUnfinished` at the files step, with `WorkStillRunning`, a failure of its own: its message tells the user to close the app completely and open it again, and never blames the storage. The start that follows asks the stops again and finishes the wipe if they now complete; else it stops at the wipe step with a retry, before any new key or journal exists. Closing the app ends the work for certain, and the next start then finishes the wipe. Waiting without a limit would let one defect block the wipe for ever, and removing the marker would leave the late file, or make a later clean-up delete files next to a new journal.

The dataset work (checks, installs, "Use now" and restores, ADR 0046), the export (ADR 0045) and the import (ADR 0050) register theirs, each with a test.

### The marker

Removing a file is not durable: Dart cannot sync a directory, so a power loss can undo the removal, and the marker comes back, next to the journal of a new onboarding after a completed wipe, or next to the original journal after a cancelled one. A marker that only had to exist would then wipe a journal nobody asked to wipe. So the marker has a content, and its end is written into the file before the file is removed:

- `pending`: the wipe is under way. Only a marker that holds exactly `pending` authorizes a wipe.
- `retired`: the wipe is over, completed or cancelled. A retired marker never authorizes a wipe: the next start only writes `retired` over it again, synced, and removes it. The second write matters when the first was never synced (the process was killed before the sync, or the sync failed): the next start then reads `retired` from memory while the disk may still hold `pending`, and a power loss after the removal would bring that back next to a new journal. If that write fails, the marker is not removed. Neither failure stops the start.

Both are seven ASCII bytes and the second is written over the first in place, without truncating the file, then synced. Anything else is not pending, and is removed like a retired marker; one shorter than seven bytes was never pending on the disk (contents are written in place), so it is removed without a write, which a full disk would refuse. Each such content is a write that a power loss cut short, and "not pending" is the right side for all of them:

| Content found | Where it comes from | Why not pending is right |
| --- | --- | --- |
| empty, zero bytes, or the start of `pending` | the first write was cut short | the key is deleted only after that write is synced, so nothing had been deleted: the journal is intact, and the user can ask for the wipe again |
| a mix of `pending` and `retired` | the retirement was cut short | the retirement starts only when the wipe is over |
| still `pending` | the retirement had not reached the disk | the retirement had not returned either, and the next start retires the marker again before it opens or creates a journal: so no new journal exists and no cancellation was reported, and finishing the wipe is right. The exception is a start that could not write the retirement again (a full disk) and went on, followed by a power loss before the system wrote it back |
| any other content | a damaged file | nothing proves that the user asked for a wipe; if the key is already gone, the start stops at `KeyMissingForExistingDatabase`, whose way out is the wipe |

If the retirement cannot be written, the marker is not removed either. After a wipe that deleted everything the outcome is `WipeUnfinished`, and the next start only has the markers left. When a wipe is cancelled the outcome is also `WipeUnfinished`, never `WipeCancelled`: a marker that may still be pending means the data is not safe from the next start, so the user is not told that it is.

### The start

`FirstLaunchInitializer` finishes a pending wipe at every start, before anything else (`finishPendingWipe`, also the first thing `initialize` does): with the `wipe-pending` marker, it closes the database, deletes the key, deletes the files and removes the markers, steps 1 and 3 to 5 above. While the marker exists it never creates a key and never opens the database, so no new key can ever meet the old database. A failure stops the start at the new first step, `InitializationStep.wipe`, with the typed failure (`KeyStoreUnavailable`, `StorageFailed`, `WorkStillRunning`, `WidgetFileOutOfReach`) and a retry; the marker stays. The step is announced only when a wipe is pending, so a normal start announces the same steps as before.

`LaunchController` finishes the pending wipe before it decides between the welcome screen and the check: after a wipe no database exists, so the welcome screen comes, and no key is created before the user confirms their age again (ADR 0013).

This is consistent with ADR 0015. Once the key is gone and while the `wipe-pending` marker exists, a database without its key is always finished as a wipe, whatever the `onboarding-pending` marker says. The `wipe-pending` marker is removed only after the database file is gone, so a database without its key and without either marker (the `KeyMissingForExistingDatabase` dead end) is never left by a wipe that the process survived or was killed in.

### Afterwards

The application action `LaunchController.wipeAllData` stops the work in flight, leaves the tabs (the launch goes to `LaunchInitializing(InitializationStep.wipe)`, so `appDatabaseProvider`, the dataset providers and every stream provider over them stop serving the old database), runs the wipe, then runs the start again from scratch. A completed wipe therefore ends on the welcome screen, as a first launch does. The action is allowed when the launch is ready (from Settings) and when it failed (so that the screen of `KeyMissingForExistingDatabase` can offer it, the way out ADR 0013 promises).

### Failure handling

The outcome is a `WipeOutcome`:

- **`WipeCompleted`**: everything above is gone. With `left`, everything but one thing of the widgets: `WidgetRemains.file`, the file of the iOS widgets, which this build cannot reach (ADR 0057), or `WidgetRemains.drawing`, the last drawing of an Android widget (ADR 0058). The screen then never says that everything was deleted. With `iconNotReset`, the app may still have the icon the user chose (ADR 0059), and the screen says so next to what was deleted.
- **`WipeCancelled`**: closing the database, writing the marker, or deleting the key failed, no earlier wipe was pending, and a valid key is still stored, read back as such. Nothing was deleted and the `wipe-pending` marker was retired, so the data is intact and readable, and the next start opens it as before. The screen tells the user that nothing was deleted. A key store that reports a failed delete but no longer holds the key is not a cancellation: the wipe goes on.
- **`WipeUnfinished`**: the wipe stopped part way and the `wipe-pending` marker stays, so the next start finishes it. This happens when a file or a marker could not be deleted after the key was gone, when work in flight was not known to have ended (see The crash-safe order), when any step of a wipe that was already pending failed, and also when the key store failed and could not be read afterwards, or the marker could not be retired after a failed key delete. In those cases the key may still be stored, and the next start finishes the wipe anyway: the user confirmed it, and finishing it is the conservative side for their privacy. It is also the outcome when the data cannot be called intact although nothing was deleted: a device whose key was already lost is never told that its data is intact, and a malformed key counts as lost, since it opens nothing. If the marker could not be written there, no wipe is pending, and the start stops at `KeyMissingForExistingDatabase` (or at `StoredKeyMalformed`), where the user can ask for the wipe again. The screen therefore says that the wipe did not finish, and the start that follows shows what is left to do.
  If the retirement was written but its sync reported an error, the outcome is `WipeUnfinished` too, although the next start may read `retired` and open the data: an outcome that promises too little is the safe mistake.

When an unexpected error stops the wipe, the outcome is read from the device, never assumed (`DataWipe.interrupted`): `WipeCancelled` only if no wipe is pending and a valid key is read back, else `WipeUnfinished`. The launch then stops at the wipe step with a retry that runs the start.

The action runs the start again after any other outcome: after `WipeCancelled` the check reopens the database and the tabs come back; after `WipeUnfinished` the start tries to finish the wipe at once, and shows the setup failure with a retry if it cannot. When that start does finish it (work that ended late, a file that could be deleted at the second attempt), the action returns `WipeCompleted`: the user is told what is true at the end, not what was true half way.

A wipe asked for on the failure screen of a lost or damaged key rests on one reading of the key store, which can fail for a moment and may have been made long before the last button. **The key is read once more, after the database closed and right before the marker is written** (`DataWipe.wipe(loss: JournalLoss.key)`), unless an earlier wipe is already pending. Waiting for the work in flight and for the database can take many seconds, and an answer from before that wait could be out of date. If a valid key is stored again, or the store does not answer, the wipe does not start: the outcome is `WipeNotStarted`, the start runs again, so that the journal opens or its failure is shown, and the user is told that nothing was deleted and why. Wiping an intact journal because of a reading that is no longer true cannot be undone; asking for the wipe once more can.

### The confirmation word

The word is localized ("DELETE" in English, "BORRAR" in Spanish) and belongs to the screen (`wipeConfirmationWord` in the ARB files). The domain only compares: `wipeConfirmationMatches(input, expected)` is true when both are equal after Unicode default lower-casing (`String.toLowerCase`, which is not locale-sensitive), and never for an empty word. Nothing is trimmed or normalized: a space, a newline or another spelling is a different word, so the user types exactly the word shown, in any case.

### The screen

`WipeScreen` (`lib/features/onboarding/presentation/`) opens from Settings > "Wipe everything" and from the failure screen of `KeyMissingForExistingDatabase` and of `StoredKeyMalformed` (`InitializationFailure.offersWipe`). It opens over everything, on the root navigator, without a route of its own: outside the ready state the router allows only the setup screen, and one screen for both ways in keeps one confirmation. No other failure offers it: a store that does not answer, a full disk or a database from a newer app can still give the journal back, and the data of `DatabaseUnreadable` is kept untouched as ADR 0013 decided. (Amended 2026-12-23 by docs/adr/0061-unreadable-database.md: `DatabaseUnreadable` offers it too, and what is checked again right before the marker is then the file, not only the key.)

- **What it says before anything else:** what is deleted, that it cannot be undone, and what the app cannot delete: files already exported or shared; the traces that flash storage keeps of deleted files, unencrypted ones for a plain export; temporary files that are not the app's and that the system refuses to delete; and what a power loss just after the wipe can undo (Consequences).
- **The export comes first.** From Settings the screen offers it. From a failure screen the journal cannot be opened, so the screen says that it cannot be exported and, since a key store can fail for a moment, to try again before wiping.
- **Two confirmations.** A button that must be held (the long press of UC-14), then the word. The long press is on this screen and not on the Settings entry, where nothing would tell the user to hold it. A tap only says that the button must be held. Nothing is touched before the last button, and Back leaves.
- **Whoever cannot hold a button activates it once instead.** Holding is not possible, or not reliable, with a screen reader, switch access, voice control or a keyboard. The semantics node of the button has a tap action that does what the long press does; only assistive technologies call it, since a finger acts on the button itself. Enter, Space and the select key do the same. A hint says so. This does not weaken the confirmation: the word still has to be typed, and that is what no accident does.
- **The help of the field** (only the word, any case) is a text of the screen in the size of the others, and also the hint of the field, which takes the focus at once. The 12 px help of a text field is too thin to be read, or measured, as the contrast of its color promises.
- **The keyboard must not change the word.** Autocorrect, suggestions and smart punctuation are off, and the comparison stays exact (above).
- **While it runs** the setup screen says that everything is being deleted, and system Back is blocked. The user can still leave the app or kill it: the marker covers that.
- **The outcome is told where the start ends,** because the screen that asked is gone by then. `LastWipe` keeps it until then: `WipeCompleted` on the welcome screen; `WipeCancelled` ("Nothing was deleted") in a dialog over the tabs; `WipeNotStarted` in that dialog, or on whichever screen the start ends; `WipeUnfinished` on the failure screen, whose heading says that the wipe did not finish, with the message of the failure and a retry. A start that finds an earlier wipe and cannot finish it shows the same failure screen (`LaunchFailed.wipePending`), a start that cannot even read whether a wipe is pending shows the ordinary one, since the journal may be intact and nobody may have asked for a wipe, and one that finishes it says that everything was deleted. No text says that the next start will finish a wipe: it may fail again.

## Consequences

- The deletion relies on destroying the key (a crypto-erase): flash storage does not guarantee that a deleted or overwritten file is gone, so the files are deleted, not overwritten. A copy of the old database without its key is noise.
- The marker writes use `flush: true`, which does not sync the directory entry. After a power loss (not a killed process) right after the key was deleted, the `wipe-pending` marker can be lost while the database survives: the start then stops at `KeyMissingForExistingDatabase`, whose way out is this same wipe, which the failure screen must therefore offer.
- A power loss can bring back a removed marker. It comes back retired, so it deletes nothing (see The marker). The sync is a plain `fsync`: on iOS it hands the data to the drive without forcing the drive's own cache out (`F_FULLFSYNC`, which Dart does not offer), so a marker that comes back pending is not impossible there, only limited to a power loss within moments of the retirement. On both platforms it also stays possible when the retirement could not be synced at the wipe nor at the next start: the start goes on, because stopping the app on a full disk would lock the user out of an intact journal.
- A power loss can also bring back a deleted file. The old database is unreadable without its key, and the start stops at `KeyMissingForExistingDatabase`, as above. A staging file that comes back in the temporary directory is removed by the start-up sweep of ADR 0044.
- On Android the read-back proves only the in-memory state, as for the key write of ADRs 0009 and 0015: `flutter_secure_storage` deletes with `SharedPreferences.Editor.apply()`, which writes the file asynchronously. A process killed, or a power loss, in that window brings the old key back. While the `wipe-pending` marker exists this is harmless: the next start deletes the key again before anything else, also when the files are already gone. If it happens after the marker was retired, the old key stays and, with no database left, the next first launch uses it for the new one, as an iOS reinstall does. The new journal is safe, but the crypto-erase of the old one is then only as good as the file deletion: someone with that key and the old blocks of the flash storage could read it. The window is short, and the plugin offers no synchronous delete to close it. Both effects can also come from the same power loss: if it undoes the deletion of the database and of the key together, after the marker was retired, the old journal opens again although the wipe was reported as completed. That residual risk is accepted for the same reason; the user can wipe again.
- A wipe whose key store keeps failing leaves the app on the setup failure screen with a retry until the store works; it never opens the old database or creates a key in the meantime.
- A key store that never answers leaves no wipe inside the app when the journal cannot be opened, only the retry: its failure screen does not offer the wipe, and a wipe asked for because of a lost key does not start (`WipeNotStarted`). The way out is then outside the app: clearing its data in the system settings on Android, or uninstalling it (on iOS the key can stay in the Keychain, without the journal).
- After `WipeUnfinished` caused by a key store that failed and could not be read, the data may still be readable until the next start finishes the wipe.
- The wipe adds steps to the first launch: they are in the fixtures, the crash tests and the fakes, as ADR 0013 requires.

## Amendment 2026-12-24: paused reads do not hold the database open

Drift closes a query stream by telling each listener that it has ended, and waits until each has heard. One that is paused never does. Riverpod pauses the reads of everything that is not visible: the other four tabs, the screens under another screen, and a provider that is kept alive while nothing listens to it. The launch leaves the tabs before the database closes, but their widgets, and with them the paused reads, go only once the next frames have replaced the page. Paused providers are not built again, so the closed `appDatabaseProvider` does not end them either.

So the wipe waited for the page to change, and when no frame came, because the app left the screen right after the confirmation, it waited the whole 10 seconds and was cancelled. Nothing was lost or half deleted, but a wipe that the user had confirmed did not happen.

`AppDatabase.close` now ends every open read itself: each read stream registers with the database it reads (`keepReadErrors`), and closing cancels the query and sends the end to the listener without waiting for it. A read that starts while the database closes, or after it, ends at once in the same way. This is in the database and not in the providers, so no screen or provider has to know about the wipe. The order of the steps, the marker and the 10 seconds are unchanged: the limit is still what ends the wait for an isolate that is stuck.

Only the wipe closes the database while the app runs, from Settings or from the failure screen (ADR 0061). An import writes into the open one.
