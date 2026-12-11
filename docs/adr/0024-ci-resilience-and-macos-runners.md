# 24. CI resilience to registry limits, flaky tools and scarce macOS runners

- Status: accepted (decided by the owner's approval of the CI speed-up and the review of PR #48)
- Date: 2026-12-11

## Context

On 2026-12-11 CI failed several times for reasons outside the code:

- `android-build` and `integration-android` could not resolve dependencies: repo.maven.apache.org answered "429 Too Many Requests" (runs 48747539382, 48754152862, 48776267071, 48787412177), and Flutter's own retry seconds later met the same limit. setup-java's Gradle cache did restore, but its key covered only the Gradle files, so plugin dependencies (Tink) and the Flutter engine artifacts (`io.flutter:*:1.0.0-<engine hash>`) were never in it, and an exact hit is never saved again. Gradle asks Maven Central even for the engine artifacts, which only Flutter's repository hosts, and a 429 ends the resolution.
- `integration-android` failed before any test with `Failed to load ".../app_test.dart": Failed to start Dart Development Service` (runs 48765050271, 48776115660) and passed on a re-run.
- macOS jobs were cancelled as "not acquired by Runner" after 15 to 18 minutes in the queue. Each run asked for two macOS runners (`ios-build`, `integration-ios`).
- In run 48754152862 the iOS integration step took 32 of its 35 minutes. The first attempt was not a hang: the simulator reset took 5 minutes, flutter spent 12.2 minutes until "Xcode build done" (512.6 s of Xcode build) and was launching the app when the 12-minute watchdog stopped it. The app had just logged its VM service address, so the script took it for a tool hang and retried. The watchdog also counted poll ticks, not time: "720 seconds" was about 800 on the clock. In run 48747545990 (job 149874470209) the hang was real (6 minutes after the build with no connection), and the retry passed.

The spec does not cover CI behaviour, so these are recorded here, choosing what never hides a real failure.

## Decision

- **Gradle.** One Gradle cache (`~/.gradle/caches`, `~/.gradle/wrapper`) keyed by the Gradle files, `pubspec.lock` and the Flutter version, restored from the newest entry otherwise. Only `android-build` saves it, on a push to `main`, after a passing build, when the key is new. Pull requests read it and never write it. Every Gradle run in the Makefile goes through `tool/gradle-retry.sh`, which runs it again after 60 s and then 180 s only when the build failed (`BUILD FAILED`, or flutter's "Gradle task ... failed with exit code"), the output shows a resolution error with a transient cause (429, 500, 502, 503, 504, a timeout, a reset connection, a dropped handshake), and no test runner output appears. A missing dependency, a compile error, a failing test or any other failure keeps its status at once. It wraps builds only, never a command that also runs tests: a download error Gradle recovered from must not retry a failing test into a pass (review of PR #48).
- **Dart Development Service.** `integration-android` runs `make integration-test-android` (`tool/android-integration-test.sh`). It first builds the debug APK through `tool/gradle-retry.sh`, which resolves every dependency the test build needs, then runs the tests without that wrapper, and retries the test run once only when every failure in the output is a test file that could not load because the Development Service did not start. A failing test, any other load error, or the same failure on the retry fails the job.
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

  The job limit takes the integration step at its own limit but the other steps at about their slowest seen times, not at their limits (the step limits alone add up to 3 + 10 + 20 + 50 + 10 + 2 = 95). If several steps ran to their limits in one run, the job timeout would cut the release build, the last step: the job then fails and never passes, so the limit fails closed.

  `integration-android` keeps its 45 minutes. Worst case after the review of PR #48: setup and caches (seen 1.5, allow 2), the emulator (seen 1.3, allow 2), the debug build through `tool/gradle-retry.sh` (seen 1.8 with the NDK install, allow 2 per attempt: 3 x 2 + 4 of waiting = 10), the test run (allow 2, its build reuses the debug build's dependencies) twice with the Dart Development Service retry and its 10 s pause (4.2), and the post steps (allow 1): about 20, within 45. `android-build` keeps its 30: setup 2, the debug build 10 as above, the release manifest (allow 1 per attempt: 3 x 1 + 4 = 7) and the checks and cache save 2: 21.

## Consequences

- A Maven rate limit costs at most four minutes of waiting instead of a failed job, and a stable cache makes most runs download nothing. A real build failure still fails on the first attempt.
- Each run asks for at most one macOS runner, and none for pull requests that change only documentation, Android or unit tests. Such a pull request shows the `ios` job as skipped: it is not a required check, and if it ever becomes one, GitHub counts a skipped job as passing, so the path list must stay conservative.
- A pull request's iOS result takes longer: the steps that ran in parallel now run in sequence (about 25 minutes instead of about 15). A cancelled macOS job re-runs both halves.
- A genuine hang now costs 16 minutes per attempt instead of 12.
- One Dart Development Service retry could hide an intermittent startup crash: an app that sometimes dies before flutter connects can produce the same "Failed to start Dart Development Service", and a retry that passes would turn that run green. The retry prints "flutter could not start the Dart Development Service before any test ran: retrying once"; if that line shows up in more than an occasional run, investigate it as an app failure instead of accepting the retry.
- The test build of `integration-android` has no download retry of its own. If it ever needs a dependency the debug build did not resolve and Maven refuses it, the job fails (closed) instead of retrying.
- Gradle could stop asking Maven Central for `io.flutter` artifacts with an `exclusiveContent` filter in the Gradle repository configuration, but the Gradle files stay as `flutter create` wrote them; this is left to the `native-android` owner if the limits come back.
