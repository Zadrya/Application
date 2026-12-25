# 59. App icons

- Status: accepted (the owner chose the design and the alternates, 2026-12-24; the rest was decided under the owner's delegated autonomy)
- Date: 2026-12-24

## Context

The spec asks for an effect curve that acts as a horizon with the sun behind it, on a night background, for the dark, clear and tinted looks of iOS 26 and the monochrome layer of Android, and for two or three alternate icons in Settings. The app still had the icon of the Flutter template.

## Decision

- **Design.** Draft D: a low, wide horizon with a large sun behind it, and a gap between the two. The colors are those of `NightPalette`: `surface1` to `night` for the sky, `surface2` for the hill, `text` for the line and `gold` for the sun.
- **Alternates.** Light, blue and gold, with the same shape, chosen in Settings (Choosing an icon).
- **Sources.** The SVG files in `design/app-icon/`, one for each look. `make icons` (`tool/render-icons.py`) writes the PNGs of iOS and the vector drawables of Android from them. Nobody edits those by hand, and `make icons-check`, part of `make check` and of the commit hook, fails when one of them is not what its source gives.
- **An own renderer.** The script needs only the Python standard library. It reads the few SVG elements the sources use and refuses any other. A browser or a graphics library would be one more tool to pin, and draws edges differently in each version. The script uses only basic arithmetic and square roots, so the pixels should be the same on every machine. The check compares pixels and not files, as versions of zlib compress differently.
- **iOS.** One image of 1024 pixels for each look, which Xcode scales (iOS 17 is the minimum). The default one has no alpha channel. The dark one has no background, because the system puts its own behind it, and the tinted one is gray, both as Apple asks ("Configuring your app icon using an asset catalog").
- **The clear look has no image of ours.** An asset catalog has no place for one. Apple's Human Interface Guidelines say that the system generates the variants an app does not provide, and that it splits a bitmap icon into foreground and background to apply Liquid Glass, except to thin lines. Control over that needs a layered file from Icon Composer, which runs on a Mac, and there is none (ADR 0003). How the clear look comes out has not been seen.
- **Android.** An adaptive icon with three vector layers. The middle 72 of the 108 dp are the square of the SVG. The sun is inside the safe zone of 66 dp, and the horizon and the hill run past every mask. There are no PNGs, because the minimum is API 26, the first with adaptive icons, and no `roundIcon`, because the mask of the launcher makes that shape.
- **The monochrome icon has a faded hill**, at 30 % opacity. In one solid color the hill and the line merge, and under a round mask the icon looks like the avatar of an account. Faded, the horizon is a line again. Android's guide to adaptive icons says nothing about partial opacity, neither for nor against. The system tints the layer, and the default tint of a `Drawable` (`SRC_IN`) keeps its opacity, but a launcher may do it its own way. One that flattens the opacity shows a solid hill: still the sun over the horizon, with the gap, but closer to that avatar.
- **The small notification icon stays a clock** (ADR 0055). At 24 dp and in one color, the sun over a solid hill reads as the head and shoulders of a person, and the sun over the line alone as a hat. A clock says no more about the app than that it has something to do with time.
- **The launch screens have the background of the app's first screen**, `dawn` when the phone is in light mode and `night` in dark, on both systems. The files of the Flutter template were white, on iOS also in dark mode. On Android it is a color resource and never a literal: from Android 12 on the system reads the resource behind `windowBackground`, and shows its own color when there is none. `windowSplashScreenBackground` names the same resource there. On iOS it is a named color of the asset catalog. From Android 12 on the system also shows the icon.

## Choosing an icon

- **The system keeps the choice, and is the only one asked.** Nothing is stored: a value of our own could only disagree. Settings shows what the system reports, also after a change, and says so when that is not what was asked for. The export does not carry the icon. Where the system has no other icons, Settings shows nothing.
- **Names**: Main, Light, Blue and Gold (Principal, Claro, Azul, Dorado). The pictures in Settings come from the same sources (`assets/app_icon/`).

### iOS

- An icon set for each alternate in the asset catalog, named in the "Alternate App Icon Sets" build setting, and `setAlternateIconName`, with `nil` for the main icon. A test reads the built `Info.plist` for the names.
- The system tells the user about every change in an alert of its own. It stays, and so the app never asks for the icon already in use.
- **The dark image of an alternate is its own picture.** It is the icon the user chose, and the lines of the light and gold ones are dark: without their sky they would vanish on the system's dark background. **The tinted image is the main one's**, since it is gray and the system gives it its color: in that look all the icons are the same.

### Android

- **One `activity-alias` of `MainActivity` for each icon**, the main one included, each with a launcher entry. The manifest enables only the main one, which is also what `flutter run` finds.
- **Never without an entry.** From Android 13 on, one call (`setComponentEnabledSettings`) changes all the entries, so there is exactly one at any moment. Before, each entry takes a call of its own, and no order gives exactly one between two calls: the new one is enabled first and the others disabled after it, so a process killed in between leaves two icons and never none. Every start of the app, and the receiver of an update (`MY_PACKAGE_REPLACED`, which needs no permission), ends that: with none or several enabled, the main one stays, because which one was wanted is not known.
- **The names of the aliases stay for ever.** An update that removed or renamed one would leave whoever chose it without an entry until that receiver runs. A test holds the list.
- **What the user sees.** The changes ask Android not to kill the app (`DONT_KILL_APP`). That keeps the process, not the task: from Android 10 on, the system removes each task whose entry was disabled, so an app that was opened from its icon usually closes. It does so a moment **after** the change, about a second and up to ten shortly after the phone started, because it holds the news of the change back that long (read in the source of Android, `PACKAGE_CHANGED` and `RecentTasks.cleanupDisabledPackageTasksLocked`). A launcher may also move the icon or drop it from the home screen, though not from its list of apps. The dialog says both before the choice, on Android only. No device has shown it yet (`docs/manual-checks.md`).
- **The repair at a start can close the app too**, before Android 13 and once: it disables an entry, which may be the one the app was just opened from.
- **What opens the app does not depend on the entry.** `MainActivity` keeps a `MAIN` filter with the category `INFO`, which shows nowhere and which `getLaunchIntentForPackage` looks for first. A notification keeps the component it was shown with, and one shown before a change would otherwise point to a disabled entry. The widgets name `MainActivity` themselves.
- **One monochrome layer for all**: the system gives it its colors, so with themed icons on, all look the same. The system's own settings and the notifications keep the main icon, which is that of the application.

### The wipe

- **The icon goes back to the main one, in a step of its own after the files** and before the markers (ADR 0043). Everything private is gone by then.
- **A failure does not leave the wipe unfinished.** An icon is no private data, and a system that always refuses would lock the user out of the app at every start. But it does show that the app was changed, so the user is told, next to what was deleted, that it could not be changed back and where to do it. What counts is what the system reports after the attempt, not what the attempt answered. Each answer has 10 seconds, since iOS may give one only once the user closed its alert.
- **The outcome survives the close.** Android closes the app a moment after the change (What the user sees), and by then the wipe is over: the markers are gone and the outcome, which is only in memory, would be lost. So on Android the step that really changed the icon leaves a note, `database/wipe-completed`, while the marker is still in place. Whichever of the two the next start finds, it tells the outcome: with the marker it first finishes the wipe.
  - The note holds one fixed word and nothing private, not even which icon was in use. It needs no more: it is only written when the icon is back, and whether a file of the widgets may be left is found out at every start (ADR 0057).
  - It is told only by a start that ends on the welcome screen, so never next to a journal, at every start until the user goes on with Continue, which removes it. A new wipe removes it before it writes its marker.
  - It never holds a wipe back and is never taken for a pending one, which has a file of its own. If it cannot be written, only the telling is lost. One that cannot be read, or holds anything else, says nothing. One that cannot be removed is told again by a later start that ends on the welcome screen.
  - Not covered: a system that changes the icon and then does not say which one is in use. The user is told that the icon could not be changed back, and if the app closes then, nothing is told.
- A wipe that is cancelled leaves the icon alone.
- A wipe that a later start finishes on iOS may run before the app is in front, and then the system may refuse. The user is told in the same way. It is not tried again when the app comes to the front: that would need a watcher outside of the wipe for a case that Settings puts right.

## Consequences

- No Mac and no device has shown the icons yet, nor a change of icon. That the asset catalog compiles and holds the alternates is seen in the `ios` job, and the rest is in `docs/manual-checks.md`.
- A new icon needs a source, its name in `tool/render-icons.py`, in `AppIcon` in Dart, Swift and Kotlin and in the build setting, and an alias. A test fails when they do not agree.
- A source can use only what the script reads. A new kind of shape needs a change to the script first.
- A development install from before the aliases loses a shortcut on the home screen, which names `MainActivity`: it has no launcher entry any more. No released version had one.
- `flutter run` starts the entry of the main icon, so it may fail on a phone where another icon is chosen. Choose the main one, or install the app again.
- The system draws the launch screen before the app can read which theme the user chose. So whoever chose another one than the phone's sees the color change at every start.
