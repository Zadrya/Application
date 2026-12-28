# Manual checks

Requirements whose verification in docs/SPEC.md is a manual review, with the steps to follow before a release that touches them. Record the device, the OS version and the result in the release's pull request.

## Wipe everything

Spec: UC-14. Design: docs/adr/0043-wiping-all-data.md, "The screen". The integration test wipes a real device from Settings; these are the things it cannot see.

On Android and on iOS, with a debug build and some ingestions in the journal:

1. Settings > "Wipe everything": tap the first button. The screen says that a tap is not enough. Hold it: the field appears, with the keyboard open. Type the word with the system keyboard, also in lower case: the keyboard neither corrects it nor adds a space, and the last button is enabled only for the whole word.
2. Go back before the last button and open the Journal: everything is still there.
3. With TalkBack, and with VoiceOver, repeat step 1 without holding anything: a double tap on the first button is enough, its hint is read, the focus goes to the field, and the word is still asked for. Repeat with Switch Access (Android) and Switch Control (iOS).
4. Wipe. The progress text is shown, Back does nothing on Android, and the welcome screen says that everything was deleted.
5. Android: `adb shell run-as io.github.zadrya.app ls -R files cache` shows no database, dataset or export file. Go through the first launch again: the journal is empty.
6. With journal data again, wipe and kill the app while the progress is shown (`adb shell am force-stop io.github.zadrya.app`, or the app switcher on iOS). Open it: it ends on the welcome screen, never on the old journal. If the kill came before the wipe wrote its marker, the journal opens intact: try again.
7. Android, for the failure screen: with journal data, stop the app, run `adb shell run-as io.github.zadrya.app rm -r shared_prefs` and open the app. It says that it cannot find the key and offers "Try again" first and "Wipe everything" below it; the wipe screen says that the journal cannot be exported. Wipe: the welcome screen follows.
8. Android, for what the file picker keeps about a lost pick: with journal data and an import file that takes seconds to copy (a large one, such as `adb shell dd if=/dev/zero of=/sdcard/Download/big.json bs=1048576 count=600`, or one from a cloud provider), turn on "Don't keep activities" in the developer options, start an import and pick the file. The app comes back without the import. Start another import at once: the picker opens only when the first file has been copied, or the app says to try again in a moment; it never shows anything about the first file. `adb shell run-as io.github.zadrya.app ls shared_prefs` shows no `flutter_file_picker_lost_data.xml` once the file has been copied, and the journal still opens, so the files of `flutter_secure_storage` are still there. Then stop the app, put a file back with `adb shell "run-as io.github.zadrya.app sh -c 'echo x > shared_prefs/flutter_file_picker_lost_data.xml'"`, open the app and list again: the file is gone. Turn the option off, wipe, and list once more: it is not there either.

## A journal that cannot be opened

Design: docs/adr/0061-unreadable-database.md. The tests damage real files on a computer; these are the things they cannot see. On Android with a debug build, some ingestions in the journal and an export of it saved outside the app; `run-as` stands for `adb shell run-as io.github.zadrya.app`. Stop the app before each change to its files (`adb shell am force-stop io.github.zadrya.app`).

1. Copy the database: `run-as cp files/database/zadrya.db files/keep.db`. Damage its first page: `run-as dd if=/dev/zero of=files/database/zadrya.db bs=16 seek=4 count=4 conv=notrunc`. Open the app: it says that the journal cannot be opened, names both possible causes, and shows "Try again" first and the offer to wipe below it.
2. "Try again" shows the same screen. Open the wipe, go back, and close and open the app: the file is still there (`run-as ls -l files/database`).
3. Put the copy back without closing the app: `run-as cp files/keep.db files/database/zadrya.db`. "Try again" opens the journal with everything in it.
4. Damage the file again as in step 1 and open the app. Go through the wipe up to the last button with the word typed. Put the copy back as in step 3, and only then press the button: nothing is deleted, the journal opens, and the app says that it could not confirm that the journal cannot be opened.
5. Cut the file short: `run-as truncate -s 40000 files/database/zadrya.db`. The same screen appears, not the one about free space. Wipe: the welcome screen says that everything was deleted, and `run-as ls -R files` shows neither the database nor `keep.db`. Import the export from the first launch: the journal is back.
6. Fill the device's storage (`adb shell dd if=/dev/zero of=/sdcard/fill bs=1048576`), with a healthy journal, and open the app: whatever it says, it never offers the wipe. Delete `/sdcard/fill` afterwards.
7. iOS and Android: restart the device and open the app as soon as it is unlocked for the first time. The journal opens, or the app asks to try again and that works.
8. With TalkBack, and with VoiceOver on a build whose database was replaced with the container tools of Xcode, read the failure screen at the largest text size: the message, "Try again", the heading of the offer, its four texts and the button, in this order.

