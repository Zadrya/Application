# 24. CI resilience to registry limits, flaky tools and scarce macOS runners

- Status: proposed
- Date: 2026-12-11

## Context

On 2026-12-11 CI failed several times for reasons outside the code:

- `android-build` and `integration-android` could not resolve dependencies: repo.maven.apache.org answered "429 Too Many Requests" (runs 48747539382, 48754152862, 48776267071, 48787412177), and Flutter's own retry seconds later met the same limit. setup-java's Gradle cache did restore, but its key covered only the Gradle files, so plugin dependencies (Tink) and the Flutter engine artifacts (`io.flutter:*:1.0.0-<engine hash>`) were never in it, and an exact hit is never saved again. Gradle asks Maven Central even for the engine artifacts, which only Flutter's repository hosts, and a 429 ends the resolution.
- `integration-android` failed before any test with `Failed to load ".../app_test.dart": Failed to start Dart Development Service` (runs 48765050271, 48776115660) and passed on a re-run.
- macOS jobs were cancelled as "not acquired by Runner" after 15 to 18 minutes in the queue. Each run asked for two macOS runners (`ios-build`, `integration-ios`).
- In run 48754152862 the iOS integration step took 32 of its 35 minutes. The first attempt was not a hang: the simulator reset took 5 minutes, flutter spent 12.2 minutes until "Xcode build done" (512.6 s of Xcode build) and was launching the app when the 12-minute watchdog stopped it. The app had just logged its VM service address, so the script took it for a tool hang and retried. The watchdog also counted poll ticks, not time: "720 seconds" was about 800 on the clock. In run 48747545990 (job 149874470209) the hang was real (6 minutes after the build with no connection), and the retry passed.

The spec does not cover CI behaviour, so these are recorded here, choosing what never hides a real failure.

## Decision

- **Gradle.** One Gradle cache (`~/.gradle/caches`, `~/.gradle/wrapper`) keyed by the Gradle files, `pubspec.lock` and the Flutter version, restored from the newest entry otherwise. Only `android-build` saves it, on a push to `main`, after a passing build, when the key is new. Pull requests read it and never write it. Every Gradle run in the Makefile goes through `tool/gradle-retry.sh`, which runs it again after 60 s and then 180 s only when the output shows both a resolution error and a transient cause (429, 500, 502, 503, 504, a timeout, a reset connection, a dropped handshake). A missing dependency, a compile error or any other failure keeps its status at once.
- **Dart Development Service.** `integration-android` runs `make integration-test-android` (`tool/android-integration-test.sh`), which retries once only when every failure in the output is a test file that could not load because the Development Service did not start. A failing test, any other load error, or the same failure on the retry fails the job.
- **One macOS job.** `ios-build` and `integration-ios` become one job, `ios`: the simulator build, the Swift tests, the integration test (which reuses the simulator build), then the release build. The integration test runs even when the Swift tests fail, so one run still reports both.
- **Skipping macOS on pull requests.** A `changes` job on Ubuntu runs `tool/ios-needed.sh` on the pull request's own changes. The `ios` job is skipped only when every changed path is on its list of paths that cannot reach the iOS app (Markdown outside `assets/`, `ios/`, `lib/` and `integration_test/`; `docs/`, `.claude/`, `android/`, `test/`, `LICENSES/` and some repository metadata). Any other path, a path it does not know, a failure of git or of the `changes` job itself runs the job. Every push to `main` runs it.
- **Watchdog and limits.** The watchdog measures wall-clock time, and each attempt gets 16 minutes (the slowest healthy attempt seen took about 13.4, leaving about 20 % headroom). The step and job limits cover a retry after a full hang:

  | Part | Minutes |
  | --- | --- |
  | Listing the simulators (seen: 1.4) | 2 |
  | Attempt 1: reset (seen: 4.9) and watchdog | 6 + 16 |
  | Stopping it and collecting the evidence (seen: under 0.5) | 1 |
  | Attempt 2: reset with erase and watchdog | 6 + 16 |
  | Stopping it and collecting the evidence | 1 |
  | **Integration step limit** (sum 48) | **50** |

  | Part of the `ios` job | Minutes |
  | --- | --- |
  | Setup, checkout, caches and Flutter (seen: 2) | 3 |
  | Simulator build (seen: 3.6, step limit 10) | 4 |
  | Swift tests (seen: 14.1, step limit 20) | 15 |
  | Integration test (step limit) | 50 |
  | Release build (seen: 3.4, step limit 10) | 4 |
  | Post steps, cache saves (seen: 1.6) | 2 |
  | **Job limit** (sum 78) | **90** |

## Consequences

- A Maven rate limit costs at most four minutes of waiting instead of a failed job, and a stable cache makes most runs download nothing. A real build failure still fails on the first attempt.
- Each run asks for at most one macOS runner, and none for pull requests that change only documentation, Android or unit tests. Such a pull request shows the `ios` job as skipped: it is not a required check, and if it ever becomes one, GitHub counts a skipped job as passing, so the path list must stay conservative.
- A pull request's iOS result takes longer: the steps that ran in parallel now run in sequence (about 25 minutes instead of about 15). A cancelled macOS job re-runs both halves.
- A genuine hang now costs 16 minutes per attempt instead of 12.
- Gradle could stop asking Maven Central for `io.flutter` artifacts with an `exclusiveContent` filter in the Gradle repository configuration, but the Gradle files stay as `flutter create` wrote them; this is left to the `native-android` owner if the limits come back.
