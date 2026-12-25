# Releasing the Android app

How to make the APK file that friends install, and how to update it. The reasons are in [ADR 0065](adr/0065-android-signed-release.md).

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

   Everybody who has the app can read the `-dname`, so it has no name of a person.

3. **Back it up now**: the file as an attachment in the password manager, next to its password, and a second copy of both in another place, such as an encrypted USB stick. Open one of the copies to see that it works:

   ```sh
   "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" -list -keystore <copy>
   ```

4. Tell your shell where the key is, in `~/.zshrc`. Only the path, never the password:

   ```sh
   export ZADRYA_KEYSTORE=~/zadrya-key/zadrya-release.p12
   ```

**If you lose the key or the password**, nobody can make them again. No installed app can be updated any more: each friend has to export the journal, remove the app, install one with a new key and import. **If somebody else gets the key and the password**, they can make an update that Android accepts as yours. Tell your friends to install nothing until they hear from you.

## Each version

1. Raise `version` in `pubspec.yaml` in a pull request, both parts: `0.1.0+1` becomes `0.2.0+2`. The first version that you share is `0.1.0+1`, as it is.
2. When it is merged and CI is green on `main`:

   ```sh
   git switch main && git pull
   make release-apk
   ```

   It asks for the password, builds for a few minutes and writes two files to `build/release/`, for example `zadrya-0.1.0-1.apk` and `zadrya-0.1.0-1.apk.sha256`. If something is not right it says why and writes no file.
3. Compare "certificate SHA-256" with the one of the last version. It must be the same. The first time, write it to `tool/release-certificate.sha256` in a pull request: from then on the command compares it for you.
4. Try the file on the emulator, which has to be in English. This removes the Zadrya that is on that emulator:

   ```sh
   make smoke-test-android APK=build/release/zadrya-0.1.0-1.apk DEVICE=emulator-5554
   ```

5. From the second version on, install it on a phone over the last one that you sent, with some entries in it, and see that they are still there.
6. Tag the commit that was built, and push the tag. From now on the format of the journal and of the export in this version is frozen, and `make lint` refuses a change.

   ```sh
   git tag -a v0.1.0 -m "Zadrya 0.1.0" && git push origin v0.1.0
   ```

7. Send the APK file and the SHA-256 of the file. Send the SHA-256 in another way than the file if you can, such as another messenger. Send too where the source code is, as the license asks: `https://github.com/Zadrya/Application/tree/v0.1.0`.

## What to tell your friends

> **Installing.** You need Android 8 or later. Open the file on your phone. Android asks once whether the app you opened it with may install apps: allow it, and turn it off again afterwards if you like. Play Protect may say that it does not know the app. Install it only if the file came from me.
>
> **Updating.** Open the new file and choose "Update". Your journal stays. **Never remove the app to update it.** If Android does not want to install the update, change nothing and write to me.
>
> **Your journal is only on your phone.** Nobody else has it, me included, and it is in no backup of the phone. If you remove the app or lose the phone, it is gone. So export it now and then in the settings, and always before you remove the app or change phones. Keep the file and its password: without the password nobody can open it.

Who wants to compare the SHA-256 can do it on a computer: `shasum -a 256 <file>` on a Mac or Linux, `Get-FileHash <file>` in PowerShell on Windows.

Google has announced that phones with Google services will only install apps of [verified developers](https://developer.android.com/developer-verification), country by country. If a friend cannot install the file for that reason, that is what is missing. Read there what applies now.
