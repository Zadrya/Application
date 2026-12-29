# Releasing the Android app

How to make the APK file that people install, publish it on [the website](https://zadrya.github.io/), and update it. The reasons are in [ADR 0065](adr/0065-android-signed-release.md).

There are two ways, and both sign with the same key: [on GitHub](#each-version-on-github), where you only approve, and [on your Mac](#each-version-on-your-mac), where you can try the finished file on your phone before anybody else gets it.

Three rules protect the journals of your friends:

1. **Never lose the key**, and never sign with another one. Android would refuse the update, and removing the app deletes the journal.
2. **Raise the version** for every file that you send.
3. **Tag what you send**, before you send it.

## Once: make the key

1. Make a directory outside every repository and every folder that a cloud syncs:

   ```sh
   mkdir -p -m 700 ~/zadrya-key
   ```

2. Make the key. `keytool` comes with Android Studio, and asks for a password: make a long one in your password manager. Never write it into the command.

   ```sh
   "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" -genkeypair \
     -keystore ~/zadrya-key/zadrya-release.p12 -storetype PKCS12 -alias zadrya \
     -keyalg RSA -keysize 4096 -validity 18250 -dname "CN=Zadrya"
   ```

   If the terminal says "no such file or directory", Android Studio is in your own Applications folder: write `"$HOME/Applications/Android Studio.app/…"` in this command and in the next one.

   Everybody who has the app can read the `-dname`, so it has no name of a person.

3. **Back it up now**: the file as an attachment in the password manager, next to its password, and a second copy of both in another place, such as an encrypted USB stick. Open one of the copies to see that it works:

   ```sh
   "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" -list -keystore <copy>
   ```

4. Tell your shell where the key is, in `~/.zshrc`. Only the path, never the password:

   ```sh
   export ZADRYA_KEYSTORE=~/zadrya-key/zadrya-release.p12
   ```

5. Put the certificate of the key into the repository, **before the first file is built**. It is public, every APK holds it. On an up to date `main`, run `make release-apk`: it asks for the password and stops at once, with a line such as `echo 3f… >tool/release-certificate.sha256`. Run that line on a new branch and merge it through a pull request.

   From then on `make release-apk` only signs with this key. If the file is ever missing, take it from the tag of the last version, never from the key that you have at hand: that one could be the wrong one.

**If you lose the key or the password**, nobody can make them again. No installed app can be updated any more: each friend has to export the journal, remove the app, install one with a new key and import. **If somebody else gets the key and the password**, they can make an update that Android accepts as yours. Tell your friends to install nothing until they hear from you.

## Once: let GitHub publish

This puts a copy of the key into the secrets of the repository (ADR 0069). GitHub never shows a secret again, so it is **not a backup**: do step 3 above first.

Know what you accept with it:

- Whoever gets into your GitHub account can publish an update that every phone accepts. Protect it with a passkey or two-factor authentication.
- The approval can also be given by a program that uses your GitHub login, without a click and without a passkey: `gh` on your Mac can, and possibly a coding session that works on GitHub for you. If you do not want that, keep to the way on your Mac, where nothing is signed without the password.

To take it back, delete the two secrets on GitHub (Settings, Environments, `android-release`).

1. Make the environment `android-release`. Nothing runs in it before the approval, and only for `main`:

   ```sh
   gh api user --jq '{reviewers: [{type: "User", id: .id}], deployment_branch_policy: {protected_branches: false, custom_branch_policies: true}}' \
     | gh api -X PUT repos/Zadrya/Application/environments/android-release --input -
   ```

   ```sh
   gh api -X POST repos/Zadrya/Application/environments/android-release/deployment-branch-policies -f name=main
   ```

   Then switch off "Allow administrators to bypass configured protection rules" on its page on GitHub (Settings, Environments, `android-release`), and save.

2. Give it the key. Never leave out `--env`: without it, every workflow could read the key, and the release refuses to run:

   ```sh
   base64 -i ~/zadrya-key/zadrya-release.p12 | gh secret set ZADRYA_KEYSTORE_BASE64 --repo Zadrya/Application --env android-release
   ```

3. Give it the password. The command asks for it, so it is not in the history of the terminal:

   ```sh
   gh secret set ZADRYA_KEYSTORE_PASSWORD --repo Zadrya/Application --env android-release
   ```

## Each version, on GitHub

1. Merge a pull request that raises `version` in `pubspec.yaml`, both parts: `0.1.0+1` becomes `0.2.0+2`. If the version changes what the app stores or sends, or its permissions, update the privacy policy of the website first.
2. GitHub builds the app and waits for its tests, which takes about half an hour, and then sends you an email. Open the run (Actions, Release), read what it will publish, and choose "Review deployments", `android-release`, "Approve and deploy".
3. A few minutes later the version is on the website. Update your own phone from there first, see that the app opens with your entries, and then tell your friends: the app does not announce a new version.

You approve before anybody tried this file on a phone: the tests ran on an emulator. After a change of the database, the export, the reminders or the native code, take the way on your Mac instead, with [Before you share it](#before-you-share-it), and reject the run on GitHub.

A run that failed or that you rejected can be started again with "Run workflow", as long as the version has no tag. Do that too when the approval came so late that the run stops because the workflows changed. A run that waits for your answer holds back the next one, so reject what you do not want to publish. A bad version cannot be taken back from a phone: publish a new one, with a higher version.

## Each version, on your Mac

1. Raise `version` in `pubspec.yaml` in a pull request, both parts: `0.1.0+1` becomes `0.2.0+2`. The first version that you share is `0.1.0+1`, as it is: for that one, the pull request with the certificate is the last thing to merge. Once GitHub can publish, the merge also starts a run there: reject it.
2. When it is merged and CI is green on `main`. This commit is the one that is built, and later tagged:

   ```sh
   git switch main && git pull
   make release-apk
   ```

   It asks for the password, builds for a few minutes and writes two files, `zadrya.apk` and `zadrya.apk.sha256`, to a directory of this version, for example `build/release/0.1.0-1/`. Do not rename them: the website links to these names. If something is not right it says why and writes no file.
   It ends with the steps that are left, with the commands filled in. Keep that text until the file is published.
3. Try the file on the emulator, which has to be in English. This removes the Zadrya that is on that emulator. Start it in another terminal, and go on when its home screen is there:

   ```sh
   ~/Library/Android/sdk/emulator/emulator -avd Medium_Phone_API_37.0
   ```

   ```sh
   make smoke-test-android APK=build/release/0.1.0-1/zadrya.apk DEVICE=emulator-5554
   ```

4. Try it on your own phone: [Before you share it](#before-you-share-it).
5. Tag the commit that was built, and push the tag: copy the command that `make release-apk` printed. It names that commit, so it is right also when `main` has moved on. From now on the format of the journal and of the export in this version is frozen, and `make lint` refuses a change.

   ```sh
   git tag -a v0.1.0 <the commit that was built> -m "Zadrya 0.1.0" && git push origin v0.1.0
   ```

6. If the version changes what the app stores or sends, or its permissions, update the privacy policy of the website first.

   Publish both files as a release on GitHub, with its tool `gh` (once: `brew install gh` and `gh auth login`): copy the `gh release create` command that `make release-apk` printed. The download button of the website always gets the files of the latest release, so from that moment everybody gets this version. A release without these two names breaks the button, and one marked as a draft or prerelease is not offered.

   ```sh
   gh release create v0.1.0 build/release/0.1.0-1/zadrya.apk build/release/0.1.0-1/zadrya.apk.sha256 \
     --repo Zadrya/Application --verify-tag --latest --title "Zadrya 0.1.0" \
     --notes "Installation and updates: https://zadrya.github.io/install/"
   ```

   Write what is new into the release on GitHub afterwards.
7. Download the file from the website and install it over the app on your phone. Then tell your friends: the app does not announce a new version.

The release page also has the source code of the version, as the license asks. To send the file directly, send its SHA-256 in another way if you can, and the link `https://github.com/Zadrya/Application/tree/v0.1.0`.

## Before you share it

With the APK file itself, on your phone, in this order. It takes about half an hour, most of it waiting. These are the points of [the manual checks](manual-checks.md) that matter most for somebody who just uses the app; the rest is there.

A Zadrya on your phone that was built in another way, such as with `flutter run`, has another signature, and Android refuses the file over it. Export its journal, remove it, and import the journal later.

**Do you keep your own journal in the Zadrya on this phone?** These steps log invented doses into it, and step 9 deletes all of it. So do this first, before you install the new file:

- "Export data" in Settings, encrypted, saved outside the app. Test that file: "Import data", the file and its password. The preview has the numbers of your journal. Cancel there.
- Then install the new file over the app, and see that your entries are still there. That is step 7, done early. For step 1 it is enough that the app opens.

After step 9 the app is open with the invented doses. Choose "Import data" in Settings, **this** file (not the one of step 8) and "Replace my journal", and type the word it asks for. Your entries and settings are back, except the automatic check for updates and the app icon, which you set again. The app asks again about the Lock Screen. Your reminders come back switched off: turn them on again.

1. **Install and first start.** Send the file to yourself in the way your friends will get it, and open it from there. The app opens from its icon with the welcome screen, and "Start fresh" leads to an empty journal.
2. **Log a dose** of a substance that has a curve. The experience shows it, and its curve.
3. **Live display.** The app asks "Show the active experience on the Lock Screen?". Answer "With substance names" and allow the notifications. If you answered it before, it does not ask: turn it on in Settings, with the names. The notification shows the substance and the time counting, without a sound, and it is on the locked phone too. Turn on "Hide substance names" in Settings: the name is gone from it. Turn it off again.
4. **Widget.** Add the one of Zadrya to the home screen: it shows the active experience. A tap opens the app.
5. **Planned dose, with the app closed.** Plan a dose for five minutes from now and turn on "Remind me of planned doses" in the form. Swipe the app away and lock the phone. The notification comes at that time or some minutes later, never before, and a tap on it opens the experience. If it does not come, look at the battery settings of the phone: some makers stop the reminders of apps that are closed. Tell your friends what you had to change.
6. **Restart the phone**, with another dose planned for later. Do not open the app: its notification still comes.
7. **Update.** From the second version on, install the last file that you sent on a phone, log something there, and open the new one over it. For the first version, open the same file once more. Android offers to update, not to install, and then the entries, the settings and the widget are still there.
8. **Export and import.** "Export data" in Settings, encrypted, and save the file outside the app. Then choose "Import data", that file and its password: the preview has the numbers of your journal. Cancel there.
9. **Wipe.** "Wipe everything" in Settings. The welcome screen says that everything was deleted, and the notification of the live display and the content of the widget are gone. Choose "Import a journal" and take the file of step 8: your entries are back.

The steps passed on a Samsung Galaxy A15 on 2026-12-27, with the first build of 0.1.0 (commit ddb18a23), which was not shared.

If one of these fails, do not share the file. Write down the phone, its Android version and the step. If you keep your own journal on this phone, bring back your file then too, as described above: the invented doses are already in it.

## What to tell your friends

> **Installing.** You need Android 8 or later. Open the file on your phone. Android asks once whether the app you opened it with may install apps: allow it, and turn it off again afterwards if you like. Play Protect may say that it does not know the app. Install it only if the file came from me.
>
> **Updating.** Open the new file and choose "Update". Your journal stays. **Never remove the app to update it.** If Android does not want to install the update, change nothing and write to me.
>
> **Your journal is only on your phone.** Nobody else has it, me included, and it is in no backup of the phone. If you remove the app or lose the phone, it is gone. So export it now and then in the settings, and always before you remove the app or change phones. Keep the file and its password: without the password nobody can open it.
>
> **Reminders.** Some phones put apps to sleep that you have not opened for some days, and then their reminders do not come. On a Samsung, open Settings, Battery, "Background usage limits" and add Zadrya to "Never auto sleeping apps".

Who wants to compare the SHA-256 can do it on a computer: `shasum -a 256 <file>` on a Mac or Linux, `Get-FileHash <file>` in PowerShell on Windows.

## Google's developer verification

Read on 2026-12-25 on [Google's pages](https://developer.android.com/developer-verification); this can change, so read them again before each version ([questions](https://developer.android.com/developer-verification/guides/faq), [limited distribution](https://developer.android.com/developer-verification/guides/limited-distribution)).

An app that you send directly as a file is **not covered yet**, also not in Brazil, Indonesia, Singapore and Thailand, where it began on 2026-09-30 for some stores. In 2027 it is to reach the apps on all certified Android phones. Google gives no date for files that are sent directly. From then on an app that is not registered can only be installed **and updated** with adb, or on a phone where the "advanced flow" was set up, once, with a wait of a day.

Optional, but best done before that starts: a free **limited distribution account**, made for hobbyists who share with friends. It needs no government ID and allows up to 50 devices. You register the app and its key there, and each friend accepts an invitation, a link or a QR code, on the phone. It needs a Google account with 2-Step Verification and a payments profile, which gives Google your legal name and address.
