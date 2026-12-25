# 60. Lint, unit tests and a release build for the native code

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23

## Context

The spec asks for ktlint, SwiftLint, XCTest and Kotlin tests on every pull request ("Static quality", "CI/CD"). Only XCTest ran. The widgets and the Live Activity will bring much more Kotlin and Swift, and CI never built the Android release app: it only merged its manifest, so nothing said whether R8 and resource shrinking work.

## Decision

- **Linters.** `make lint-native` (`tool/lint-native.sh`), part of `make lint` and so of the `lint` job, runs ktlint on the Kotlin files and Gradle scripts of `android/` and SwiftLint on the Swift files of `ios/`, those that git does not ignore. The script downloads each linter once, in the version of `tool/native-linters.lock`, and checks its SHA-256 every time it runs. They are not in `scripts/install-ci-tools.sh`, which the four repositories share.
- **Rules.** The default ones. ktlint uses the Android Kotlin style, which the Gradle scripts of Flutter's template already follow. SwiftLint has two exceptions: `statement_position` needs SourceKit, and the override that only calls `super` in `AppDelegate.swift` comes from the template.
- **SwiftLint on Linux only.** Its static Linux binary costs no macOS minutes. It has no SourceKit, so the rules that need it (`statement_position`, and some that are off by default) and the `analyze` rules, which need a build log of Xcode, do not run: they would need a macOS runner. On a Mac the script says that it skipped SwiftLint.
- **Before a commit** the hook lints native code only when it, or the setup of the linters, differs from `HEAD`.
- **Kotlin tests** live in `android/app/src/test` and run on the JVM with `make test-android-native`. What `android.jar` only declares does nothing there, so a test covers the logic around Android and not Android itself. A first Gradle run, in `tool/gradle-retry.sh` and with `--test-dry-run`, compiles and downloads everything and runs no test; the tests then run without the retry (ADR 0024).
- **TestNG, not JUnit.** JUnit 4 is under EPL-1.0 and JUnit 5 under EPL-2.0, and neither is on the license allowlist (`.github/workflows/licenses.yml`). TestNG and what it brings are under Apache-2.0 and MIT. It is a `testImplementation`, so it is not in the app, and `native_network_test.dart` allows it only as that and in its pinned version.
- **Release build.** `make build-android-release` builds the APK for arm64 only, as R8 does the same work for every architecture, and fails when R8 leaves no report of the code and the resources it shrank. It is signed with the debug key, as in Flutter's template, so it needs no secret. `make permissions`, `orientation` and `backup` now read the manifest of this build.
- **Where it runs.** The linters run in `lint`, a required check. The Kotlin tests and the release build run in `android-build`, which is not one, on the same runner and Gradle daemon as the debug build. The tests are a step of their own, after the builds and their checks, and run also when those fail, so that neither hides the other. The limit of the job goes from 30 minutes (ADR 0024) to 45, for three attempts of each Gradle build: setup 2, debug build 10, downloads of the tests 6, tests with another pass of the debug build 2, release build 16, checks and cache 2, which is 38.
- **A refused plugin download.** When a Maven repository refuses a Gradle plugin, Gradle prints the same text as for a plugin that does not exist, so its output cannot tell them apart. `tool/gradle-retry.sh` then asks the repositories that Gradle searched for the plugin: it retries when one has it or answers 429 or 5xx, and never when all of them say that it does not exist.

## Consequences

- Tests of Glance widgets with Robolectric or `glance-testing` may need JUnit 4. That is a decision about the license allowlist, for the owner, before the widget slice adds them.
- The release build does not prove that the shrunk app starts: nothing runs it. A class that R8 removes and only reflection or the manifest names is found on a device. (Amended 2026-12-25: the `integration-android` job now builds it for the emulator and starts it, ADR 0065.)
- Only `main` saves the Gradle cache (ADR 0024), so a pull request that adds a library downloads it in every run until it is merged. When Maven Central refuses it for longer than the retries wait, the job fails and has to be run again, on another runner.
- Dependabot does not track the linters: bump `tool/native-linters.lock` by hand.
