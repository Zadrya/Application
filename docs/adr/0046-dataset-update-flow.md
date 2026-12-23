# 46. Dataset update flow

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

The spec says the app "can download new versions if the user enables it (off by default)" (Substance dataset); "with updates enabled, a check at most once every 7 days when the app opens, never in the background; "Check now" in Settings"; "Download → signature, hash and compatibility check → atomic write → activation on next launch or on confirmation"; ""Restore bundled dataset" always available" (In the app); "Maximum dataset check frequency: every 7 days" (Confirmed defaults); and "Zero network requests except `github.com`, `objects.githubusercontent.com` and `release-assets.githubusercontent.com` for the dataset, and only with updates enabled or "Check now"", verified by an "Integration test with a spied HTTP client" (Non-functional requirements). UC-13 lists the edge cases: no network, invalid signature, incompatible schema, ingestions that reference a renamed or removed substance.

ADR 0011 built the verification, the atomic store, `DatasetRepository` (`loadActive`, `install`, `restoreBundled`) and the download client, and left the wiring to UC-13. It asks UC-13 not to present `DatasetDowngradeException` after an app update as an error, and keeps `last_check_at` without setting it. ADR 0029 set the rules every setting follows when it cannot be read.

The spec does not say how the 7 days are counted when the clock changes, when a check counts as done, how the app words a fallback, or what the settings show. UC-13 was built in two slices: the settings (no network code), then the network ("Check now", the start-up check, the INTERNET permission). This ADR covers both.

## Decision

### Checks are off by default

- One new key in `setting`, `dataset.updates.enabled` (`SettingKey.datasetUpdatesEnabled`), a JSON boolean, `false` by default. An invalid stored value reads as `false`, and so does a value that cannot be read: anything but a stored `true` means no automatic check, so a failure can never turn the network on.
- The settings switch "Automatic update checks" only stores the preference. Its subtitle says that checks happen only while it is on, at most once a week when the app opens, that a check contacts GitHub, which sees the device's IP address and that the data was requested, and that the journal stays on the device. No text of the app says that a check sends nothing: the request itself is information. The "Check now" row and the privacy statement of Settings name GitHub and the IP address too.

### When a check runs

- **"Check now"** always works, whatever the switch says: it is an explicit request by the user, the one network path while the switch is off.
- **The start-up check** runs only when the switch reads a stored `true` and `isCheckDue(lastCheckAt, now)` holds (`lib/features/dataset/domain/update_schedule.dart`). It runs in the foreground, after the launch is ready, without delaying the tabs; it is never scheduled in the background.
- **Turning the switch off** ends a start-up check at once, whether it runs or still reads the settings: it is cancelled before the choice is stored, so no request can follow the moment the switch shows off. One that already verifies its download finishes, as with Cancel: it sends nothing more, and what it installs still waits for a confirmation or the next start. A switch turned off in any other way, or that can no longer be read, cancels it too. A "Check now" goes on: the user asked for it.
- **Due** means never checked, or 7 days or more since the last check, measured between instants (UTC), so a change of zone or of daylight saving time does not move it. A `lastCheckAt` later than now (the clock was set back, or was wrong when the check was recorded) counts as due: treating it as "not yet" could stop the checks until the clock caught up, possibly for years. The next check then records a sane time.
- `last_check_at` is written just before a check sends its first request, whatever the outcome; when it cannot be written, nothing is sent. The write takes its turn with an install, a restore or "Use now", each of which writes the whole row: a check asked for while one of them runs waits for it, and its time is never overwritten with the earlier one. A server that keeps failing therefore causes at most one attempt a week, not one at every start; "Check now" is there for a retry.
- **Applying.** A verified download is installed with `install` (atomic write, then `dataset_state`) and becomes active when the user confirms it in a prompt, or at the next start, through `loadActive`. Nothing changes the dataset of a screen while it is open without that confirmation.
- **Tests against traffic.** `test/features/dataset/presentation/network_privacy_test.dart` puts a spied HTTP client in place of the only one the app can build, starts the app and opens the settings with the switch off (absent, `false`, and an invalid value) and asserts zero requests and that no client was built; then the same with the switch on and a check that is not due. The test also records every `dart:io` `HttpClient` that Dart code creates meanwhile. It covers those two steps, not every screen, and sees neither raw sockets nor native code. Two guards read the source instead, for lists of known names, each tested on samples. They skip only comments that start a line, and none in a file where that is doubtful, so a doubt gives a false alarm:
  - `test/features/dataset/data/dataset_http_client_test.dart` reads `lib/`: clients, sockets, images that download, and the app's own `createDatasetHttpClient` (a bare client: the host allowlist is in `DatasetDownloadClient`, which wraps it) and `datasetDownloadClientFactoryProvider` (which could download outside `DatasetUpdate`), and the ways out of Dart: `dart:ffi`, other processes and the web views of `url_launcher`. Only the four files listed in the test may name any of them, each only its own names.
  - `test/features/dataset/data/native_network_test.dart` reads the hand-written Kotlin, Java, Swift, Objective-C and C sources, the build files and the entitlements in `android/` and `ios/`: no file may name a native network API, start another program, load a library file or register for remote push (a Live Activity is updated locally, with `pushType: nil`). The same test fails on a library or build plugin added there and not through `pubspec.yaml`: a Gradle `dependencies` block, a plugin, an included build or a moved module outside Flutter's template, a Swift package, a pod, any framework or library file in the Xcode project, a path or project folder there that leads elsewhere (absolute, or with a `..` folder), and `OTHER_LDFLAGS` or a framework or library search path there or in an `.xcconfig` file. A Gradle build that changes how a library is resolved, adds a repository (Maven, Ivy, the local one or a folder), configures one of the template's or takes a directory from elsewhere fails too. It also fails on any compiled library in the two folders. What was reviewed is allowed by its exact name, with the reason: in `allowedXcodeLibraries` a system framework, only at its path in the SDK, and in `allowedGradleLibraries` a library (`group:name`) or a plugin id, only when it is written as a literal. The rest of a `dependencies` block still fails.

  The guards do not see a name missing from their lists, a name built at run time, a compiled library with an unusual extension, code or a library that a build takes from outside `android/` and `ios/` in a form not listed, nor the code inside plugins and other dependencies. `make dependencies` reads only `pubspec.lock`, so it makes a new pub package visible for review (ADR 0005); the native test does so for a library added in Gradle or Xcode. Neither reads what a package pulls in through its own native build.
