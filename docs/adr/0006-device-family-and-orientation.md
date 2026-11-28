# 6. Device family and orientation

- Status: accepted, tablet behaviour to be confirmed by the owner at the Phase 2 checkpoint
- Date: 2026-11-28

## Context

The spec ("Non-functional requirements", Platforms) asks for phones in portrait, with iPad and tablets in compatibility mode. The Flutter template builds a universal iOS app that rotates freely, and an Android activity with no orientation lock.

## Decision

- iOS: the app is iPhone-only. `TARGETED_DEVICE_FAMILY = 1` in every build configuration of `ios/Runner.xcodeproj`, and `Info.plist` allows only `UIInterfaceOrientationPortrait`, with no `UISupportedInterfaceOrientations~ipad` list. iPadOS runs the app in its iPhone compatibility window.
- Android: `MainActivity` declares `android:screenOrientation="portrait"`.
- `tool/check-orientation.sh` checks both on the merged Android manifests and on `Info.plist` in `make ci` and the `android-build` job.

## Consequences

- With targetSdk 36, Android 16 and later ignore orientation locks on displays 600dp or wider. On tablets and large foldables the app shows resizable and can rotate, rather than letterboxed in portrait. The opt-out property is not used, because the platform is removing it. The layout must therefore stay usable in a wide window, even though phones stay in portrait.
- iPad users get the iPhone layout scaled in the compatibility window, with no iPad-specific layout to maintain.
- The owner confirms the tablet behaviour at the Phase 2 checkpoint. A change to it is a new ADR.
