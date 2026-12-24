# 50. The import flow

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-22

## Context

UC-12 is "pick a file, format detection, validation, preview with counts, merge or replace with confirmation" (docs/SPEC.md). ADR 0048 reads a file, ADR 0041 plans, ADR 0049 writes, and ADR 0044 says where the picker's copy goes. Left open: what holds the import together between the screens, when the copy is deleted, what each failure lets the user do, what happens to an import when its screen closes or a wipe starts, and what the wipe waits for.

The first part of this record is the flow without its screens. The last part, The screens, says what they add: the words, the typed confirmation of a replace and the protection of the password (ADR 0039).

## Decision

`ImportFlow` (`lib/features/backup/application/import_flow.dart`) is one notifier that lives as long as the app. The screens render its state (`ImportFlowState`, a sealed type) and call its actions; an action that does not fit the state does nothing. No state holds a password, a file name or the text of an error.

### The steps

| State | What the user can do |
| --- | --- |
| `ImportFlowIdle` | `pick` |
| `ImportFlowPicking`, `ImportFlowReading`, `ImportFlowDecrypting`, `ImportFlowPlanning` | `cancel` |
| `ImportFlowPassword` (attempts left, what happened to the last one) | `submitPassword`, `pick`, `cancel` |
| `ImportFlowPreview` (the plan, the answers, whether the journal changed) | `answer`, `choose`, `confirm`, `pick`, `cancel` |
| `ImportFlowMergeRefused` (rows that cannot be used, by kind) | `choose(replace)`, `pick`, `cancel` |
| `ImportFlowWriting` | `cancel` |
| `ImportFlowDone` (a summary of counts) | `cancel`, `pick` |
| `ImportFlowRefused` (`ImportRefusal`, ADR 0048) | `pick`, `cancel` |
| `ImportFlowFailed` (picking, picker busy, reading, planning, writing) | `choose` while the file is kept (planning, writing), `pick`, `cancel` |

- The first preview is of a merge, which loses nothing. The user chooses a replace, and gets the preview of that.
- A preview is planned again for every change (mode, answers), so what is confirmed is always a plan that was shown (ADR 0049). `answer` and `confirm` take the preview the user read, and do nothing when another one took its place: a second tap on a button never writes a plan nobody has read.
- **Refused is about the file, failed is about the device.** A failure never says that the file is damaged.

### The questions about planned doses

- A preview with questions (`plannedHereTakenInFile`, ADR 0041) can only be confirmed once the user has answered them, also when the answer is that no dose was taken. A dose left planned by oversight counts in no total or check, which understates what was taken.
- All questions are answered at once, and the plan with the answers is shown before it can be confirmed.
- The answers hold only for the questions that were asked (`asksTheSame`). When the journal changed so that a question did too, or when the write finds a changed journal (`ImportJournalChanged`), the new preview has no answers, says that the journal changed, and asks again.
- When the journal changed in something else while the user answered, the answers hold, and the new preview still says that the journal changed: its counts are other ones.

### The picker's copy

- The picker waits for the sweep of the start (`exportStartupSweepProvider`), which would delete the new copy, and copies left by an earlier pick are deleted before it opens.
- The copy is deleted as soon as its bytes are in memory, before they are parsed, and in any case before the flow leaves `ImportFlowReading`: after a refusal, a failure or a cancel too. An encrypted file waits for its password in memory only.
- At the end of a pick every directory of `pickerDirectoryNames` is deleted, the iOS inbox included. A cancelled import deletes only its own copy, so it never takes the file of a later pick.
- Its own copy is the whole directory the plugin made for it, since a provider's file name can add directories below it. It is only deleted inside the directories of `pickerDirectoryNames` directly in a temporary directory of the app, with links resolved: a directory of the user with the same name is never touched.
- A copy that cannot be deleted does not stop the import: the next pick, the next start and the wipe try again.
- On Android the system may end the app's activity while its picker is open. The plugin then copies the file with nobody to give it to. That copy stays in the app's private cache until the next pick, the next start or a wipe, and the user picks the file again. The plugin also keeps the name and address of that file in its own preferences (`flutter_file_picker_lost_data`), which hold no content. Every start and the wipe delete them (ADR 0043, A lost pick). No screen waits for it at the start: while the plugin still copies the file, they go when that copy ends, or at the next start if the app is closed before.

### A picker that is busy

file_picker refuses a pick while it still copies the file of an earlier one (`already_active` on Android, `multiple_request` on iOS). After a `cancel` that copy goes on, since the plugin cannot stop it, and with a cloud provider it can take long. A pick meanwhile fails with a problem of its own, `pickerBusy`, which the screens word as "try again in a moment". The abandoned copy is deleted when it ends. The pick that follows a `cancel` in the same run can therefore never get the file of the cancelled one: Android refuses it until the first has answered, and the answer goes to the first.

After a lost pick (above) the plugin does not refuse. It copies the lost file with no pick pending, and a new pick meanwhile gets that file as its own answer: the user would see the preview of a file they did not choose now, and the plugin would believe for the rest of the process that it still copies. This happened on the emulator (android_file_picker 2.4.1, a 600 MB file). So `pick` first waits for the deletion of the start (`lostPickSweepProvider`), which completes only when that copy has ended. It stays in `ImportFlowPicking`, where `cancel` works at once, and after 10 seconds it ends as `pickerBusy` without opening the picker. A later pick waits for the same copy again.

### The password

`submitPassword` passes the password on to the container, and neither the flow nor the reader keeps a reference to it. The isolate that derives the key holds it until that isolate has decrypted and decompressed the file. Dart cannot wipe the string itself (ADR 0039, Keys and passwords in memory).

A device failure while a password is tried (no memory, no isolate) uses no attempt and asks again, with its own reason.