- **Permissions.** INTERNET is in the main Android manifest and in `tool/permissions.allowed` as an `android` entry; iOS needs nothing.

### Check now

One check, the same for "Check now" and the start-up check, one at a time (`DatasetUpdater`):

1. It reads the tag of the latest release. A release that is not newer than the installed dataset, or than the bundled one, ends the check after this one request.
2. It downloads `manifest.json` alone. The manifest is not signed, so it may only refuse early (`precheckManifest`: its schema, the version of its tag, the schema version, the minimum app version) and spare a download this app could not use.
3. It downloads the dataset and its signature, then `install` verifies the three files in full and writes them.

- **The request says as little as it can**: no query in any URL the app builds, no cookie, and the fixed User-Agent `Zadrya` instead of dart:io's default, which names the Dart version. GitHub redirects each download once, to an address on its asset host that it signs itself, with a query of its own (an expiry, the file name); the app follows it as given.
- **Cancel** stops a check until the verification starts; from there it is short and local, and it finishes.
- **A new dataset** found by "Check now" opens a dialog, "Use now" or "Later" (dismissing it means "Later"). When the user has left Settings meanwhile, and always for the start-up check, a snack bar with "Use now" says it instead: a dialog would interrupt something else, such as logging an ingestion.
- **"Use now"** runs `loadActive`, which verifies the stored files again, and the screens re-read the catalog. If it sets the download aside, the app says that the bundled dataset is in use, and the fallback notice says why.
- **"Later"** leaves the dataset in use as it is. `install` has already written the new version to `dataset_state`, so until the next start the section shows the version and source of the dataset in use, not the row's, leaves out "In use since" (no longer recorded) and adds that the new version is ready, with "Use now".
- **One operation at a time.** `install`, `loadActive` and `restoreBundled` run one after another, in the order they were asked for, and each puts its result in memory before the next one starts. The dataset in use, the row and what the app says therefore always agree, and the last one decides. "Use now" is off while a check runs, which may be replacing that very dataset; in a snack bar it says to wait.
- **The row decides.** Deleting the releases the row no longer names comes after its commit and is best effort: a file that cannot be deleted is not a failure of the install or the restore, and every start tries again.
- **A restore stops a running check first** and waits for it, so a download that was being verified can never replace the bundled dataset the user just asked for. No check starts until the restore has ended.
- **The wipe of all data (UC-14) stops all of it.** `DatasetUpdate.stop()` is registered with `WorkInFlight` (ADR 0043). It cancels a running check and completes once no check, "Use now" or restore writes the dataset's files or its row, those asked for while it waits included; a download that is already being verified is installed first, and then wiped. Until the wipe is over, a check does not start, and a "Use now" or a restore is refused.