## Journal list: swipe to delete

Spec: UC-03. Design: docs/adr/0035-journal-list.md, "Swipe to delete". The tests move a simulated finger; these are the things they cannot see. On a phone with some experiences in the journal:

1. Swipe a card slowly to the left and let go before half: it springs back. Do it again with a short, quick flick: it springs back too. Scroll the list quickly up and down, also a little askew: no card is deleted.
2. Swipe past half: the bin becomes larger and filled. Let go: the card leaves, the others close the gap without a jump, and "Experience deleted" stays for 10 seconds. "Undo" brings the card back to its place.
3. Android with gesture navigation: start the swipe at the very right edge of the screen. The system takes it as Back, and no card is deleted.
4. With TalkBack, and with VoiceOver, focus a card and open its actions: "Delete experience" is there and deletes it, and "Undo" can be reached in time. Repeat from the menu of the experience screen.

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

## Import: the copies of the picked file

Spec: UC-12. Design: docs/adr/0044-export-and-import-files.md ("The iOS inbox") and docs/adr/0050-import-flow.md. Tests replace the system's document picker, so only a device shows where it puts its copies.

1. iOS, with a development build and Xcode on another machine: import a file from iCloud Drive and one from "On My iPhone", and cancel the picker once. After each, download the app's container (Window > Devices and Simulators): `tmp/` has no file under `flutter_file_picker/` nor under any directory whose name ends in `-Inbox`. If there is an inbox with another name than `io.github.zadrya.app-Inbox`, add it to `pickerDirectoryNames` (`lib/core/platform/scratch_files.dart`).
2. iOS: open the picker and pull its sheet down while it loads a large file from iCloud Drive. Do the check of step 1 again: a file left in the inbox must be gone after the next start.
3. Android, with a debug build: import a file, and cancel the picker once. `adb shell run-as io.github.zadrya.app ls -R cache` shows no file under `file_picker/` after each.
4. Android, with "Don't keep activities" on in the developer options: pick a file. The app comes back without the import, which has to be started again; the copy the plugin made then is gone after the next pick or the next start.

## Import: the screens

Spec: UC-12. Design: docs/adr/0050-import-flow.md, "The screens". The integration test imports an encrypted export with the system's picker replaced; these are the things it cannot see.

On Android and on iOS, with some ingestions in the journal and an encrypted export of it saved outside the app:

1. Settings > "Import data" > "Choose a file": pick the export from the device, and then again from a cloud provider. The progress text and Cancel are shown while the file arrives, and the password screen opens by itself. Note the time from "Open the file" to the preview, also on the slowest phone supported.
2. Android: while a large file of a cloud provider is being copied, cancel and choose a file again. The app says to try again in a moment, and it works once the copy has ended.
3. While a cloud file arrives, open another tab: no password screen appears over it. Go back to Settings: it opens.
4. Type a wrong password: the attempts left go down, the field is empty and the app says that it cannot tell a wrong password from a damaged file. Leave with Back (Android) and with the back swipe (iOS): the import is over, and Settings > "Import data" starts again from the beginning. On iOS, start the swipe and let go before the middle: the screen comes back, and the password still works.
5. Import a PsychonautWiki Journal export: the counts, the dates and the notices about the file are those of that journal, and the times of a few doses are the ones that app shows.
6. Choose "Replace my journal": the button stays disabled until the whole word is typed with the system keyboard, which neither corrects it nor adds a space. "Export first" makes an export, and Back returns to the same preview. Confirm the replace with "Automatic update checks" off here and on in the file: it is still off in Settings.
7. With a large journal (thousands of ingestions), import and cancel while it is written: the app says that nothing was changed, and the journal is as it was. Do it again and go to the home screen while it is written; the app must come back with the summary or with a message, and never with half a journal.
8. With TalkBack, and with VoiceOver, go through steps 1, 4 and 6: each new step is read when it appears, the focus follows the order of the screen, and each question is read with its two versions. Then import a file that has a planned dose of the journal as taken, and answer its question: "The numbers below include your answers." is read, and the focus is at or just before the numbers, not back at the top. Do the same with a file that has a similar dose under another id (plan a dose here, and log it by hand 10 minutes later on another device): the question is read with what each answer does, and the box as "it is the same dose".

## Import: the first launch

