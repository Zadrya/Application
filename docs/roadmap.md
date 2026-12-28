# Where the project stands and what is next

Read this after [CLAUDE.md](../CLAUDE.md) when you start working on Zadrya, and update it in the pull request that changes something here. What the app must do is in the [specification](SPEC.md), and why it is built this way is in the [decision records](adr/).

## Status

- **Version 0.1.0 is published** (2026-12-28, tag `v0.1.0`): a signed Android file on [GitHub Releases](https://github.com/Zadrya/Application/releases), offered by [the website](https://zadrya.github.io/) (repository `Zadrya/zadrya.github.io`, with its own `CLAUDE.md`). The steps for a version are in [Releasing the Android app](releasing-android.md).
- **iOS** is built and tested in CI on a simulator only (ADR 0003). Nobody has it on a phone yet.
- **The stores** come later.

## Before certain steps

- **Before the next dataset release:** a dataset that changes the dose unit of a substance would change what the custom units of that substance mean in a new log. Zadrya/Data must refuse such a change, or the schema must store the base unit of a custom unit (ADR 0027, "A changed base unit").
- **Before a version that changes what the app stores or sends, or its permissions:** update the privacy policy on the website first.
- **Dependabot pull requests** cannot be merged as they are: commit the update again as described in ADR 0002. #180 (five Flutter packages, opened on 2026-12-28) fails the `test` job, so find out why first; #179 is a small Android library.

## Decided by the owner

Do not reopen these without the owner:

- Planned doses do not appear in the calendar.
- Not in 0.1.0, and not planned: moving a saved dose to another experience, substance descriptions in Spanish, choosing a time zone by hand.
- The colors of the substances are grouped by class. That some look alike with color blindness is accepted (ADR 0066).
- The file is shared outside the stores first.

## Known gaps

Small, and none of them planned:

- The search in the logging form can leave out a substance of your own with a similar name when the catalog has a better match.
- Two planned doses are not checked against each other: the interaction check only counts doses that were taken (ADR 0019).
- The logging form offers only the five most recent experiences to add a dose to.
- Stats shows "Unknown substance" for a substance that is neither in the dataset nor one of your own (ADR 0033).
- The Spanish title of the interaction checker is cut off at the width of a common phone.
- `lib/core/widgets/placeholder_screen.dart` is not used by any screen.
- `tool/android-integration-test.sh` has no time limit for one attempt, unlike the iOS script. On 2026-12-28 the test tool hung after its retry, before any test ran, until the job reached its limit; a rerun passed.

## For the stores

"Publishing and compliance" in the [specification](SPEC.md) has the decisions. Still open:

- The accounts: Apple Developer Program and Google Play Console, and for Google a closed test with 12 testers for 14 days.
- A search for the name "Zadrya" in EUIPO TMview.
- Play App Signing must get the key of the published file, or who has the app from the website cannot update from the store (ADR 0065).
- The store texts, the screenshots and the notes for the Apple review. The privacy policy and the support page are on the website.
- Google's developer verification: read its state again before each version ([Releasing the Android app](releasing-android.md)).
