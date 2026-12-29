# 69. The Android release runs on GitHub, after the owner approves it

- Status: accepted (the owner asked for it on 2026-12-29)
- Date: 2026-12-29

## Context

Until now only the computer of the owner could sign the app (ADR 0065): build, tag and publish were commands in a terminal. The owner wants to release with one click on GitHub.

The key is what makes a phone accept an update. Whoever can sign can replace the app that holds the journals. So the question is not only how GitHub can sign, but what else could then reach the key.

## Decision

`.github/workflows/release.yml` starts when `version` in `pubspec.yaml` is raised on `main`, and stops at once when that version has a tag. It has the shape of the release of the dataset (Zadrya/Data, ADR 6):

1. **`build`** makes the unsigned build with `tool/release-apk.sh build`. It has no secret. It uses no cache, so nothing that another run left there gets into the file.
2. **`checks`** waits until `lint`, `test`, `android-build` and `integration-android` passed on the commit (`tool/wait-for-ci.sh`), and shows the owner what will be published. `ios` is not waited for: it says nothing about this file, and often finds no runner.
3. **`sign`** waits for the approval of the owner. It is the only job of the environment `android-release`, whose two secrets are the keystore and its password. It runs `tool/release-apk.sh sign`: no Gradle, no Flutter and no package, so no dependency of the app runs next to the key. It checks the build again, and refuses another certificate than that of `tool/release-certificate.sha256`.
4. **`publish`** may write to the repository and cannot read the key. It makes the tag and the release, downloads the file as the website does, and compares it.

The hash of each file goes from job to job, so a file that was changed on the way is refused.

**The approval cannot be left out.** GitHub makes an environment that does not exist by itself, without any rule. So `checks` fails when `android-release` has no reviewer or is open to more than `main`. The secrets are those of the environment, never of the repository, where any workflow could read them: `checks` fails when it can see one.

**A late run cannot bring back an old version.** An approval can come after weeks, and `publish` can be run again alone. So `sign` stops when the workflows on `main` have changed, as GitHub would refuse the release, and `publish` stops when the version has a tag or a higher one exists.

**The way on the owner's Mac stays**, with the same script. It is the only one where the finished file is tried on a phone before anybody gets it.

## Consequences

- Who controls the GitHub account of the owner can publish an update. Before, that took the keystore and its password too.
- **The approval is no proof that a person clicked.** GitHub also takes it through its API, with a token of the owner that has the `repo` scope, and a passkey does not protect that. The `gh` on the owner's computer has such a token, and coding sessions act on GitHub as the owner. Such a program could merge a version, approve it and publish it. The rule in `CLAUDE.md` never to approve for the owner is an instruction, not a barrier. The certificate check does not help here, as the key would be the right one.
- Nothing of this applies until the owner makes the environment and stores the key there. That step is the decision to accept both risks, and docs/releasing-android.md says so before it. Deleting the two secrets takes it back.
- A change to `release.yml`, to `tool/release-apk.sh` or to the pinned actions of the `sign` job can reach the key once the owner approves a run. Review such a change as one of the key itself.
- Between the approval and the publication nobody tries the file on a phone. docs/releasing-android.md says for which changes to use the Mac.
- A secret cannot be read again. The backup of the key stays the task of the owner (ADR 0065).
- The pull request that raises the version is now the start of a release, not only its preparation.