Spec: UC-01. Design: docs/adr/0051-onboarding-import.md, "The screens". The integration test ends a first launch with an import, with the system's picker replaced; these are the things it cannot see.

To make the export with hidden names, turn on Settings > "Hide substance names" and export with a password.

On Android and on iOS, on a fresh install (or after a wipe), with an encrypted export of Zadrya that has hidden substance names and an export of PsychonautWiki Journal saved on the device:

1. Go through the welcome screen, tap "Import a journal" and pick the Zadrya export. The password screen opens by itself, and is protected as in the checks of the password screens above.
2. Leave the password screen with Back (Android) or the back swipe (iOS), and then the import: the choice is shown, and "Start fresh" and "Import a journal" both still work.
3. Import the Zadrya export. The preview offers no replace, and says that the choice to hide substance names is imported and other settings are not. Confirm: the tabs open with the summary over them, which says it again. Close it: the journal has the data of the file, and Settings > "Hide substance names" is on. Close the app and open it: the summary does not come back.
4. Wipe, and repeat step 3 with the PsychonautWiki Journal export: it says that no setting is imported and that hidden names are not hidden here.
5. Wipe, start an import of a large journal (thousands of ingestions) and kill the app while it is written (`adb shell am force-stop io.github.zadrya.app`, or the app switcher on iOS). Open it: it shows the welcome screen, or the tabs with the whole journal, and never the tabs with a part of it.
6. With TalkBack, and with VoiceOver, repeat step 3: each button of the choice is read with what it does, and the focus goes to the summary when it opens and to the tabs when it closes.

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

## The colors of the substances

On both platforms, once for each release that changes them (docs/adr/0066-substance-colors.md):

1. Install over a version without colors, with doses in the journal: the dots of the calendar have the color of their class the first time it is opened, and the same ones after a restart.
2. Look at a month with substances of several classes, outdoors and in the dark, in both themes: the classes can be told apart at the size of the dots, and the ring is visible around the lightest ones.
3. Open an experience with several substances, a second route and a companion, in both themes: the curves can be followed, the numbers on them can be read, and the now line does not look like one of them.
4. Add a timed note, give it a color and take it away again: its flag on the timeline and its icon below follow, and the notes of the version before have no color.
5. Change the color on the page of a substance and in the logging form, with VoiceOver or TalkBack: each color is read by its name, with its group, and the one in use as selected.

## Notifications

Spec: UC-09, "Reminders and alerts". Design: docs/adr/0055-notification-delivery.md and docs/adr/0063-reminder-screens.md. The reminders are in Settings > "Set reminders and alerts". The tests replace the system, and no test sees what it shows.

On Android and on iOS, with an active experience, hydration, a supplement with a label and the redose alert turned on:

