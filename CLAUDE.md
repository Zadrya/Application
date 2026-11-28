# CLAUDE.md

The Zadrya app: a harm reduction journal for iOS and Android, built with Flutter. No data ever leaves the device.

`docs/SPEC.md` is the living specification. Any change to it goes through a pull request. Decisions the spec does not cover are recorded as ADRs in `docs/adr/`.

## Commands

- `make setup`: install the git hooks (lefthook), once per clone.
- `make check`: Dart format and analyze, the dependency allowlist, lint, license metadata, script tests, unit and widget tests. Run before every commit.
- `make ci`: `check` plus the coverage gate, the permission and orientation checks (they build the Android debug APK), authorship and commitlint. Run before opening a pull request.
- `make integration-test DEVICE=<id>`: the integration tests on a running emulator or simulator (`fvm flutter devices` lists the ids).
- `make build-android-debug`, `make build-ios-simulator`, `make build-ios-release`: the builds the CI jobs run (iOS only on macOS with Xcode).
- `make goldens`, `make goldens-update`: compare or render the golden images on Linux x64, in Docker when the host is not Linux x64 (see Gotchas).
- `make help` lists every target.

Flutter is pinned in `.fvmrc` and always run through fvm: `fvm flutter ...` and `fvm dart ...`, never a global `flutter`. The Makefile does this by default; CI installs the same version with `tool/install-flutter.sh` and sets `FLUTTER=flutter DART=dart`.

Local tools (Homebrew): `fvm lefthook actionlint yamllint markdownlint-cli2 zizmor reuse shellcheck`, plus Node for commitlint and Android Studio for the Android SDK.

### Running the app locally

There is no Xcode, so locally the app runs only on the Android emulator `Medium_Phone_API_37.0` (arm64):

```sh
~/Library/Android/sdk/emulator/emulator -avd Medium_Phone_API_37.0 &
fvm flutter run -d emulator-5554
make integration-test DEVICE=emulator-5554
```

## Rules

- **Authorship.** Sklyvan is the only author and committer. Never add `Co-Authored-By`, `Claude-Session:` or "Generated with Claude Code" to commits, pull requests or code. The `commit-msg` hook and the `authorship` CI check reject them.
- **Small commits.** One logical change per commit, conventional commit messages, refactors separate from features.
- **Branches.** `feature/<description>` or `fix/<description>`, one pull request per slice (ideally under 400 lines of diff), rebase merge once CI is green and the `reviewer` agent approves. Never push to `main`.
- **Language.** Everything is in English. Use commas, colons or parentheses instead of the em dash (`make lint` fails on U+2014).
- **Secrets.** Only in environment variables or GitHub Secrets, never in the repository, the chat or logs.
- **Licenses.** Original code carries the SPDX header `GPL-3.0-or-later`. Files without a comment syntax are covered by `REUSE.toml`.
- **Privacy by construction.** The app's only network connection is the optional download of the signed dataset. Dependencies are limited to those in the spec, or equivalents with no telemetry and no networking.

## Agents and skills

Subagents live in `.claude/agents/`: `app-core`, `native-ios`, `native-android`, `data-pipeline`, `ci`, `reviewer`. No pull request is merged before `reviewer` has checked it against the spec and these rules.

## Gotchas

