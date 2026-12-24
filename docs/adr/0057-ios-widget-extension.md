# 57. iOS widget extension

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23 (The file the widgets read added 2026-12-24)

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

The database is encrypted, but **the group container is not**: a file there has only the protection of iOS, which by default ends at the first unlock after a restart. A widget has to be drawn while the phone is locked, so stricter protection may not be possible. **iOS also backs the container up by default**, to iCloud and to a computer, so what is written there leaves the device unless it is excluded. The channel of `BackupExclusion` also refuses it, as any path outside Application Support (ADR 0012).

Before anything is written there:

1. it is excluded from backups when it is created and at every start, and a failure stops the write, as in ADR 0012;
2. the UC-14 wipe deletes it, and the wipe that a start finishes does too;
3. it holds the least a widget needs, no substance name while names are hidden, and never the database or its key.

Shared `UserDefaults` are a file in the same container, which the system rewrites when it wants, so the exclusion of that file may not last. That is why the widget does not use `home_widget`, which stores its data there, but a file of the app's own in an excluded directory. With no widget installed there is no file at all: the slice that adds the data also deletes it when the last widget is removed.

The first two are met by the store below. The third is for the code that will write.

## The file the widgets read

`SurfaceStore` (`ios/Runner/SurfaceStore.swift`, `lib/features/surfaces/data/surface_store.dart`) writes, protects and deletes one file, over the channel `io.github.zadrya.app/surfaces`. **Nothing in the app calls the write yet, on purpose**: the slice that decides when to write must first meet the conditions of ADR 0053, above all that a widget is installed. The start and the wipe already call the rest, so no version of the app can write the file without knowing how to delete it.

- **Where.** `surfaces/content.json` in the container of the app group. The directory exists only while there is a file. The Dart side never learns the path.
- **Backups.** The directory is excluded, and the flag read back, before every write. `SurfaceStore` gives `BackupExclusion` the container as its base; the channel that Dart calls keeps Application Support as its only one. Every start excludes the directory again if it exists, and deletes it if it cannot. **The start fails closed**, at the step of the backup exclusion and with a retry: when the delete fails too, and also when nobody can say, because the channel gives no usable answer (`unavailable`) or none in 10 seconds, although there may be no file at all. An unprotected file in a backup cannot be taken back; a start can be tried again. "No container" is a clear answer and stops nothing, since a build without the app group has to start.
- **Protection.** `completeUntilFirstUserAuthentication`, set on the file and not left to the default. It is the strictest that works: with `complete`, and with `completeUnlessOpen`, the file cannot be opened while the phone is locked, and WidgetKit asks for a new drawing then too, so the widget would go empty on the Lock Screen. The price: from the first unlock after a restart on, the content can be read from a locked phone by whoever gets past iOS. That is why the file holds so little. Before that unlock the widget has nothing to show.
- **Replacing it.** A file of a fixed name next to it, then `rename`. One that a killed app left is replaced by the next write and deleted with the directory.
- **A write that fails leaves no file**, not even the one before it: that one may hold a name that has been hidden since. Only `deleteFailed` and `unavailable` say that something may be left.
- **Reading** (`ios/Shared/`, compiled into both targets). The extension reads it as strictly as Dart, over the same vectors (ADR 0053), with a small parser of its own, since `JSONSerialization` accepts a repeated key and `1.0`. A missing, damaged or unreadable file, or one of another version, is nothing to show.
- **Is a widget installed?** `installed`, `none` or `unknown`, from `getCurrentConfigurations`. An error, or no answer in 10 seconds, is `unknown`. Whoever writes must not take it for `installed`, nor delete as if it were `none` without deciding so. Any widget of the app counts, the placeholder too.
- **Drawing again.** WidgetKit is asked to after every write and every delete, also a delete that found nothing: the app may have been killed between the two.
- **Errors** are a code. No text of the system and nothing of the content leaves the handler, and nothing is logged.

It uses no `UserDefaults`, no file dates and no other API for which Apple requires a declared reason, and no new entitlement, privacy key or library.

### In the wipe

The files step of ADR 0043 deletes the directory first, once the key is gone. While the file may still be there the wipe is unfinished: a failure, or no answer in 10 seconds, stops no other deletion, keeps the marker, and the next start repeats the step.

**A container that does not resolve is no failure.** iOS gives nil when the build does not have the entitlement, not for a passing reason, so trying again at every start would lock the user out for ever. Such a build cannot have written the file, since the write needs the same container, and its extension cannot read it either. What it cannot rule out is a file from an earlier build that did have the entitlement. Nothing the app can do reaches that one; iOS deletes the container when the last app of the group is removed.

What the system has already drawn is not a file of the app: a widget can show the old content for a moment, until the system draws it again.

On Android the step does nothing: there is no widget yet.

## Whether the container resolves in CI

`AppGroupTests` asks for the container and **its result is the answer**: it fails when the container does not resolve, and is not skipped. It also asks for a group that no entitlement names, which tells whether the simulator checks entitlements at all. `tool/ios-native-test.sh` shows what it found; for that the Swift tests run in one simulator instead of parallel clones, whose output xcodebuild leaves out.

**In an unsigned build it does not resolve** (run 51343151213, 2026-12-23): both groups gave nil, and the simulator logged "client is not entitled". With `CODE_SIGNING_ALLOWED=NO`, Xcode's build system (published as swift-build) stops before it handles entitlements, also those it puts in a simulator binary.

**So the Swift tests are signed ad hoc**, with the identity `-`, in `tool/ios-native-test.sh` only. That needs no Apple account, certificate, team or profile. The simulator build and the release build of CI stay unsigned. The alternative was to give the code that shares data its directory from outside: tests would then never touch the real container.

**In the signed tests it resolves** (run 51375328417, attempt 4, 2026-12-23): the app's group gave a directory that exists, and the group that no entitlement names still gave nil. So a pass does say that the app has its entitlement.

## Consequences

- The placeholder is in the widget gallery of every build until the real widget replaces it. It must not ship in a release (docs/manual-checks.md).
- Later Swift files of the extension are added to the project file by hand, as the project has no synchronized folders. One in `ios/Shared/` is added to both targets.
- The Swift tests read their vectors from the checkout, so `tool/ios-needed.sh` runs the iOS job when that file changes.
- The integration test of iOS runs unsigned, so the start and the wipe run there without a container. The Swift tests are signed, and write, read and delete in the real one.
- Publishing needs the App Group and a second bundle identifier registered in the Apple Developer account, which does not exist yet. A build for a device cannot be signed before that.
- No CI run proves that a signed app on a device resolves the container, nor the protection of the file: a simulator may not apply it.
