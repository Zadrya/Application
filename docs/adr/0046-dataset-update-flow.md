# 46. Dataset update flow

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

The spec says the app "can download new versions if the user enables it (off by default)" (Substance dataset); "with updates enabled, a check at most once every 7 days when the app opens, never in the background; "Check now" in Settings"; "Download → signature, hash and compatibility check → atomic write → activation on next launch or on confirmation"; ""Restore bundled dataset" always available" (In the app); "Maximum dataset check frequency: every 7 days" (Confirmed defaults); and "Zero network requests except `github.com`, `objects.githubusercontent.com` and `release-assets.githubusercontent.com` for the dataset, and only with updates enabled or "Check now"", verified by an "Integration test with a spied HTTP client" (Non-functional requirements). UC-13 lists the edge cases: no network, invalid signature, incompatible schema, ingestions that reference a renamed or removed substance.

ADR 0011 built the verification, the atomic store, `DatasetRepository` (`loadActive`, `install`, `restoreBundled`) and the download client, and left the wiring to UC-13. It asks UC-13 not to present `DatasetDowngradeException` after an app update as an error, and keeps `last_check_at` without setting it. ADR 0029 set the rules every setting follows when it cannot be read.

The spec does not say how the 7 days are counted when the clock changes, when a check counts as done, how the app words a fallback, or what the settings show. UC-13 is built in two slices: the settings (this one, no network code) and then the network ("Check now", the start-up check, the INTERNET permission).

## Decision

### Checks are off by default

- One new key in `setting`, `dataset.updates.enabled` (`SettingKey.datasetUpdatesEnabled`), a JSON boolean, `false` by default. An invalid stored value reads as `false`, and so does a value that cannot be read: anything but a stored `true` means no automatic check, so a failure can never turn the network on.
- The settings switch "Automatic update checks" only stores the preference. Its subtitle says that checks happen only while it is on, at most once a week when the app opens, and that they send nothing about the user.

### When a check runs (the network slice)

- **"Check now"** always works once it exists, whatever the switch says: it is an explicit request by the user, the one network path while the switch is off.
- **The start-up check** runs only when the switch reads a stored `true` and `isCheckDue(lastCheckAt, now)` holds (`lib/features/dataset/domain/update_schedule.dart`). It runs in the foreground, after the launch is ready, without delaying the tabs; it is never scheduled in the background.
- **Due** means never checked, or 7 days or more since the last check, measured between instants (UTC), so a change of zone or of daylight saving time does not move it. A `lastCheckAt` later than now (the clock was set back, or was wrong when the check was recorded) counts as due: treating it as "not yet" could stop the checks until the clock caught up, possibly for years. The next check then records a sane time.
- `last_check_at` is written when a check sends its first request, whatever the outcome. A server that keeps failing therefore causes at most one attempt a week, not one at every start; "Check now" is there for a retry.
- **Applying.** A verified download is installed with `install` (atomic write, then `dataset_state`) and becomes active when the user confirms it in a prompt, or at the next start, through `loadActive`. Nothing changes the dataset of a screen while it is open without that confirmation.
- **Proof of no traffic.** The network slice adds a test with a spied HTTP client, the only client the app can build, that starts the app and opens the settings with the switch off (absent, `false`, and an invalid value) and asserts zero requests; then the same with the switch on and a check that is not due. The INTERNET permission is added in that slice, with the pinned list.

### The "Substance data" section of Settings (this slice)

- It shows the active dataset's version, its source ("Bundled with the app" or "Downloaded"), the date it became active (`installed_at`) and the last check (date and time, or "Never"), from the `dataset_state` row. Dates are in the device's zone, numbers in tabular figures. A source the app does not know, or a missing row, is shown as "Unknown", never as one of the two.
- A row that cannot be read says so in words (ADR 0029); the details are not shown, and the restore action still works.
- **"Restore bundled dataset"** is always offered, also when the bundled dataset is already active and when the row cannot be read: it is the recovery path. It asks for confirmation, calls `restoreBundled`, and refreshes the active dataset and the section. A failure shows a message.
- **Fallback notice.** When this start set the downloaded dataset aside (`ActiveDataset.fallbackReason`), the section says so with the reason in plain words (`fallbackNoticeOf`, `lib/features/dataset/domain/dataset_fallback.dart`), with an icon and text, never color alone:
  - `DatasetDowngradeException` at start can only mean that the bundled dataset is newer than the download (only the bundled version is compared at start), so it is said as normal news with an information icon: the app update came with newer substance data, which is now in use. No warning wording.
  - Every other refusal is said with a warning icon as one of four reasons: the downloaded files are missing; they could not be verified (signature, hash or pinned keys); this version of the app cannot read them (schema major or minor, minimum app version); or they could not be read (anything else). Each adds that the bundled dataset is in use and that nothing in the journal changed.
  - The notice is held in memory for the current start only and disappears after a successful restore.

### Wiring

- `PlatformInitializationPorts` exposes the `DatasetRepository` it used at start, so the settings use the same instance and the same database.
- `activeDatasetProvider` still reads the bundled dataset from the assets (ADR 0025): until the network slice installs a download, the bundled dataset is the only one that can be active, and the row says so. The network slice switches it to the dataset `loadActive` chose. The restore action already invalidates it, so the screens re-read the catalog.

## Consequences

- `dataset.updates.enabled` joins the settings keys: export (UC-11), import (UC-12) and wipe (UC-14) must include it like the others. The export schema lists it in `settings` as a boolean. ADR 0040 makes a new setting a new `formatVersion`, but no export format has shipped in any release yet, so formatVersion 1 is extended in place instead of bumped.
- `isCheckDue` and `fallbackNoticeOf` have reference cases in `test/fixtures/dataset/`. A new `DatasetRejectedException` subtype does not compile until `fallbackNoticeOf` maps it.
- No network code, no permission and no request exists after this slice; the network slice adds "Check now", the start-up check, the confirmation prompt, the spied client test and the switch of `activeDatasetProvider`, and must follow this ADR.
- The fallback notice is only seen in Settings. A start-up message for a fallback, if wanted, comes with the network slice.