### Outcomes

- Every failure is an outcome in words, with an icon, under "Check now", and says that nothing changed: GitHub could not be reached or answered with an error (any status of 400 or more, also on the first request); the download could not be verified (signature, hash, schema, or files that disagree; with the warning icon of the fallback notice); the data needs a newer version of the app; a file is larger than its cap; GitHub answered in a way the app never accepts (another host, a page instead of a redirect, a tag that is not a dataset release); or the device could not record or store it. The texts say that the data was not used, never that nothing was downloaded: part of it may have been.
- Without a newer release the app says "No newer substance data was found", not "up to date": it only knows what the latest release is.
- The start-up check tells only a new dataset. Its failures are silent: the user did not ask for anything at that moment, and Settings shows when the last check was.
- An ingestion whose substance a new dataset renamed or removed keeps the name and dose the journal stored. What the dataset gave (durations, tolerance, interactions) becomes "no data", never "safe" or zero; nothing in the journal is rewritten.

### The "Substance data" section of Settings

- It shows the active dataset's version, its source ("Bundled with the app" or "Downloaded"), the date it became active (`installed_at`) and the last check (date and time, or "Never"), from the `dataset_state` row (after "Later", see Check now). Dates are in the device's zone, numbers in tabular figures. A source the app does not know, or a missing row, is shown as "Unknown", never as one of the two.
- A row that cannot be read says so in words (ADR 0029); the details are not shown, and the restore action still works.
- **"Restore bundled dataset"** is always offered, also when the bundled dataset is already active and when the row cannot be read: it is the recovery path. It asks for confirmation, calls `restoreBundled`, and refreshes the active dataset and the section. A failure shows a message.
- **Fallback notice.** When this start set the downloaded dataset aside (`ActiveDataset.fallbackReason`), the section says so with the reason in plain words (`fallbackNoticeOf`, `lib/features/dataset/domain/dataset_fallback.dart`), with an icon and text, never color alone:
  - `DatasetDowngradeException` at start can only mean that the bundled dataset is newer than the download (only the bundled version is compared at start), so it is said as normal news with an information icon: the app update came with newer substance data, which is now in use. No warning wording.
  - Every other refusal is said with a warning icon as one of four reasons: the downloaded files are missing; they could not be verified (signature, hash or pinned keys); this version of the app cannot read them (schema major or minor, minimum app version); or they could not be read (anything else). Each adds that the bundled dataset is in use and that nothing in the journal changed.
  - The notice is held in memory for the current start only and disappears after a successful restore.

### Wiring

- `PlatformInitializationPorts` exposes the `DatasetRepository` it used at start, so the settings use the same instance and the same database.
- `activeDatasetProvider` gives the screens the dataset in use (`chosenDatasetProvider`): the one `loadActive` chose at this start, until "Use now" or a restore replaces it. Only before the launch is ready does it read the bundled dataset from the assets (ADR 0025).

## Consequences

- `dataset.updates.enabled` joins the settings keys: export (UC-11), import (UC-12) and wipe (UC-14) must include it like the others, except that no import changes the device's choice (ADR 0041, Replace). The export schema lists it in `settings` as a boolean. ADR 0040 makes a new setting a new `formatVersion`, but no export format has shipped in any release yet, so formatVersion 1 is extended in place instead of bumped.
- `isCheckDue` and `fallbackNoticeOf` have reference cases in `test/fixtures/dataset/`. A new `DatasetRejectedException` subtype does not compile until `fallbackNoticeOf` maps it.
- The release app declares INTERNET from now on, so the system no longer keeps it offline while the updates are off. The tests above check the start, the settings and the app's own sources for known network names; they do not prove that a dependency never connects.
- GitHub sees the IP address of every device that checks. The privacy policy and the store listings must say so.
- The fallback notice is only seen in Settings; the start shows no message for it.
