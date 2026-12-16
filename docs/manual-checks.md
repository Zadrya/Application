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
