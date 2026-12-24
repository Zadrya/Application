# 59. App icons

- Status: accepted (the owner chose the design and the alternates, 2026-12-24; the rest was decided under the owner's delegated autonomy)
- Date: 2026-12-24

## Context

The spec asks for an effect curve that acts as a horizon with the sun behind it, on a night background, for the dark, clear and tinted looks of iOS 26 and the monochrome layer of Android, and for two or three alternate icons in Settings. The app still had the icon of the Flutter template.

## Decision

- **Design.** Draft D: a low, wide horizon with a large sun behind it, and a gap between the two. The colors are those of `NightPalette`: `surface1` to `night` for the sky, `surface2` for the hill, `text` for the line and `gold` for the sun.
- **Alternates.** Light, blue and gold, with the same shape. This slice adds only their sources: nothing of them is in the app.
- **Sources.** The SVG files in `design/app-icon/`, one for each look. `make icons` (`tool/render-icons.py`) writes the PNGs of iOS and the vector drawables of Android from them. Nobody edits those by hand, and `make icons-check`, part of `make check` and of the commit hook, fails when one of them is not what its source gives.
- **An own renderer.** The script needs only the Python standard library. It reads the few SVG elements the sources use and refuses any other. A browser or a graphics library would be one more tool to pin, and draws edges differently in each version. The script uses only basic arithmetic and square roots, so the pixels should be the same on every machine. The check compares pixels and not files, as versions of zlib compress differently.
- **iOS.** One image of 1024 pixels for each look, which Xcode scales (iOS 17 is the minimum). The default one has no alpha channel. The dark one has no background, because the system puts its own behind it, and the tinted one is gray, both as Apple asks ("Configuring your app icon using an asset catalog").
- **The clear look has no image of ours.** An asset catalog has no place for one. Apple's Human Interface Guidelines say that the system generates the variants an app does not provide, and that it splits a bitmap icon into foreground and background to apply Liquid Glass, except to thin lines. Control over that needs a layered file from Icon Composer, which runs on a Mac, and there is none (ADR 0003). How the clear look comes out has not been seen.
- **Android.** An adaptive icon with three vector layers. The middle 72 of the 108 dp are the square of the SVG. The sun is inside the safe zone of 66 dp, and the horizon and the hill run past every mask. There are no PNGs, because the minimum is API 26, the first with adaptive icons, and no `roundIcon`, because the mask of the launcher makes that shape.
- **The monochrome icon has a faded hill**, at 30 % opacity. In one solid color the hill and the line merge, and under a round mask the icon looks like the avatar of an account. Faded, the horizon is a line again. Android's guide to adaptive icons says nothing about partial opacity, neither for nor against. The system tints the layer, and the default tint of a `Drawable` (`SRC_IN`) keeps its opacity, but a launcher may do it its own way. One that flattens the opacity shows a solid hill: still the sun over the horizon, with the gap, but closer to that avatar.
- **The small notification icon stays a clock** (ADR 0055). At 24 dp and in one color, the sun over a solid hill reads as the head and shoulders of a person, and the sun over the line alone as a hat. A clock says no more about the app than that it has something to do with time.
- **The launch screens have the background of the app's first screen**, `dawn` when the phone is in light mode and `night` in dark, on both systems. The files of the Flutter template were white, on iOS also in dark mode. On Android it is a color resource and never a literal: from Android 12 on the system reads the resource behind `windowBackground`, and shows its own color when there is none. `windowSplashScreenBackground` names the same resource there. On iOS it is a named color of the asset catalog. From Android 12 on the system also shows the icon.

## Alternate icons, for the slice that adds the setting

Settled:

- **iOS**: an icon set for each alternate in the same asset catalog, named in the "Alternate App Icon Sets" build setting, and `setAlternateIconName` to choose one, with `nil` for the main icon. Each needs its own dark and tinted images.
- **Android**: an `activity-alias` of `MainActivity` for each icon, the main one included, of which exactly one is enabled. The launcher intent filter moves from the activity to the aliases.
- **A wipe goes back to the main icon.** The system keeps the choice outside the app's files, so deleting those does not undo it.

Open:

- The step of the wipe that resets the icon, what happens when the system refuses, and how a wipe that was cut short finishes it (ADR 0043).
- Whether the setting is stored or read from the system, so that the two cannot disagree.
- On Android, the order of enabling and disabling, so that a crash never leaves the app without an icon, and what launchers do with an icon already on the home screen.
- The names of the icons in both languages, and the dark, tinted and monochrome images of the alternates.

## Consequences

- No Mac and no device has shown the icons yet. That the asset catalog compiles is seen in the `ios` job, and the rest is in `docs/manual-checks.md`.
- A source can use only what the script reads. A new kind of shape needs a change to the script first.
- The system draws the launch screen before the app can read which theme the user chose. So whoever chose another one than the phone's sees the color change at every start.
