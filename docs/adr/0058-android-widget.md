# 58. Android widget

- Status: accepted (Android's own widget system, not Glance: decided by the owner, 2026-12-24; the rest decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-24

## Context

The spec asks for a widget of the active experience on Android ("Widgets and Live Activities", UC-10) and named Glance for it. A first version of this slice used Glance 1.2.0. It built, but Glance draws through WorkManager, and that brought more than a widget needs:

- **A record of when the user logs.** WorkManager keeps its own database, `no_backup/androidx.work.workdb`, which is not encrypted. For each work it stores when it was asked for and when it started. Every new ingestion redraws the widget, so those times say about when the user last logged something, without the key of the journal. Finished rows stay for more than a day, and a deleted row can stay readable in the file and its WAL.
- **No clean wipe.** The UC-14 wipe does not empty `no_backup/` (ADR 0043), and WorkManager has no public way to close its database, so deleting it safely would need the process to restart in the middle of a wipe.
- **More to review.** Four permissions to remove by hand, three exported components, an `Application` class to start WorkManager late, and R8 rules for classes created by name.

## Decision

- **Android's own widget system.** An `AppWidgetProvider` that sends `RemoteViews` made from XML layouts. It adds no library, permission, `Application` class or R8 rule, and stores nothing. The spec now says so (approved by the owner). The question of ADR 0060 stays open for the slice that adds the layouts: a test that draws them with Robolectric may need JUnit 4, whose license is not on the allowlist.
- **One component.** `ExperienceWidgetProvider` keeps its name when the real widget lands. Its receiver is not exported: the broadcasts of the system reach it all the same, and no other app can ask it to draw.
- **Never on the lock screen.** `widgetCategory` is `home_screen|not_keyguard`. Android 16 and later can offer home screen widgets on the lock screen unless they refuse, and anyone can read the lock screen. Offering it there would be a choice for the "Lock Screen visibility" setting.
- **Never woken to redraw.** `updatePeriodMillis` is 0. Android still asks for a drawing when a widget is placed, after a restart and after an update of the app.
- **Resources.** The launcher draws the layout, with the app's Android resources: the colors have a light and a dark value, those of `NightPalette`, and the label in the list of widgets is in English and Spanish. All follow the system, not the theme and language chosen in the app. `android_widget_resources_test.dart` checks the colors against the palette and that no text lacks a language.
- **Method channels in one place.** `PlatformChannels.kt` registers every channel of the app, one line each, so that the next slices do not edit `MainActivity`.

### The placeholder

It shows the app's name, reads nothing and does nothing when tapped. It is in the system's list of widgets in every build until it is replaced, and **must not ship in a release** (docs/manual-checks.md, "The placeholder widget must not ship"). Two slices follow, in this order:

1. **The surface store.** The app writes one small file of its own for the widget, under the conditions of ADR 0053: only while a widget is placed, outside backups, and deleted by a step of the wipe.
2. **The widget of the active experience**, with the mini curve and the time since the last ingestion. **This slice replaces the placeholder** and deletes `widget_placeholder.xml`.

### What those slices must know

- The home screen keeps the last drawing until the app sends another. So deleting the file is not enough: a wipe, the end of an experience and hiding the substance names must each redraw every placed widget. A name that must not be seen is left out of the `RemoteViews`, not made invisible in it.
- The provider runs in the app's process without Flutter, also when the app is closed. It never opens the database nor reads the key.

## Consequences

- The curve has to be drawn by hand into an image, as `RemoteViews` has only a few kinds of view. Glance has no curve either.
- `RemoteViews` accepts only the views and attributes that Android lists. A layout with any other builds and fails in the launcher, which shows an error in place of the widget. No test here sees that: it needs a device.
- The provider has no logic yet, so it has no Kotlin test. The real widget brings them.