### Leaving

`cancel` drops the file, the plan and the journal data, and what still runs ends unseen. While the import is written it stops the write, which is rolled back; when the write is already being committed it ends as done, so the app never says that nothing was imported when it was. A write that failed by itself, or found another journal, just before the stop ends like any cancelled import: nothing of the file stays in memory. The screens call `cancel` when they close.

### A wipe

The flow registers its stop with `WorkInFlight` (ADR 0043) and starts nothing while a wipe holds the work. The stop drops everything the flow holds before its first await, and then waits for:

- a copy the system is writing, which file_picker reports on Android, where a file from a cloud provider can take long. On iOS the system makes the copy before the picker closes, and the plugin only moves it;
- the writer (`ImportWriter.stop`, ADR 0049).

It then deletes the copies. It does not wait for:

- a picker that is open, since it may never answer, and waiting would leave every such wipe unfinished. A wipe cannot be asked for behind an open picker, so this is the case of a picker that went away without an answer. If one did answer later, the flow deletes the copy at once;
- a file being read, a key derivation or a planning. They work in memory and write nothing; their result has nobody to take it. Until their isolate ends, a copy of the journal in the file stays in the memory of the app, as ADR 0049 accepts for the planning.

### The catalog of a PsychonautWiki Journal file

`DatasetPwjCatalog` copies the names and the dose units of the active dataset. A name is the catalog's only when it is exactly the same. An alias or another case is not (ADR 0042, Catalog).

### What the preview says about a PsychonautWiki Journal file

Both are counts among the file issues (`ImportPlan.fileIssues`, ADR 0042), so the preview shows them before the user confirms, and the summary after:

- **`zoneUnknown`**, instead of `zoneAssumed`, when the device's zone could not be read (`DeviceZone.isFallback`). The import is not refused: the instants are exact, and only the clock times are shown in UTC. ADR 0026 allows the fallback only when it is said.
- **`substanceNotInCatalog`**, one for each dose of a name the dataset does not have in that very spelling, custom substances included: the app has no dose or duration data for it.

### Words

The words an import writes into notes (`ImportWording`) are given to `confirm` by the screens, in the language of the app at that moment.

### The screens

Settings > Import (`/settings/import`) shows each state of the flow. The spec leaves these points open:

- **The password has a screen of its own**, on the root navigator and without a route, as in the export (ADR 0045), so its protection never stays on behind another tab. It holds the protection from the moment it opens until it is gone, also while a password is tried. It empties its field when a password is submitted and when it closes, and it closes by itself when the file is open or refused.
- **It opens only while the Settings tab is shown.** A file from a cloud provider can arrive while the user reads another tab, and a password screen over that would come out of nowhere. It opens when they come back.
- **Leaving cancels at once**, when the screen is popped (Back, the back swipe, the router) and not when its animation ends, by the mechanism of the export (`RouteLeave`). Another tab does not leave the import: it waits. Leaving while the import is written is told in a message, since the screen that would say it is gone: cancelled, or finished before it could be cancelled.
- **The questions come before the counts**, as boxes that start unchecked, all answered with one button. While a box differs from the answers of the preview shown, the import cannot be confirmed: what is written is always what was read. An equal or similar dose already taken here is shown with every question it answers (ADR 0041). A question about a similar dose of the file, under another id, says that it is a record of its own and what each answer does, shows every field that differs, and asks whether it is the same dose, not whether it was taken. A question also shows what confirming it adds to the notes, such as the original dose of zero of a PsychonautWiki Journal file, unless they hold it already.
- **A new preview is announced to screen readers**, by its first line. After the answers it opens at its numbers instead, under the line that says they include them, which is then the one announced: at the top again, with the same questions, it would look as if nothing had happened. A journal that changed meanwhile comes first, at the top.
- **A replace is confirmed with a typed word of its own**, REPLACE, with the field of the wipe (ADR 0043). It is not the wipe's word, so nobody types it from habit. The word belongs to one preview: another mode, another answer or a changed journal asks for it again.
- **A replace offers an export first**, opened over the import, which waits below it. When the journal has rows that cannot be read, no export can be made of it (ADR 0040): the screen says how many are lost for good, and does not offer what would fail. The same holds for a journal whose records can all be read but do not fit together, such as a dose of a custom substance that does not exist: nothing is counted there, so the plan carries it (`ImportPlan.canExportFirst`) and the screen gives that reason.
- **A replace says what happens to the settings.** Those of a Zadrya file take the place of the device's, and the screen says the two exceptions: the automatic check for new substance data stays as it is on the device, and hidden substance names stay hidden unless the file shows them (ADR 0041, Replace). It says so for every such file, whatever the device's setting is. A PsychonautWiki Journal file has none, so they stay. Adding a Zadrya file says that its settings are not brought in (ADR 0041).
- **A PsychonautWiki Journal file shows no zone of its own in a question**, since it has none: its times are shown in the zone of the dose on the device, which is the one that stays.
- **Dates of the file** are shown with the clock of the system, as an approximation of the days: the file can have several zones.
- **Running out of password attempts does not blame the file.** The title says that it was not opened, not that it cannot be imported: it may be the right file and the wrong password.

## Consequences

- The import of the first launch (UC-01) can use the same flow. It needs a way to pass `alongside` to `ImportWriter.write` (ADR 0049, ADR 0015) through `confirm`, and a database before the launch is ready (`importWriterFactoryProvider`). Neither is built here; docs/adr/0051-onboarding-import.md adds both.
- Answering questions plans the import again, 1 to 1.5 s for a large journal on the development machine (ADR 0049).
- What only a device shows, such as where iOS puts the document picker's copy, is in `docs/manual-checks.md`.
