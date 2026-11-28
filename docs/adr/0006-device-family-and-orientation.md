# 6. Device family and orientation

- Status: proposed, the owner decides the tablet behaviour at the Phase 2 checkpoint
- Date: 2026-11-28

## Context

The spec ("Non-functional requirements", Platforms) asks for phones in portrait, with iPad and tablets in compatibility mode. The Flutter template builds a universal iOS app that rotates freely, and an Android activity with no orientation lock.

## Decision

- iOS: the app is iPhone-only. `TARGETED_DEVICE_FAMILY = 1` in every build configuration of `ios/Runner.xcodeproj`, and `Info.plist` allows only `UIInterfaceOrientationPortrait`, with no `UISupportedInterfaceOrientations~ipad` list. iPadOS runs the app in its iPhone compatibility window.
- Android: `MainActivity` declares `android:screenOrientation="portrait"`.
- `tool/check-orientation.sh` checks all of it in `make ci` and the `android-build` job: every Runner build configuration in `project.pbxproj` resolves to `TARGETED_DEVICE_FAMILY = 1`, `Info.plist` allows portrait only, and every launcher activity in the merged Android manifests is locked to portrait.

## Consequences

- With targetSdk 36, Android 16 and later ignore orientation locks on displays 600dp or wider by default, so on tablets and large foldables the app shows resizable and can rotate. An opt-out still works at targetSdk 36: a `<property android:name="android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY" android:value="true"/>` element on the `<activity>` or the `<application>` in `AndroidManifest.xml` keeps the portrait lock, letterboxed, which is the tablet compatibility mode the spec describes. The constant is `@hide` in the SDK, so it can only be written as that string in the manifest. Its Javadoc says the property is ignored from targetSdk 37, so the opt-out is temporary. The name, the two placements and the targetSdk 37 cutoff were verified against `sources/android-37.0/android/view/WindowManager.java` in the Android SDK. This decision does not use the opt-out; the owner chooses at the checkpoint between the resizable default and the temporary opt-out. Either way the layout must stay usable in a wide window once the app targets SDK 37.
- iPad users get the iPhone layout scaled in the compatibility window, with no iPad-specific layout to maintain.
- Until the owner decides, this ADR stays proposed. If the owner picks the opt-out, the property is added to `MainActivity` and this ADR is updated before it is accepted.
