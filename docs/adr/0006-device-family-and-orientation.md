# 6. Device family and orientation

- Status: accepted (decided on 2026-11-28 by delegation from the owner)
- Date: 2026-11-28

## Context

The spec ("Non-functional requirements", Platforms) asks for phones in portrait, with iPad and tablets in compatibility mode. The Flutter template builds a universal iOS app that rotates freely, and an Android activity with no orientation lock.

## Decision

- iOS: the app is iPhone-only. `TARGETED_DEVICE_FAMILY = 1` in every build configuration of `ios/Runner.xcodeproj`, and `Info.plist` allows only `UIInterfaceOrientationPortrait`, with no `UISupportedInterfaceOrientations~ipad` list. iPadOS runs the app in its iPhone compatibility window.
- Android: `MainActivity` declares `android:screenOrientation="portrait"` and carries `<property android:name="android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY" android:value="true"/>`, so Android tablets and large foldables keep the portrait lock, letterboxed: the tablet compatibility mode the spec describes.
- `tool/check-orientation.sh` checks all of it in `make ci` and the `android-build` job: every Runner build configuration in `project.pbxproj` resolves to `TARGETED_DEVICE_FAMILY = 1`, `Info.plist` allows portrait only, and every launcher activity in the merged Android manifests is locked to portrait and resolves the restricted resizability property to `true` (from the activity, or else the `<application>`; for an alias, from its target activity). It also fails when a merged manifest's `targetSdkVersion` is 37 or higher, not a number, or missing.

## Consequences

- With targetSdk 36, Android 16 and later ignore orientation locks on displays 600dp or wider by default, so without the property the app would show resizable and rotate on tablets and large foldables. The property opts out of that at targetSdk 36. The constant is `@hide` in the SDK, so it can only be written as that string in the manifest. The name, the two placements and the targetSdk 37 cutoff were verified against `sources/android-37.0/android/view/WindowManager.java` in the Android SDK.
- The opt-out is temporary: Android ignores the property from targetSdk 37. Raising `targetSdk` to 37 or higher therefore needs a new decision that replaces this ADR, and the layout must then be usable in a wide window. `tool/check-orientation.sh` enforces this: it reads `targetSdkVersion` from the merged manifests that the build produces (today 36, from `flutter.targetSdkVersion`), so a Flutter upgrade or a Gradle change that raises it fails CI while this ADR stands.
- iPad users get the iPhone layout scaled in the compatibility window, with no iPad-specific layout to maintain.
