# 65. A signed Android file for friends, before the stores

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-25

## Context

The owner first shares the Android app with friends as an APK file; the stores come later (docs/SPEC.md, "Channels"). Until now every build was signed with the debug key, which differs from computer to computer and whose password everyone knows, and nobody had seen the app start after R8 shrank it.

Android only installs an update over the app when it has the same signature and no lower version code. The journal lives in the app and in no backup (ADR 0012). So a wrong key or a wrong version makes a friend remove the app, and with it the journal. That is the harm to avoid here.

## Decision

`make release-apk` (`tool/release-apk.sh`) is the only way to a file that is shared. docs/releasing-android.md tells the owner how to use it.

### Signing

- **The file is signed after the build**, with `apksigner`, not by Gradle. Gradle signs with the debug key as always, and `apksigner` replaces that signature. So no build script, plugin or Gradle daemon sees the key or its password, nothing of it can stay in `build/`, and the builds of CI and of development need no key and did not change.
- **The key comes from outside the repository**: `ZADRYA_KEYSTORE` is its path, and a path inside the repository is refused. The password is asked for in the terminal, or read from `ZADRYA_KEYSTORE_PASSWORD`. It is never an argument, never printed, and only `keytool` and `apksigner` get it, each in its own environment. There is no properties file: it would hold the password in clear text.
- **No key, no file.** The target fails with the reason, before the build. A debug key in the keystore is no key. After signing it reads the signature back: it must be valid, have one signer, and not be that of the build.
- **The certificate is in the repository before the first file is built**, in `tool/release-certificate.sha256` (it is public, every APK holds it). The first run stops before the build and prints the line that writes it. From then on the target refuses another key, before the build, and a file with another certificate, after it. So the commit that is built, tagged and shared first already holds the certificate, and the second version is compared with it. When the file is missing although a version has a tag, the target refuses and does not offer the value of the key at hand, which may be the wrong one: it names the tag and the APKs that were sent.

### One file for arm64-v8a and armeabi-v7a

| For | Size |
| --- | --- |
| arm64-v8a | 27 MB |
| armeabi-v7a | 26 MB |
| both | 51 MB |

A friend's phone is unknown and Android 8 still runs on 32-bit ones, and with two files somebody gets the wrong one. 24 MB more is the smaller problem. Some Chromebooks and the emulators are x86_64, phones are not. The native libraries are stored without compression, as Android loads them from the file, so the size is that of the download too. The target checks that each architecture has the Dart code, the engine and SQLite3MultipleCiphers, and the same libraries as the other, and that there is no third one. A package brings its library for every architecture, and Flutter keeps those for its own three, so the first build also had one library for x86_64: such a device would have installed the app and missed the engine. `android/app/build.gradle.kts` now keeps only the architectures that are built. This does not go together with `flutter build apk --split-per-abi`: Gradle refuses a build that has both `abiFilters` and a split by architecture, so whoever wants one file for each has to take that block out. The key derivation of the export is Dart code (ADR 0039).

### Versions

- The version is the one of `pubspec.yaml`. The target refuses a code that is not above that of every tag `v<version>`, and a name that has a tag. It fetches the tags first, and fails when it cannot. It also refuses uncommitted changes, also when they come during the build: the file must be what one commit gives, which the license asks for too. That commit must be in `origin/main`, so that it was reviewed and its tag stays reachable.
- The owner makes the tag, by hand, before the file is sent. The target prints the command with the commit that it built, since `main` may have moved on by then, and says what is left to do before the file is sent. A workflow that publishes is not part of this.

### Frozen schemas

From the first tag on, somebody has a journal with that schema. `make frozen-schemas` (`tool/check-frozen-schemas.sh`), part of `make lint` and so of a required check, compares every `drift_schema_v<N>.json` and every export schema with each tag: they must be there and the same to the byte. So a change of a table needs a new `schemaVersion` with its migration (ADR 0010, ADR 0013), since `make database-schema` would otherwise change the dump, and a change of the export needs a new `formatVersion` (ADR 0040). Before the first tag nothing is frozen.

The `lint` job now fetches the whole history, because a shallow clone has no tags. The check fails in CI on a shallow clone instead of passing without having looked.

### The release app is started in CI

The `integration-android` job builds the release app before the emulator starts and, after the integration tests, runs `make smoke-test-android` (`tool/android_smoke_test.py`) on the same emulator. It installs the file, starts it from its icon, goes through the welcome screen into the empty journal, ends the app and starts it again. The journal must open without the welcome screen. So the key store, the encrypted database and the bundled dataset work in the shrunk app. It fails on a crash, an unhandled exception, a process that is gone, or a screen that does not come, and then prints what the app showed and logged.

- **The emulator is x86_64 and phones are not.** CI builds the app for `android-x64`, with the same Gradle setup. R8 does the same for every architecture, so what it removed wrongly is found. What only the ARM code does is not covered by CI. The owner can run the same test with the finished file on the arm64 emulator of a Mac.
- **It reads the screen with `uiautomator`**, part of Android, and the texts of `app_en.arb`. A start without a crash alone would not tell the welcome screen from an error screen. No test library gets into the app.
- **It only runs on an emulator**, because it removes the app. The debug app of the integration tests is removed first, as its signature can differ.
- **The integration tests are as before**: they run first, and the Gradle daemon of the release build is stopped before the emulator starts. By the times of the `android-build` job it costs about four minutes of build.

### The file is published on GitHub (added 2026-12-28)

The website (Zadrya/zadrya.github.io) offers the app to everybody, not only to friends. Its button links to `releases/latest/download/zadrya.apk` of this repository, so it needs no change for a new version. For that the two files have the same names in every release, `zadrya.apk` and `zadrya.apk.sha256`, and `tool/release-apk.sh` writes them to a directory of the version, `build/release/<name>-<code>/`. The script prints the command that publishes them and does not run it. Since 2026-12-29 a workflow can do all of it after the approval of the owner (ADR 0069).

## Consequences

- Whoever loses the key or its password can never update the installed apps. The backup of the key is the owner's task, and docs/releasing-android.md says so first.
- With Play App Signing, Google signs with a key of its own unless it is given this one. If the app of the Play Store gets another key, friends cannot update to it and must export, remove and import. To decide before the store release.
- Google's developer verification does not cover files that are sent directly yet, and is to do so in 2027 or later. An app that is not registered then can no longer be updated in the normal way. The spec has the registration of the package and the key in its list, and docs/releasing-android.md says what the owner can do.
- The size of the file grows with every architecture. Two files, or the bundle of a store, can come later without a change for who has the app.
- The checks trust the tags. A file that was sent without a tag is unknown to them.
- The smoke test needs the English texts, and changes with the screens of the first launch.
