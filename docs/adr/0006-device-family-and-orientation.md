# 6. Device family and orientation

- Status: proposed, the owner decides the tablet behaviour at the Phase 2 checkpoint
- Date: 2026-11-28

## Context

The spec ("Non-functional requirements", Platforms) asks for phones in portrait, with iPad and tablets in compatibility mode. The Flutter template builds a universal iOS app that rotates freely, and an Android activity with no orientation lock.

## Decision

- iOS: the app is iPhone-only. `TARGETED_DEVICE_FAMILY = 1` in every build configuration of `ios/Runner.xcodeproj`, and `Info.plist` allows only `UIInterfaceOrientationPortrait`, with no `UISupportedInterfaceOrientations~ipad` list. iPadOS runs the app in its iPhone compatibility window.
- Android: `MainActivity` declares `android:screenOrientation="portrait"`.
- `tool/check-orientation.sh` checks both on the merged Android manifests and on `Info.plist` in `make ci` and the `android-build` job.

## Consequences

- With targetSdk 36, Android 16 and later ignore orientation locks on displays 600dp or wider by default, so on tablets and large foldables the app shows resizable and can rotate. An opt-out still works at targetSdk 36: the manifest property `android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY` set to true keeps the portrait lock, letterboxed, which is the tablet compatibility mode the spec describes. Android has announced that the opt-out stops working at a later targetSdk, so it is a temporary choice. This decision does not use it; the owner chooses at the checkpoint between the resizable default and the temporary opt-out. Either way the layout must stay usable in a wide window once the opt-out is gone.
- iPad users get the iPhone layout scaled in the compatibility window, with no iPad-specific layout to maintain.
- Until the owner decides, this ADR stays proposed. If the owner picks the opt-out, the property is added to `MainActivity` and this ADR is updated before it is accepted.
