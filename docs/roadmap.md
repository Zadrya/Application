# Where the project stands and what is next

Read this after [CLAUDE.md](../CLAUDE.md) when you start working on Zadrya, and update it in the pull request that changes something here. What the app must do is in the [specification](SPEC.md), and why it is built this way is in the [decision records](adr/).

## Status

- **Version 0.1.0 is published** (2026-12-28, tag `v0.1.0`): a signed Android file on [GitHub Releases](https://github.com/Zadrya/Application/releases), offered by [the website](https://zadrya.github.io/) (repository `Zadrya/zadrya.github.io`, with its own `CLAUDE.md`). The steps for a version are in [Releasing the Android app](releasing-android.md): raising the version on `main` starts the release workflow, which waits for the approval of the owner (ADR 0069). It has not published a version yet, so watch the first run.
- **iOS** is built and tested in CI on a simulator only (ADR 0003). Nobody has it on a phone yet.
- **The stores** come later.

## Before certain steps

- **Before the next dataset release:** a dataset that changes the dose unit of a substance would change what the custom units of that substance mean in a new log. Zadrya/Data must refuse such a change, or the schema must store the base unit of a custom unit (ADR 0027, "A changed base unit").
- **Before a version that changes what the app stores or sends, or its permissions:** update the privacy policy on the website first.
- **Dependabot pull requests** cannot be merged as they are: commit the update again as described in ADR 0002. Open since 2026-12-28: #179, a small Android library, whose tests pass; and #180, five Flutter packages. #180 fails the license pins in `make test-scripts`, as `go_router` and `material_ui` are pinned: read the LICENSE of each new version, then update the pins and ADR 0005. The Flutter tests have not run with these versions yet.

## Decided by the owner

Do not reopen these without the owner:

- Planned doses do not appear in the calendar.
- Postponed, not in 0.1.0: moving a saved dose to another experience, substance descriptions in Spanish, and choosing a time zone by hand (ADR 0027).
- The colors of the substances are grouped by class. That some look alike with color blindness is accepted (ADR 0066).
- The file is shared outside the stores first.

## Known gaps

Small, and none of them planned:

- The search in the logging form can leave out a substance of your own with a similar name when the catalog has a better match.
- Two planned doses are not checked against each other: the interaction check only counts doses that were taken (ADR 0019).
- The logging form offers only the five most recent experiences to add a dose to.
- Stats shows "Unknown substance" for a substance that is neither in the dataset nor one of your own (ADR 0033). UC-13 in the specification keeps its name and marks it "no data".
- The Spanish title of the interaction checker is cut off at the width of a common phone.
- A dose that was stored with a problem can only be deleted, not repaired (ADR 0034).
- A custom unit can be created in Settings only, not in the logging form (ADR 0027).
- The end of oral Desoxypipradrol waits for a correction in Zadrya/Data (ADR 0017).
- `lib/core/widgets/placeholder_screen.dart` is not used by any screen.
- `tool/android-integration-test.sh` has no time limit for one attempt, unlike the iOS script. On 2026-12-28 the test tool hung after its retry, before any test ran, until the job reached its limit; a rerun passed.

## Not measured or checked yet

The [specification](SPEC.md) asks for these, and nothing in the repository shows that they were done:

- **Performance:** a cold start under 1.5 s with 5,000 ingestions, 120 Hz in the timeline, the calendar and the lists, and a search under 50 ms. There is no benchmark.
- **Size:** the target is under 40 MB. The published file has 51 MB, because it holds two architectures (ADR 0065), and CI makes no size report.
- **End-to-end tests:** the specification names Patrol. The tests use `integration_test` of Flutter instead, which does not reach the dialogs of the system.
- **Screen readers:** the steps with TalkBack and VoiceOver in [Manual checks](manual-checks.md) have no recorded result.
- **iOS on a phone:** none of its manual checks was made. One of them, the time ActivityKit takes on the main thread, is a condition for the release.

## For the stores

"Publishing and compliance" in the [specification](SPEC.md) has the decisions. Still open:

- The accounts: Apple Developer Program and Google Play Console, and for Google a closed test with 12 testers for 14 days.
- A search for the name "Zadrya" in EUIPO TMview.
- Play App Signing must get the key of the published file, or who has the app from the website cannot update from the store (ADR 0065).
- For iOS, the App Group and the second bundle identifier in the Apple account: without them no build for a phone can be signed (ADR 0057).
- The "Apple plan B" of the specification, a feature flag for a partial catalog, is not built.
- The store texts, the screenshots and the notes for the Apple review. The privacy policy and the support page are on the website.
- Google's developer verification: read its state again before each version ([Releasing the Android app](releasing-android.md)).

## Old branches

The `backup/*` branches and the `feature/*` and `fix/*` branches from December 2026 hold earlier states of work that is in `main`. There is nothing unfinished in them, and the owner can delete them.
