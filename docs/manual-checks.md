# Manual checks

Requirements whose verification in docs/SPEC.md is a manual review, with the steps to follow before a release that touches them. Record the device, the OS version and the result in the release's pull request.

## Export and import password screens: screenshots and the app switcher

Spec: Non-functional requirements, Security ("Screenshots and app switcher not hidden (no lock), except on the export and import password screens"). Design: docs/adr/0039-export-kdf-and-cipher.md, "Protecting the password screens".

Do the steps once on the export password screen and once on the import password screen; "the password screen" below is either one.

Android (the emulator `Medium_Phone_API_37.0` or a device):

1. Open any screen other than those two and take a screenshot (power and volume down, or `adb exec-out screencap -p > shot.png`): the app's content is in it.
2. Open the password screen and type a few characters. Take a screenshot: it is refused, or the app's content is black. Start a screen recording: the app's content is black in it.
3. On that screen, open Recents: the app's thumbnail is blank.
4. Leave the screen (Back, or finish the export or import) and repeat steps 1 and 3: screenshots and the thumbnail show the app again.
5. Optional, with adb: `adb shell dumpsys window windows | grep -A4 'zadrya.app.MainActivity}:'` lists `SECURE` in `fl=` only while the password screen is shown.

iOS (a device, or a simulator from the `ios` CI build):

1. Open the password screen and type a few characters.
2. Swipe up to the app switcher: the app's card is a plain background, with no password field and no other content. Go back to the app: the cover is gone and the screen is as it was.
3. Leave the screen and open the app switcher again: the card shows the app's content.
4. Take a screenshot on the password screen: iOS cannot block it, so it is taken, and the password field shows only dots.

## Export: the system share sheet

Spec: UC-11. Design: docs/adr/0044-export-and-import-files.md and docs/adr/0045-export-flow-and-plain-json-warning.md. The integration test replaces the system sheet, so this is the only check of the real one.

On Android and on iOS, with at least one ingestion in the journal:

1. Settings > "Export data" > "Export encrypted": type a password twice and export. The progress text is shown, the app stays responsive, and the share sheet opens with one `.zadrya` file. Note the time from the button to the sheet (ADR 0039), also on the slowest phone supported: a wipe waits 10 seconds for a key derivation, twice, and is only finished by a retry when it takes longer (ADR 0043, ADR 0045).
2. Save the file (Files, Drive or another app) and check there that it exists and is not empty.
3. Export again and close the sheet without choosing: the app says the system reports no share, and the password is still in the fields.
4. "Export without encryption": the warning appears, its button stays disabled until the box is checked, and the file shared is named `-unencrypted.json`.
5. Android, with a debug build: `adb shell run-as io.github.zadrya.app ls -R cache` shows no file under `export-staging/` after each share, and nothing under `share_plus/` after the app is started again.
6. iOS: export again, encrypted. In the share sheet choose "Save to Files" (or Mail) and cancel it there; if the share sheet is still open, choose another target. The second target must get the whole file. If it gets nothing or an empty file, iOS reported the end of the share while the sheet was still open, and the app had already deleted the staging file: record it as a failure.
7. Export encrypted and, while "Encrypting the file" is shown, go to the home screen; wait ten seconds and come back. The app must not crash, and must end in one of two ways: the share sheet is open, or opens now, with the whole file; or the app says that the export was not made and a new export works. It must not stay on a progress text with no share sheet, nor say that the file went to an app when none was chosen. Do it on Android and on iOS, because each decides on its own whether an app in the background may keep computing and may open a sheet, and record what happens. After it, step 5 must still hold.
