# 45. The export flow and the plain JSON warning

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-16

## Context

UC-11 is "encrypted with a password by default; plain JSON after an explicit warning; shared through the system share sheet" (docs/SPEC.md). ADR 0039 fixes the cipher and the protection of the password screen, ADR 0040 the files and the refusal of rows that cannot be read, ADR 0044 where the file goes and ADR 0047 the strength meter. The spec does not say what the warning says or whether it can be turned off, how the password is asked for, what Back does while the key is derived, what the app claims once the share sheet closes, nor what the file is called.

## Decision

### The plain JSON warning

- Settings > "Export data" offers the encrypted export first, as the main button. The unencrypted export is the second, plainer button.
- The unencrypted button always opens a dialog. It says that anyone who gets the file, and any app it is shared with, can read the whole journal. A checkbox, "I understand that anyone can read this file", enables "Export unencrypted"; the main button is "Encrypt instead", which goes to the password screen. Leaving the dialog any other way exports nothing.
- The warning is shown every time, with the checkbox clear. There is no "do not show again" and no setting: each plain file is a new copy of the journal outside the app's protection.

### The password screen

- It asks for the password and its confirmation. Only two things block the export: fewer than 10 characters (`passwordMeetsMinimum`) and a confirmation that is not exactly the same text. The strength level is shown in words while typing, and never blocks (ADR 0047). No text promises a level for a number of words.
- It says that the password cannot be recovered, and that it must be typed the same way to open the file (ADR 0039, Known limit).
- "Show password" shows both fields. Autocorrect, suggestions, autofill, keyboard learning and the smart quotes and dashes of iOS are off, shown or hidden: iOS turns the last two on in a field that is not obscured, and they would change what was typed.
- The screen opens over the tabs, on the root navigator, not as a route of the Settings tab. A tab keeps its screens alive while another tab is shown, so the screenshot protection of ADR 0039 would otherwise stay on over the rest of the app. This way it covers exactly this screen, and it has no location, so nothing about it reaches a route argument.
- If the protection cannot be turned on, the screen says so in words and goes on (ADR 0039 leaves this to this slice).
- The password stays in the fields only while the screen is open: it is cleared once the system says the file was shared, and dropped when the screen closes. After a failure, a cancel or a share sheet closed without a choice it stays, obscured as before, so the user can try again.

### While the export runs

- Reading the journal, then deriving the key and sealing the file, are shown as a text and a progress indicator. Writing and checking the JSON, the key derivation and the encryption run in other isolates.
- **Back and Cancel abandon the export, and neither is blocked.** Cancel returns to the form; Back also leaves the screen. Argon2id cannot be stopped halfway, so it runs to its end in its isolate and its result is thrown away: no file is written and no share sheet opens. A file already written is deleted. The export is abandoned when the page is popped or removed (Back, the back swipe of iOS, the router), not when its exit animation ends about half a second later.
- **One moment is left that a Back cannot stop.** From the stage "sharing" on, the file is with the share plugin, which copies it (Android) and asks the system for the sheet, and neither can be called back. A Back between that call and the sheet leaves the screen, and the sheet still opens. Nothing is sent without a choice in the sheet, and the staging file is deleted once the sheet answers, or by the next start.
- Once the share sheet is open, the system owns the screen: the export ends as the sheet ends. Leaving the screen does not stop the deletion of the staging file, which belongs to the export, not to the screen.
- **Another tab does not leave the screen.** An unencrypted export runs on the Settings tab, which keeps its screens while another tab is shown, so the export goes on and its share sheet can open over the other tab. This is intended: the user asked for the file and has not cancelled, and nothing is sent without a choice in the sheet.
- **A wipe stops the export first.** `ExportService.stop()` is registered with `WorkInFlight` (ADR 0043), so the wipe (UC-14) waits for it before it closes the database or deletes anything. It abandons every export under way and completes once none can write a file any more. It waits for a derivation to end, but not for an open share sheet, which may never answer: that export only loses its file. No export starts from then until the wipe is over (`isHeld`).
  - It also deletes share_plus's Android copies (ADR 0044), of this export and of earlier ones, although the chosen app may still be reading one: a wipe comes first. share_plus copies the file on a thread the app cannot stop, so the staging files go first. The plugin makes its directory, opens the staging file and then creates the copy: without a staging file no copy can start, and one that had just started cannot bring back a directory that is gone. A listing checks that it is.
  - It fails only when work may still write: a staging file could not be deleted while a share sheet is open, so the plugin may still copy it. The wipe then destroys the key and deletes what it can, but stays unfinished until a retry or the next start. Any other file it cannot delete is no reason to fail: the wipe deletes the same directories itself (`journalCopyNames`) and reports what is left.
  - The wipe waits 10 seconds for a derivation, twice (ADR 0043). Sealing 2 MB took about 0.35 s as compiled code on an Apple M4 (2026-12-22); a slow phone still has to be measured (`docs/manual-checks.md`). A longer derivation does not keep the data: its file is never written, and the wipe finishes with a retry or the next start.

### What the app claims afterwards

- A share is never reported as a saved backup. iOS and Android only report the target chosen, so the message after a share asks the user to check that the file arrived before relying on it.
- When the sheet reports no choice, the app says that the system reports no share; when the system does not say, the app says that too.

### The file

- `zadrya-YYYY-MM-DD.zadrya`, or `zadrya-YYYY-MM-DD-unencrypted.json` for the plain file, so a plain file says what it is wherever it ends up. The date is the device's local calendar day of the export.
- A plain file over 50 MB is refused, as a sealed one is: the import would refuse it. The message says that an encrypted export is compressed and may fit.

### Failures

- Every failure is one of a closed list (`ExportProblem`), each with a plain message in both languages: rows that cannot be read, records that do not fit together, a database error, a file over the cap, a full device, a file that cannot be written, a share sheet that does not open, and anything else. Each message says that no file was made or shared. No message, log or error holds the text of the underlying error, the password, a path or journal content.
- Rows that cannot be read as they were stored, or that belong to an experience that no longer exists, are counted by table (ADR 0040), with one message for both cases. No partial export is ever offered: the owner settled it on 2026-12-16 (ADR 0040).

## Consequences

- A user who exports plain JSON often meets the warning every time. That is the intent.
- Cancelling and exporting again at once can run two derivations at the same time, 64 MiB each, for as long as the first takes.
- The date in the file name shows when the export was made to whoever sees the file.
- The time of a derivation on the reference devices (ADR 0039) still has to be measured on them; the integration test prints it for the CI emulator and simulator.