- Layout: `lib/core/` for shared code, `lib/features/<feature>/{presentation,application,domain,data}`. The coverage gate (85 %) covers `lib/**/domain/**` and `lib/**/data/**`, and fails on any such file that no test imports.
- The database key is read and written only through `KeyStore`; tests use `test/core/security/fake_key_store.dart`, which can fail writes, fail reads or return another key after a write (ADR 0009). Keep `AndroidOptions(resetOnError: false)`: the plugin's default wipes every stored value on a decryption error, which would replace the key and orphan the database.
- Database (`lib/core/database/`, ADR 0010): open it only through `openAppDatabase`, which reads the key from `DatabaseKeyManager` (`lib/core/security/`, ADR 0009) and sets it before any other statement. Wrap every write in `AppDatabase.write`. After changing a table, bump `schemaVersion`, add the migration step and run `make generated` (the Drift code) and `make database-schema` (the schema dump, the steps file and the migration test helpers); all of them are committed and `make lint` fails when they are stale. Never edit a dump in `drift_schemas/` that has shipped.
- SQLite in tests is SQLite3MultipleCiphers, not the system SQLite: the `sqlite3` build hook (`hooks.user_defines` in `pubspec.yaml`) downloads the host library (macOS here, Linux in CI) from the sqlite3.dart GitHub release on the first `flutter test` or build, checks its SHA-256 against the list in the package, and caches it in `.dart_tool/hooks_runner/shared/sqlite3/`. No Makefile or CI step is needed, but the first run needs network access. `test/core/database/encrypted_sqlite_test.dart` fails if plain SQLite is ever loaded.
- Dataset (`lib/features/dataset/`, ADR 0011): the bundled dataset and the vendored schemas live in `assets/dataset/`, pinned by SHA-256 in `test/features/dataset/vendored_files_test.dart`; replace the dataset only with `tool/update-bundled-dataset.sh <data-commit> <sha256>`. `productionPinnedKeys` pins the owner's signing key `2026-11` (Zadrya/Data `keys/2026-11.pem`), byte for byte in `test/features/dataset/domain/pinned_keys_test.dart`; a key change or rotation is a reviewed pull request that updates both. The verification order mirrors `release_check.py` of Zadrya/Data: change both together. `JsonSchema` refuses any keyword outside the Data schema keyword list, so a new keyword in Data needs a validator change.
- New direct dependencies must be added to `tool/dependencies.allowed` (spec stack and companions only) and every new transitive package to `tool/transitive-dependencies.allowed`; the check reads `pubspec.lock` and accepts only pub.dev and the Flutter SDK as sources, and rejects `pubspec_overrides.yaml`. New permissions or Info.plist privacy keys to `tool/permissions.allowed`: both are privacy decisions reviewed in the pull request. `android-debug` entries are allowed in the debug manifest only, never in release.
- Generated platform files under `android/` and `ios/` stay as `flutter create` wrote them (apart from identifiers, minimum OS versions, the iOS device family, the orientation, backup exclusion and native platform channels) and are covered by `REUSE.toml`, not by SPDX headers. New native files are original code with an SPDX header, and so is `ios/RunnerTests/RunnerTests.swift`, which replaced the template stub.
- iOS plugins use Swift Package Manager: it is on by default in Flutter 3.50 stable, `Runner.xcodeproj` references `FlutterGeneratedPluginSwiftPackage` (generated under `ios/Flutter/ephemeral/`, ignored), and the `ios-build` job runs no CocoaPods step. That is why there is no Podfile; the iOS 17.0 minimum lives in `IPHONEOS_DEPLOYMENT_TARGET` in `project.pbxproj`. If a plugin ever needs CocoaPods and Flutter generates a Podfile, set `platform :ios, '17.0'` in it.
- When `.fvmrc` changes, add the new version's archives and SHA-256 to `tool/flutter-sdk.lock`, or every CI job fails at "Install Flutter".
- The iOS integration job runs `make integration-test-ios` (`tool/ios-integration-test.sh`): a rebooted simulator, a verbose log and a 12-minute watchdog per attempt. flutter_tools 3.50 launches the app on the simulator without waiting for its own `log stream` to attach, so an early "Dart VM service is listening" line can be missed and the run hangs; the script puts an `xcrun` shim first in PATH that delays `simctl launch` until that stream is running. On a hang it prints the simulator's own evidence (process, `log show`, crash reports) and retries once, on an erased simulator, only when the app did write its VM service address; otherwise the hang is the app's and is never retried. Remove the shim once flutter_tools fixes the race.
- Every user-visible string lives in `lib/l10n/app_en.arb` (the template, each message with an `@key` description) and `lib/l10n/app_es.arb`. `make l10n` (`tool/check-l10n.py`, in `make lint`) fails on a key missing in either file, different placeholders, or a string literal with letters anywhere at the top level of an argument shown to the user: a positional argument of `Text`, `SelectableText` or `Text.rich`, or a named argument such as `label`, `tooltip`, `message`, `title`, `text` or `semanticsLabel` (both branches of a ternary, each part of a concatenation or of adjacent literals, literals inside grouping parentheses, and the value after each `=>` of a switch expression, but not its patterns or `when` guards). Literals inside a call, a collection, a block or an interpolation are not checked. A literal that must stay (a brand name) needs a trailing `// l10n-ignore: <reason>` comment, with a reason, on the line where the literal starts; one comment covers every literal that starts on that line. Import `GlobalMaterialLocalizations` from `material_ui`, not `flutter_localizations` (deprecated there since Flutter 3.47); `ZadryaApp.localizationsDelegates` already lists everything.
- Generated code is committed, and CI never relies on generating it; CI only checks that it is current: `lib/l10n/generated/` (gen-l10n) and every `*.g.dart` anywhere in the repository (build_runner: riverpod_generator, go_router_builder). `make generated` (in `make lint`) reruns gen-l10n and `fvm dart run build_runner build`, and fails when the result differs from the working tree, is untracked, or includes a tracked `*.g.dart` whose `part of` source no longer exists (build_runner never deletes those; see `tool/check-generated-sources.sh`). Run it and commit its output after changing an ARB file, a route or a provider. Generated files are excluded from analysis and from the l10n literal check (ADR 0008).
- Navigation lives in `lib/navigation/`, above `lib/features/` (it composes every feature's screens, and `lib/core/` must not depend on features): typed routes in `routes.dart`, the `routerProvider` in `router.dart`, the tab scaffold in `app_shell.dart`. Each tab is a `StatefulShellRoute` branch with its own navigator. `ZadryaApp` needs a `ProviderScope` above it; widget tests use `test/pump_app.dart`.
- Colors come only from `Theme.of(context).colorScheme` and the `NightPalette` tokens (`lib/core/theme/`), and numbers that change in place (doses, times) use `FigureStyles.of(context)` for tabular figures. A new text and background pair must be added to `test/core/theme/contrast_test.dart` (ADR 0007).
- Inter is bundled in `assets/fonts/inter/` (see its README for the source and hashes); `make font-pins` checks the files against `SHA256SUMS`.
- Golden images are rendered and compared on Linux x64 only, the platform of CI's `test` job: Inter is rasterized differently on macOS (about 5 % of pixels differ), so goldens rendered on a Mac are never committed. On a Mac, `make test` skips the `golden` tag, `make ci` runs `make goldens`, and `make goldens-update` renders them again; both run `tool/goldens.sh`, which needs Docker Desktop running and uses a `linux/amd64` Ubuntu container (pinned by digest) with the Flutter of `.fvmrc`. The first run downloads Flutter into a Docker volume; later runs take about 30 seconds. A plain `fvm flutter test` on a Mac fails the golden tests: add `--exclude-tags golden`. Tests load the bundled Inter in `test/flutter_test_config.dart`, never a system font.
- The CI job names are `lint`, `test` (required checks), `android-build`, `ios-build`, `integration-android` and `integration-ios`.
- There is no local Xcode: iOS builds and tests run only on GitHub macOS runners (see `docs/adr/0003-ios-verified-in-ci-only.md`).
- First launch (`lib/features/onboarding/`, ADR 0013): the app opens only through `FirstLaunchInitializer` (key, backup exclusion, database, bundled dataset, `dataset_state`, onboarding setting), which runs at every start and is resumable after a crash at any step; never create a key when a database exists, never delete the database, and add any new step to the fixture and the crash tests. Widget tests start the app with `pumpApp`, which overrides `initializationPortsProvider` with `FakeInitializationPorts` (onboarded by default).
- Private data goes only in directories passed to `BackupExclusion.ensureExcluded` (`lib/core/platform/backup_exclusion.dart`), called at creation and at every start: iOS backs up Application Support otherwise, and a failure must stop the caller (ADR 0012).
- Actions must be pinned by full commit SHA: the organization enforces it and unpinned workflows do not start.
- The shared scripts in `scripts/` and the base workflows are duplicated in all four Zadrya repositories on purpose, so that each repository can run `make ci` on its own. When you change one, change it in all four. One intentional exception: `.github/workflows/licenses.yml` in Application has an `allow-dependencies-licenses` list of pub packages whose license metadata GitHub gets wrong (ADR 0005). The other three repositories have no pub dependencies, so their copies stay without it; keep the rest of the file in sync.
- The `authorship` and `commitlint` checks run the scripts from the pull request head, so a pull request that edits `scripts/check-*.sh`, the `Makefile` or those workflows validates itself: review such diffs with extra care.
- Tool versions are pinned in `scripts/install-ci-tools.sh` and the `Makefile`, and Dependabot does not track them: bump them by hand.
- The Gradle wrapper is pinned by `distributionSha256Sum` in `android/gradle/wrapper/gradle-wrapper.properties`. Every wrapper bump, including a re-committed Dependabot one, updates `distributionUrl` and the sum in the same commit, with the value from `https://services.gradle.org/distributions/gradle-<version>-all.zip.sha256`; a stale sum makes the wrapper refuse the download and the Android build fail.
- Dependency review (license allowlist in `.github/workflows/licenses.yml`) only runs in CI, so `make ci` cannot tell you that a new dependency has a license outside the list.
- Dependabot pull requests fail the `authorship` check by design: re-commit the bump as Sklyvan on a branch and close the Dependabot pull request (see `docs/adr/0002-dependabot-and-authorship.md`).
- Tests and scripts that create a git repository must first clear the variables git exports to hooks (`unset $(git rev-parse --local-env-vars)`): git exports `GIT_INDEX_FILE` to every pre-commit hook, and in a linked worktree or a submodule it also exports `GIT_DIR`, which makes every git command act on the real repository. `scripts/test-hooks-isolation.sh` guards the hook tests against this.
- `make orientation` fails by design when the merged manifest's `targetSdkVersion` reaches 37 (for example after a Flutter upgrade): Android then ignores the tablet opt-out of `docs/adr/0006-device-family-and-orientation.md`, so raising it needs a new ADR first.
- Before every push: `git log --format='%an <%ae>%n%B' origin/main..HEAD`.