1. A fresh install asks for no permission at start. The first reminder turned on asks for it once.
2. Each notification appears, never before its time. Note how late it is with the screen off for an hour. On Android it vibrates or not as the channel "Reminders" says in the system settings: the app removes the permission `VIBRATE`, and this is the only check that it is not needed.
3. The small icon on Android is a clock, not a white square, in a debug and in a release build.
4. On a locked phone set to hide sensitive content (Android) or with "Show Previews" set to "When Unlocked" (iOS), no text is shown.
5. With one notification on show and one pending, turn on Settings > "Hide substance names". The one on show goes away, and the pending one arrives with the neutral text, hydration too. Repeat it, and kill the app right after the switch: at the next start only neutral texts are left.
6. Android, with a debug build: `adb shell run-as io.github.zadrya.app cat shared_prefs/scheduled_notifications.xml` shows what is pending, with the neutral text only while names are hidden.
7. Restart the phone, do not open the app, and wait for a pending notification: it appears.
8. With one notification on show and one pending, wipe everything. Nothing is on show, nothing arrives later, `scheduled_notifications.xml` is gone (step 6), and the app opens as on a first launch.
9. Repeat step 8 and kill the app while it deletes. Open it: the same holds.
10. Android: a redose alert with a long substance name and an approximate time can be expanded, and then ends with "The time is approximate."
11. With names visible a tap on a redose alert opens its experience. With names hidden a tap only opens the app. Try it with the app in front, in the background and closed (swiped away): each time it opens once. Then close the app and open it from its icon: the old link does not open again.
12. Turn on a supplement a few minutes ahead, change the zone of the phone in the system settings and come back to the app: it arrives at that time on the new clock.
13. Log a dose with the redose alert on, and another one an hour later: only the later alert comes.
14. On an iPhone, set several reminders for the next minutes, change them quickly several times and close the app: exactly the last ones come, none is missing and none is old. iOS removes notifications after it has answered, so a missing one is what to look for.
15. On a fresh install turn on the redose alert and refuse the permission. The switch stays on, and the screen says that no reminder can appear. "Open system settings" opens the page of Zadrya's notifications (on iOS before 15.4 the page of the app). Allow them there and come back: the message is gone, and a dose logged now gets its alert. Turn them off in the system settings and come back: the message is there again.
16. Android: with a reminder on, before any notification came, block only the channel "Reminders" in the system settings and come back: the message of step 15 is there, and it goes once the channel is allowed again.
17. Add a supplement for two minutes from now with the name "Magnesium" and close the app: the notification comes, with that name. Hide substance names and repeat: the text is the neutral one. Repeat with an empty name and names shown: the neutral one too.
18. With the device on 24-hour time, the list and the time picker of a supplement use it.
19. Add a frequency rule of 2 uses in 7 days for a substance without doses, and log two doses of it: nothing after the first, the alert after the second, and again after a third.
20. With one notification on show and one pending, tap "Turn everything off": nothing is on show, and nothing arrives later.
21. With TalkBack and with VoiceOver, go through the reminders screen and both forms: each switch says its name, what it does and whether it is on, and the message of step 15 is read out when it appears.
22. Android 12 or later, with the notification history turned on in the system settings and names visible: let a redose alert come and dismiss it, and see that the history has its name. Hide names: the name is gone from the history, also from the list of dismissed ones. Repeat it, and kill the app right after the switch: the name is gone after the next start. Repeat it with a wipe instead. On Android 11 the name stays for up to 24 hours: "Hide substance names", the wipe screen and its outcome say so and nowhere else does a phone show that text, the menus they name are there, and turning the history off removes the name.
23. Android: block the channel "Reminders" in the system settings with a reminder on, then hide names and come back: the reminders screen still says that it is blocked, and it is still blocked in the system settings.
24. Android: with the channel "Reminders" blocked, wipe everything, set the app up again and turn on the redose alert: the screen says at once that no reminder can appear.
25. Plan a dose for five minutes from now and turn on "Remind me of planned doses" in the form, then close the app: the notification comes at that time or some minutes later, says the time it was planned for, and a tap opens its experience. Repeat with the names hidden: the text is the neutral one and a tap opens the app only.
26. Plan another one, then move it, delete it with its undo, and mark it as taken: the notification follows each change, and none comes for a dose that is gone or taken. Android can still list none of them, so wait for the time.
27. With a planned dose pending, change the time zone of the device and open the app: the notification comes at the same moment as before, with the time of the zone the dose was logged in.
28. Android: plan a dose for a few minutes from now, end the app's process (swipe it away) and leave the phone locked and unplugged. A few minutes after the time, if nothing has come yet, open the app: the notification does not come any more, which is the known limit of ADR 0054, and it never comes twice. Note how late it comes when the app stays closed.

## iOS: the file the widgets read

Spec: UC-10. Design: docs/adr/0057-ios-widget-extension.md, "The file the widgets read". The app writes it only while a widget that shows the content is installed (ADR 0053, Keeping the file up to date). They need a signed build with the App Group on a real iPhone: a simulator does not prove the protection of a file. To look at the file, download the container of `group.io.github.zadrya.app` with Xcode (Window > Devices and Simulators), or list it from a debug build.

