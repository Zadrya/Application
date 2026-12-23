# 57. iOS widget extension

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23

## Context

UC-10 asks for a widget of the active experience and a Live Activity (docs/SPEC.md, "Widgets and Live Activities"). On iOS both live in an app extension, which gets the app's data only through an App Group. There is no local Xcode (ADR 0003), so the extension comes first, alone and empty: what CI says about it decides how the next slices share data.

## Decision

- **Target.** `ZadryaWidgets` is a WidgetKit extension, `io.github.zadrya.app.ZadryaWidgets`, embedded in Runner. It inherits iOS 17.0 and `TARGETED_DEVICE_FAMILY = 1` from the project (ADR 0006), and its version numbers are the app's (`FLUTTER_BUILD_NAME`, `FLUTTER_BUILD_NUMBER`). It uses no Flutter code and no package, and Swift links the system frameworks by itself.
- **Embedding.** "Embed Foundation Extensions" runs before Flutter's "Thin Binary" phase. That phase reads the `Info.plist` of the built app, so an embed phase after it closes a build cycle.
- **Placeholder.** The only widget shows the app's name. It reads no data and asks for no update.
- **App group.** `group.io.github.zadrya.app`, in the entitlements of both targets. No other entitlement: no push, so Live Activities will be updated by the app alone.
- **Permission check.** `make permissions` also reads every file that `INFOPLIST_FILE` and `CODE_SIGN_ENTITLEMENTS` name in the Xcode project, in any target and configuration (`tool/ios_privacy_files.py`). An entitlement is pinned with its value, so a second group fails too. The check also fails on a path it cannot follow (missing, with a variable, outside `ios/`, or set in an `.xcconfig`), on a privacy key or entitlement given by another setting, such as `INFOPLIST_KEY_NSCameraUsageDescription`, and on an entitlements file that no target names. It does not see what a build phase script changes in the built app.
- **How the widget gets its data** (decided by the owner, 2026-12-23): without `home_widget`. The app writes a small file of its own, through its own platform channel, and only while a widget is installed.

## The container and privacy

The database is encrypted, but **the group container is not**: a file there has only the protection of iOS, which by default ends at the first unlock after a restart. A widget has to be drawn while the phone is locked, so stricter protection may not be possible. **iOS also backs the container up by default**, to iCloud and to a computer, so what is written there leaves the device unless it is excluded. The container is also outside what the app guards today: `BackupExclusion` refuses a path outside Application Support (ADR 0012), and the wipe does not know it (ADR 0043).

**Nothing is written there in this slice**, by the app, the extension or a test. Before anything is:

1. it is excluded from backups when it is created and at every start, and a failure stops the write, as in ADR 0012;
2. the UC-14 wipe deletes it, and the wipe that a start finishes does too;
3. it holds the least a widget needs, no substance name while names are hidden, and never the database or its key.

Shared `UserDefaults` are a file in the same container, which the system rewrites when it wants, so the exclusion of that file may not last. That is why the widget does not use `home_widget`, which stores its data there, but a file of the app's own in an excluded directory. With no widget installed there is no file at all: the slice that adds the data also deletes it when the last widget is removed.

## Whether the container resolves in CI

`AppGroupTests` asks for the container and **its result is the answer**: it fails when the container does not resolve, and is not skipped. It also asks for a group that no entitlement names, which tells whether the simulator checks entitlements at all. `tool/ios-native-test.sh` shows what it found; for that the Swift tests run in one simulator instead of parallel clones, whose output xcodebuild leaves out.

**In an unsigned build it does not resolve** (run 51343151213, 2026-12-23): both groups gave nil, and the simulator logged "client is not entitled". With `CODE_SIGNING_ALLOWED=NO`, Xcode's build system (published as swift-build) stops before it handles entitlements, also those it puts in a simulator binary.

**So the Swift tests are signed ad hoc**, with the identity `-`, in `tool/ios-native-test.sh` only. That needs no Apple account, certificate, team or profile. The simulator build and the release build of CI stay unsigned. The alternative was to give the code that shares data its directory from outside: tests would then never touch the real container.

**In the signed tests it resolves** (run 51375328417, attempt 4, 2026-12-23): the app's group gave a directory that exists, and the group that no entitlement names still gave nil. So a pass does say that the app has its entitlement.

## Consequences

- The placeholder is in the widget gallery of every build until the real widget replaces it. It must not ship in a release (docs/manual-checks.md).
- Later Swift files of the extension are added to the project file by hand, as the project has no synchronized folders.
- Publishing needs the App Group and a second bundle identifier registered in the Apple Developer account, which does not exist yet. A build for a device cannot be signed before that.
- No CI run proves that a signed app on a device resolves the container.
