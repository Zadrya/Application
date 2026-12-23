# 51. Importing during the first launch

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-22

## Context

UC-01 ends with "Option to import data from PsychonautWiki Journal or start fresh" (docs/SPEC.md). ADR 0015 allows an import while the `onboarding-pending` marker exists only if the marker goes after the data and the onboarding setting are committed. ADR 0049 gave the writer `alongside` for that setting, and ADR 0050 left two things open: how `confirm` passes it, and which database an import uses before the launch is ready.

The last part, "The screens", says how the first launch offers the import and what it tells the user.

## Decision

### One transaction ends the onboarding

The import's rows and `onboarding.completed` are committed in one transaction (`ImportWriter.write` with `markOnboardingDone` as `alongside`), and only then is the marker removed (`FirstLaunchInitializer.completeOnboardingWith`). `markOnboardingDone` joins the transaction it is called in.

| The app dies | Device | Next start |
| --- | --- | --- |
| before the commit | the setting is not done, nothing is imported, the marker is there | the welcome screen: the onboarding starts again |
| after the commit, before the marker is removed | everything is imported, the setting is done, the marker is there | removes the marker and opens the tabs |
| after the marker is removed | everything is imported, the setting is done | opens the tabs |

If the key is lost too (an Android key write that never reached disk, ADR 0015) while the marker is there, the database is discarded with the import in it, and the onboarding starts again. The tabs never opened, so all that is lost is a copy of the user's file.

A marker that cannot be removed after the commit stops the launch at the onboarding step with its failure, as after "Start fresh". The retry, or the next start, removes it; nothing is imported twice.

### No step of UC-01 is skipped

- An import of the first launch exists only in the state `LaunchChoice`. The launch reaches it only when the user has confirmed their age and seen the notice on the welcome screen in this run, and every step of the initialization has succeeded.
- `LaunchController.finishWithImport` does nothing in any other state, and `onboardingDatabaseProvider` gives the database in that state only. `appDatabaseProvider` still gives it only once the launch is ready.
- While the import is written, the controller refuses every other action, so "Start fresh" cannot cross it.

### A merge, and nothing else

The journal is empty, so there is nothing to replace and no planned dose to ask about. Only a merge is planned; choosing a replace does nothing. The rules of ADR 0041 and ADR 0049 are the same: should the journal not be empty after all, nothing in it is lost, a question is asked, and a changed journal is shown again.

A journal that cannot be read (`ImportJournalDamaged`) is reported as a preview that could not be made, not as a refused merge, since that state offers a replace.

### Settings stay the device's, but for hidden names

- A merge does not touch settings (ADR 0041), so the settings in a Zadrya file are not restored during the first launch: the theme, the language and the grouping window, among others, keep their defaults.
- **Hidden substance names are the one exception** (decided by the owner, 2026-12-23): when the file has them hidden, they are hidden here too. Someone who hid them on their last phone must not find them in a widget or a notification of the new one. It is written in the same transaction as the data. A file that shows them, or says nothing, changes nothing, so an import can hide names but never reveals them. A PsychonautWiki Journal file says nothing about it. An import from Settings that adds to the journal still leaves the device's choice alone.
- In particular, **a file never turns on the automatic check for dataset updates here**. It is off until the user turns it on. If the onboarding ever asks about it, the user's answer there stays, whatever the file says.
- A user who wants the settings of the file imports it again from Settings, as a replace. Whether that one may turn on the check is an open question for the owner, and this record does not decide it.

### Which import is running

Nothing sets a mode. The flow reads the launch state when the user picks a file: in `LaunchChoice` the import belongs to the first launch, in any other state to the journal. That is kept in the import itself and goes with it, so a cancelled import leaves nothing for the next one.

Every action first checks that the launch is still where the import began. If not, the import ends with nothing written. An import of the first launch therefore cannot be confirmed from Settings, nor the other way round.

### The end

- After the commit the launch goes to the tabs, or to its failure when the marker stays.
- The router then takes the import screens away. So the summary is kept outside the flow, in `lastOnboardingImportProvider`, until a screen dismisses it, as `lastWipeProvider` does for a wipe. The flow itself ends in `ImportFlowIdle`, so an import from Settings never starts with the end of this one.
- The summary holds counts and whether the file hides names, and lives only in memory. A wipe drops it. An app killed after the commit opens the tabs without it, and so without the notice that settings were not imported; the data itself is all there.
- Cancelled, or failed: the write is rolled back, the launch stays at the choice, and the user can try again or start fresh. A cancel that comes when the import is already being committed does not undo it: the onboarding is done.

### What the flow needs at that point

- The database is open: `initialize` succeeded.
- The active dataset provider reads the bundled dataset until the launch is ready. That is the dataset in use: a download needs Settings, which nobody has reached.
- The sweep of the start does not depend on the launch, and `pick` waits for it (ADR 0050).
- The stop for a wipe is registered with `WorkInFlight` as for any import. A wipe cannot be asked for at the choice, but the stop holds there too: it rolls the write back, and the launch stays at the choice.

### The screens

- **The choice offers both ways in**: "Import a journal", from a file of Zadrya or of PsychonautWiki Journal, and "Start fresh". The button is no longer named after PsychonautWiki Journal alone, as UC-01 words it, since the same import reads both formats.
- **The import is a page above the choice** (`/start/import`), so Back returns to the choice. It is the screen of Settings (`ImportScreen.onboarding`), with the same password screen and the same protection (ADR 0050). The router lets it stay only while the launch is `LaunchChoice`.
- **It offers no replace and no export**, since there is nothing to replace. A question about a planned dose is still asked should the journal not be empty after all.
- **It says twice that settings are not imported**, before the confirmation and in the summary, and what happens to hidden substance names: that the choice to hide them is imported, when the file has it, or else that names hidden before are not hidden here. It says so for every file, also one without settings, so the user never has to know which kind has them.
- **The summary opens over the tabs, once**, as a page and not a dialog, since the counts are long at large text sizes. It offers no other import. `lastOnboardingImportProvider` is emptied when the page opens, so nothing shows it again. The mechanism is the one that tells the outcome of a wipe (`TellOnTabs`).
- **Between the commit and the tabs the screen stays as it was**, with the progress of the write. The flow is idle by then, and showing its start would offer to import again.
- **Leaving while the import is written** says that it was cancelled only when it was. When the cancel comes too late, the summary over the tabs tells the user, and no message contradicts it. Until the write has ended the choice is already shown, but "Start fresh" does nothing: it must not cross the write, and the message or the tabs follow as soon as it has ended.
- **When the last step fails after the commit**, the failure screen first says that the import is saved and that trying again imports nothing twice. The retry opens the tabs with the summary.

## Consequences

- `importFlowProvider` has the same actions and states for both imports, so the same screens serve both. In the first launch they never get `ImportFlowDone` or `ImportFlowMergeRefused`.
- Someone who comes from PsychonautWiki Journal has to hide substance names again: its file does not say whether they were hidden.
- The app has no switch for hidden names yet, and shows no names outside itself. Both come with Phase 6; until then only an edited file hides them.
- An older version of the app that left an onboarding halfway without a marker behaves the same: the setting and the data still land together.