1. Without a widget, log an ingestion: there is no `surfaces` directory. Add a widget and open the app: `surfaces/content.json` is there, and nothing else in that directory. Remove the widget and open the app: the directory is gone.
2. Lock the phone for a few minutes and wake it: the widget in the Today View (swipe right on the Lock Screen) still shows the content. Restart the phone and look before the first unlock: no content is shown. Unlock it: the content comes back without opening the app.
3. Make a backup to a computer and look into it (the group's folder, `AppDomainGroup-group.io.github.zadrya.app`): there is no `content.json`.
4. Turn on "Hide substance names": the file has no name, and the widget shows none.
5. Wipe with a widget on the Home Screen: `surfaces` is gone and the widget shows nothing of the journal. Note how long it takes. Repeat it, kill the app while it deletes, and open it: the same holds.
6. On a phone that can be erased: with the file there, install over it a build of the same version without the App Group entitlement, and wipe. The app says that the wipe did not finish and asks to be closed. Close it completely and open it: the welcome screen says that one file may be left, never that everything was deleted. Install the entitled build again and go through the welcome screen: `surfaces` is gone.

## The user's own substances

Spec: Substances (custom substances). Design: docs/adr/0067-own-substances.md. The widget tests use neither a real keyboard nor a screen reader.

On Android and on iOS, on a small phone, once with the largest text:

1. Journal > "+" > the substance: with the keyboard open the button "Add your own substance" stands right above it, and the list still scrolls. Type a name the catalog does not have, add it with the unit "drops" and log a dose: the form goes on with it without another search.
2. Type "Molly" and add it: the note about MDMA appears without hiding the field, and its button logs MDMA. In Spanish as well.
3. With TalkBack and with VoiceOver: the note is read when the name becomes one of the catalog, and again when it is one of your own. The disabled unit of a substance in use is read as disabled, and the reason under it is reached next.
4. Add "Lithium" and log it next to a substance that lists it (Cannabis, MDMA): the warning is the same as the one its page shows.
5. With a dose of your own substance active: the widget, the notification and the live display show its name, and none of them does after "Hide substance names" is on.
6. Export, wipe, and import the file: the substance is back with its unit and description, and its doses show its name.

## Logging a dose: the route and the unit

Spec: UC-02. Design: docs/adr/0027-logging-an-ingestion.md (Route, Units). The widget tests use neither a real menu scroll nor a screen reader.

On Android and on iOS, on a small phone, once with the largest text:

1. Log MDMA for the first time: "Oral" is chosen, its only route with data. Open the route menu: every other route is there, marked "(no dose data)", and the mark can be read whole. In Spanish as well.
2. Choose "Insufflated" and log 50: the unit is mg, there is no class, and the experience shows the dose without a curve and says why. Log MDMA again: "Insufflated" is chosen.
3. Log Caffeine for the first time: no route is chosen, "Save" is off, and TalkBack and VoiceOver read why after the name of the field.

## The app icon

Design: docs/adr/0059-app-icons.md. No test draws the icon the way a system does.

1. Android: the icon on the home screen and in the app drawer, with each icon shape the launcher offers. The sun is whole and the horizon reaches both edges.
2. Android 13 or later: turn on themed icons, in light and in dark. The sun, the line and the fainter hill can be told apart, and it does not look like the icon of a user account.
3. Android 12 or later: open the app from its icon. The launch screen shows the same icon, not cut, on the app's own background: light with the phone in light mode, night in dark. On an older Android and on iOS it is only that background. With the theme of the app set to the system's, the color does not change when the first screen appears.
4. iOS 18 or later: the home screen in the light, dark and tinted looks. In the dark one the system's background is behind the sun, not a black or white square.
5. iOS 26 or later: the clear look, light and dark. Nobody has seen it yet: write down whether the horizon and the sun can be told apart.
6. iOS: the icon in Settings, in a search and on a notification is not blurred.

### Choosing another icon

On iOS 18 or later, on Android 13 or later, and on an Android before 13.

1. Settings, App icon: choose each icon. The home screen shows it, and Settings marks it, also after the app was closed and opened. On iOS the system's alert appears once for each change, and not when the icon in use is chosen again.
2. Android: open the app from its icon, choose another one and wait ten seconds. Write down what happens: whether the app closes and how long after the change, whether Recents keeps it, and whether the icon on the home screen changes, moves or disappears. The list of apps shows exactly one Zadrya.
3. Android: show a notification of the app, change the icon, then tap the notification: the app opens. The same for a widget placed before the change. Then open the app from its icon: it is the same app, not a second one in Recents.
4. Android: choose another icon, install a newer build over it: the icon is still the chosen one, and there is one.
5. Android before 13: choose an icon and force the app to stop at once. The list of apps shows one or two icons, never none, and one after the next start.
6. iOS 18 or later: each icon in the dark and tinted looks. In the dark one it is the same picture, in the tinted one they all look alike. Android with themed icons: they all look alike.
7. Choose another icon, close the app and open it from that icon, then wipe everything. The main icon is back, and the welcome screen says that everything was deleted. On Android 10 or later wait ten seconds: the app usually closes by itself. Open it again: the welcome screen still says that everything was deleted. Go on with Continue, close the app and open it: it is not said any more. The app never closes a second time by itself.

## Android: the file the widget reads

Spec: UC-10. Design: docs/adr/0058-android-widget.md, "The file the widget reads". The app writes it only while a widget is installed (ADR 0053, Keeping the file up to date). With a debug build; `run-as` stands for `adb shell run-as io.github.zadrya.app`.

1. Without a widget, log an ingestion: `run-as ls files` shows no `surfaces`. Place a widget and open the app: `run-as ls files/surfaces` shows `content.json` and nothing else. Remove the widget and open the app: the directory is gone.
2. Turn on "Hide substance names" with a widget placed: `run-as cat files/surfaces/content.json` has no name, and the widget shows none.
3. Wipe with two widgets placed: `surfaces` is gone and neither widget shows anything of the journal. Note how long it takes. Repeat it, kill the app while it deletes, and open it: the same holds.
4. A drawing that fails: no phone does it on request, so build the app once with `error("refused")` as the first line of `draw` in `AndroidHomeScreen.kt`, installed over a build whose widget shows a name. Wipe: the welcome screen says that a widget may still show old data, never that everything was deleted, and `surfaces` is gone. Close and open the app: it says so again. Remove the widget: nothing of the journal is left on the home screen. Clear the storage of the app and place a widget with the same build: the welcome screen says nothing about a wipe. Do not keep that build.

## Android: the widget of the active experience

Spec: UC-10. Design: docs/adr/0058-android-widget.md. On a phone and with a release build, as the tests draw nothing: they do not know whether a home screen accepts the layouts, nor how late Android is.

1. In the list of widgets, Zadrya has one widget, its preview says "Open Zadrya", and it shows no made-up experience. It is not offered for the lock screen (Android 16 and later).
2. With an active experience: the widget shows the substance, the time counting, the curve and its start and end. Compare the curve with the timeline of the app. With an estimated one (a substance with only a total duration), it is dotted and "Estimated curve" is under it in every size that shows it; its dots and the dashes of a partial stretch can be told apart. Resize it to every size, turn the phone, and set the largest text: nothing is cut in the middle, and the time is always whole, also at the smallest height. Then change the text size with the widget on screen, without opening the app: the time is still whole.
3. In light and dark mode, and after changing it with the widget on screen, texts and curve can be read. In Spanish, the texts are in Spanish.
4. A tap opens the app where it was, with names shown and hidden, and never a dose form.
5. Turn on "Hide substance names" and go to the home screen: the name and the curve are gone at once.
6. Restart the phone: before the first unlock the widget shows no content, and after it the time is right. Set the clock an hour ahead and back, and change the zone: the time and the hours follow.
7. The end: with the app closed, note how long after the end the widget turns to "Open Zadrya": with the phone in use, with its screen off for an hour, in battery saver, and with the app not opened for some days. Until then it says when the effects may end, and nothing false. Stop the app by force before the end and look a day later: what is left names a date that has passed.
8. Remove the last widget and place one again, without opening the app: it says "Open Zadrya". Open the app: the experience is there. Do the same with the app only in the background, not closed.
9. With TalkBack: the name, the time and the notes are read, and the curve says its start and end. In the smallest size, the name, "Since the last ingestion" and the end, or that it is not known, are said too; with names hidden only "Since the last entry".

## Android: the live display

Spec: UC-10. Design: docs/adr/0064-android-live-notification.md and docs/adr/0062-live-display.md. On a phone with Android 14 or later and on one with an earlier version, in a release build, as the tests replace the system.

1. Before the question is answered, log a dose: no notification, no question of the system, and the system settings list no "Elapsed time" for the app. The same after installing this version over an earlier one with an active experience in the journal: only the question of the app is there.
2. Answer with names: the system asks for the permission once (Android 13 and later). The notification shows the substance and the time counting, makes no sound and leaves no badge on the icon. Opened, it shows the curve with its dates, nothing cut, in light and dark mode, and in Spanish with the phone in Spanish. A substance with only a total duration has a dotted curve with "Estimated curve".
3. With the largest text, opened: text without a curve, with the end and its date.
4. A tap opens the app where it was, and never a dose form.
5. Turn on "Hide substance names": the name goes at once, also from the Lock Screen. What is left is "Since the last entry", the time and "Remove". A long press shows "Elapsed time".
6. The Lock Screen with names, for each choice of the phone (all, without what is sensitive, none): the whole, the neutral one, nothing.
7. "Remove", with the app closed: it goes. Open the app: it does not come back until another dose is logged. The same after swiping it away (Android 14 and later), also right after a change of a dose.
8. Restart the phone and open the app: it is back. Swipe it away, restart and open the app: it is not. Update the app while it is on show, and open it: it is there.
9. Its end, with the app closed: it goes by itself. Note how late, with the phone in use, asleep for an hour, and in battery saver. Then open the app and log a dose: it appears.
10. With a reminder on show too, turn all reminders off: the live display stays. End the live display: the reminder stays.
11. Wipe with it on the screen: it goes first. Repeat it, kill the app while it deletes, and open it: the same holds.
12. Snooze it, if the phone offers that, then hide names: it comes back without a name.
13. `adb logcat` while it starts, changes and ends has no name and no time of a dose.
14. With TalkBack: the name, the time, the curve with its start and end, and "Remove" are read.
15. Notification history (Android 11 and later: system settings, Notifications, Notification history), turned on before the first dose. With a name on show, hide names, then open the history: no name. The same when the one with the name was swiped away before names were hidden, and after a wipe. On Android 11 the name stays there for up to 24 hours (docs/adr/0055-notification-delivery.md). While names are shown they stay in the history, also after the end.
16. Change the sound or the importance of "Elapsed time" in the system settings, then hide names: the choice is still there. Block it, then hide names and show them again: it is still blocked. Wipe, choose names again and log a dose: nothing is shown, and it is listed as blocked.
17. With the phone in a language written from right to left: the text and the button are readable, and the curve still runs from left to right, with its start under its left end.
18. On a phone of a maker that changes the notifications (Samsung and Xiaomi at least), step 2 and step 6 again: nothing is cut, and no name on a Lock Screen that hides what is sensitive.
19. Refuse notifications for the app with a reminder turned on (a hydration reminder and a dose just logged). Then answer the question with a yes and allow them: the reminder comes at its time, without closing the app. Refuse them instead: a message says that nothing is shown until they are allowed.
20. On a foldable phone: open it with the live display on show, then close it. Note whether the curve is cut before the next change.

## iOS: the widget of the active experience

Spec: UC-10. Design: docs/adr/0057-ios-widget-extension.md, "The widget". It needs a real iPhone.

1. In the list of widgets Zadrya has one widget, in small and medium only, with its name and description in English and in Spanish. The preview says "Open Zadrya" or shows the real experience, never an invented one.
2. With no experience, both sizes say "Open Zadrya" and nothing about what is active.
3. Log a dose of a substance with all its phases: both sizes show its name, the time counting by itself and the curve with a line at the present time. The medium one says until when the effects may last. Look again after 30 minutes without opening the app: the line has moved.
4. Compare the curve with the one in the app for a redose with a missing phase (dashed part), a substance with only a total duration (dotted, with "Estimated curve" under it) and one with a gap. At both sizes the dots, the dashes and the gap can be told apart, and no dotted curve is without its text. With a dose of each of the first two in one experience, the curve is dotted and the text says that it is incomplete. On the smallest iPhone, note whether the small size still has room for an estimated curve.
5. Leave the app closed until the time in the medium size: the widget goes to "Open Zadrya" by itself. Note how late.
6. Hide the substance names: "Since the last entry" and the time only.
7. A tap opens the app where it was, with names visible and hidden, and opens no form.
8. Restart the phone with an active experience and look before the first unlock: "Open Zadrya" at most. Unlock it: the content comes back within about 15 minutes without opening the app.
9. In the system settings turn off showing the Today View on a locked phone, or data on the Lock Screen: note what is hidden, and that no curve is left behind.
10. Light, dark and tinted Home Screens (iOS 18 and later), with a light and a dark tint, and the clear look where there is one: every text and the curve, dotted and dashed too, can be read.
11. The largest accessibility text size, both sizes, with a long substance name: nothing is cut in half, and the time is always there.
12. VoiceOver reads the name (unless a large text leaves only the time), the time and, in both sizes, until when the effects may last or that this is not known, also for a substance without a curve. With names hidden it reads no end.

## iOS: the Live Activity

Spec: UC-10. Design: docs/adr/0057-ios-widget-extension.md, "The Live Activity", and docs/adr/0062-live-display.md. It needs a real iPhone with a Dynamic Island and one without, and a second phone or a Mac for the notes.

The order to walk through them, so that nothing has to be set up twice:

1. The question, below: A with a journal of an earlier version, then B to D.
2. The short ones, with one experience: 1, 2, 11, 14, 4, 3, 9, 12 and 15.
3. What takes it off: 7, the first half of 8, then 13.
4. The first part of 10, the wipe with one on show and the kill during the wipe. A release waits for this one: do not go on if it fails.
5. How long the start of the app takes: 16. A release waits for this one too.
6. The ones that need hours, on two days or two phones: 5, then 6 with the second halves of 8 and 10 on the one that the system ended.

The question:

- A. Install the version before this one, log an ingestion with a long experience, and install this one over it. Lock the phone: nothing is there. Open the app: the question is in the Journal tab, under the first experience. Leave it, lock the phone, open the app again: still nothing on the Lock Screen, and the question is still there.
- B. On a new installation the question comes after the first ingestion, not before, and the undo of that ingestion can still be tapped.
- C. Answer "Not at all": nothing is there, also after a second ingestion. Turn it on in Settings: it is there at once. Wipe, log an ingestion and answer "Without substance names": no name on the Lock Screen, and "Hide substance names" is on in Settings.
- D. Wipe, log an ingestion, and forbid Live Activities for Zadrya in the system settings before the answer. Answer with names: the question goes, and a message says that nothing is shown until it is allowed there. Settings in the app says the same under the switch, and no longer once the switch is off. Allow them, turn the switch on and open the app again: it is there.

With one on show:

1. Answer the question with names and log an ingestion with a curve: the Lock Screen shows the substance, the time, the curve without a line at the present time, and until when the effects may last. The compact island shows a clock and the time, without the name. With another Live Activity running, the minimal one shows only the clock. Hold the island: it has the same as the Lock Screen. On the phone without an island the same appears on the Lock Screen.
2. A tap on each of them opens the app where it was, and nothing else.
3. Turn on "Hide substance names" and lock the phone at once: no name, no curve and no end, on the Lock Screen and in the island. The same on a paired Apple Watch and on a Mac, if they show it.
4. Log a dose whose curve is an estimate: dotted, in full color, with "Estimated curve". Edit it: the content changes without a sound or a vibration.
5. Close the app from the app switcher and leave it closed past the end: it says "Open Zadrya", with no time. Note how late. Open the app: it goes.
6. Leave the app closed for more than eight hours of a long experience. Note when it leaves the island, what the Lock Screen shows until it goes, and when that is. Open the app: a new one is there, and only one. Repeat it, and turn on "Hide substance names" while the ended one is still on the Lock Screen with a name: it goes at once.
7. Swipe it off the Lock Screen and open the app within 7 hours and 45 minutes of its start: it stays away (later, a new one starts if the experience is still active: ADR 0057). Log a later dose: it is back.
8. Forbid Live Activities for Zadrya in the system settings: it goes, and Settings in the app says so. Allow them again: it is back once the app is opened. Repeat it with one that the system ended after eight hours and that is still on the Lock Screen.
9. Kill the app with one on show and open it: there is still one, not two, and it follows the next change.
10. Wipe with one on show, and once more with one that the system ended after eight hours and that is still on the Lock Screen: it goes at once, and the app says that everything was deleted. If the second leaves the wipe unfinished, the system does not take off one it has ended: write it down in ADR 0057. Then, with one on show that has a name, kill the app during the wipe and open it again: it goes at that start, before the welcome screen says that everything was deleted. Do it several times, also with one that the system ended. If the app reports success and one is still there, stay on the welcome screen for 15 seconds, then leave the app and come back: the app looks again and ends what the system lists late. Note whether it went, and after how long. If it is still there, the system does not list it, and the wipe says something that is not true: note which of the two cases it was, how long it stayed and whether it still had the name, write it down in ADR 0057, and do not release the Live Activity before it is settled.
11. In English and in Spanish, in light and in dark, with the always-on display, and with the largest text: nothing is cut, and what does not fit is left out whole. With VoiceOver the Lock Screen is read as one element with the name, the time and the end, and the compact island says what the time counts.
12. With the phone connected to Console on a Mac, search for the name of the substance while one starts, changes and ends: it appears in no log.
13. Take one off by hand, close the app from the app switcher, restart the phone and open the app, all within 7 hours and 45 minutes of its start: it stays away. Log a later dose: it is back. Then restart the phone with one on show that has a name. Note whether it is back before the phone is unlocked, and after, and what it says. Open the app: there is one at most, with the right content. Repeat it, and wipe right after the restart: nothing is left, at the latest after 15 seconds on the welcome screen. Note whether it went only then.
14. Put the phone in StandBy (charging, on its side): it shows the clock, and after a tap the same as the Lock Screen over the whole screen, not cut. With names hidden, no name.
15. Connect the phone to CarPlay (iOS 26 or later): note whether it is there, and which look. With names hidden, no name. With names, write down in ADR 0057 whether the name can be read there.
16. **A condition for the release: the time ActivityKit takes on the main thread.** On the oldest iPhone the app supports, with a release build and the answer "yes", measure `areActivitiesEnabled`, `Activity.activities` and `Activity.request` with the Time Profiler of Instruments, at a cold start of the app each time: with none on show, with one on show, with Live Activities forbidden, and as the first start after a restart of the phone. Ten times each, since the spread counts as much as the usual time. Write the device, the version of iOS and the times down in ADR 0057. Above about 50 ms for one call, or with a large spread, the calls move off the main actor before a release.
