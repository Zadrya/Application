# 58. Android widget

- Status: accepted (Android's own widget system, not Glance: decided by the owner, 2026-12-24; the rest decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-24 (The file the widget reads added the same day)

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

It shows the app's name, reads nothing and does nothing when tapped. It is in the system's list of widgets in every build until it is replaced, and **must not ship in a release** (docs/manual-checks.md, "The placeholder widget must not ship"). The slice of **the widget of the active experience**, with the mini curve and the time since the last ingestion, **replaces the placeholder** and deletes `widget_placeholder.xml`.

### The file the widget reads

`SurfaceStore` (`SurfaceStore.kt`, and `PrivateSurfaceStore` in `lib/features/surfaces/data/surface_store.dart`) writes and deletes one file, over the same channel and with the same Dart port as on iOS (ADR 0057). `SurfaceWriter` decides when (ADR 0053, Keeping the file up to date).

- **Where.** `surfaces/content.json` in the app's private storage (`files/`, Application Support for Dart). No other app can read it. It is not encrypted by the app, and Android decrypts the storage at the first unlock after a restart. The directory exists only while there is a file.
- **Backups.** The rules of ADR 0012 exclude every domain of the app whole, from backup and from device transfer, and `make backup` checks them in the built manifest. So nothing had to be added, and a start has nothing to protect: it does not ask the Kotlin side, and cannot be stopped by it.
- **No record of the file, but one of a drawing.** iOS needs `database/widget-file` because its container can be missing, which leaves nobody to ask whether a file exists. Private storage is always there: a delete is confirmed or it fails, and a failure keeps the wipe unfinished. What Android cannot be asked is whether a widget still shows an old drawing. So a delete whose drawing failed leaves that same record, "out of reach", and the next write or delete that works removes it.
- **Replacing it.** A file of a fixed name next to it, then a rename. The new file is synced before the rename and the directory after it: otherwise a power loss could bring back the content before, with a name that has been hidden since. A system that refuses to sync the directory is no failure, as the file is replaced all the same. A write that fails deletes both, the content before it too, which may hold a name that has been hidden since. A delete syncs the directory too, or a power loss right after a wipe could bring the file back.
- **Reading.** `SurfaceContent.kt`, over the vectors of the Dart and Swift readers (ADR 0053), with a small parser of its own: `org.json` accepts a repeated key, `1.0` and comments. A missing, damaged, too large or newer file is nothing to show.
- **Is a widget placed?** Only providers that draw this content count, those in `PROVIDERS` in `SurfaceStore.kt`. **The list is empty**: the placeholder reads nothing, so it is no reason to write the file, and the answer is `none`. An error is `unknown`. The answer also says whether the file exists, or null when the disk does not tell: the slice of the real widget deletes it without Dart when the last one is removed, and the writer has to know. iOS always answers null.
- **Drawing again.** After every write and every delete, also one that failed or found nothing, each placed widget of those providers gets the broadcast with which Android itself asks for a drawing. Android starts the app again for it if the process has ended meanwhile.
- **One queue for the process.** The calls run one at a time and in order, away from the main thread, so a disk that does not answer cannot freeze the app. The queue belongs to the process and not to a Flutter engine: Android can end an activity with its engine and start another in the same process, and with a queue for each a write that stalled in the old one could end after the delete of the new one, and bring the file back after a wipe.
- **What the queue does not cover.** It keeps the order in which the calls arrive, and cannot know that a write should not have been asked for. So the stop that the writer gives to the wipe (ADR 0043, Work in flight) must wait for the call under way and let none begin after it, a retry or a delayed write included.
- **Errors** are a code. Nothing of the content or of the system's text leaves the handler, and nothing is logged.

### In the wipe

The step has the place it has on iOS, first in the files step of ADR 0043, once the key is gone. A failure, or no answer in 10 seconds, stops no other deletion and keeps the marker, and the next start repeats the step, with a new drawing. The file is also in Application Support, which the wipe empties by itself afterwards, so a Kotlin side that never answers does not keep it either.

**A new drawing that fails does not stop the wipe**: the data is gone, and a home screen that does not answer must not lock the user out. **Today nobody is told, which is only acceptable while no widget shows the content**: the wipe would say that everything was deleted with a name still on the home screen. The slice of the real widget must tell the user (below). **What then stays on the home screen is the last drawing**, with what it showed: the time, the curve and, unless names were hidden, the substance. It is a picture that the app cannot reach, until Android asks for a drawing again (after a restart of the phone or an update of the app), the app writes or deletes the file again, or the user removes the widget. Even without an error, the old drawing can be seen for a moment after the wipe, until the broadcast arrives.

### What the slice of the real widget must connect

- Its provider goes into `PROVIDERS`. From then on `presence` counts it and every write and delete draws it.
- **A result for "deleted, but not drawn again"**, before the provider is added: from `SurfaceWidgets.redraw()`, through the answer of the channel, to `SurfaceDeletion` and the outcome of the wipe. The user is then told that a widget may still show what it showed, and that removing the widget takes it away.
- **A drawing that can report a refusal.** The broadcast only says that it was sent. So a delete also calls `AppWidgetManager.updateAppWidget` itself, with the neutral view, which throws at once when the system does not take it. The broadcast stays, or something else that does its work: an `onUpdate` that is running may have read the file before the delete and draw the old content after it.
- **What nobody can detect** stays named here: a home screen that accepts the new drawing and does not show it.
- It draws `SurfaceFile(context.filesDir).read().visibleAt(now)` in `onUpdate`, and a neutral view for nothing to show, so that a drawing after a delete replaces the old one.
- Nothing asks for a drawing when the content ends (`showUntil`). The slice has to arrange that, without a new permission.
- A name that must not be seen is left out of the `RemoteViews`, not made invisible in it.
- The provider runs in the app's process without Flutter, also when the app is closed. It never opens the database nor reads the key.

## Consequences

- The curve has to be drawn by hand into an image, as `RemoteViews` has only a few kinds of view. Glance has no curve either.
- `RemoteViews` accepts only the views and attributes that Android lists. A layout with any other builds and fails in the launcher, which shows an error in place of the widget. No test here sees that: it needs a device.
- The provider has no logic yet, so it has no Kotlin test. The real widget brings them.
- The Kotlin tests run without Android, so what asks the system for the placed widgets and sends the broadcast is not covered. The integration test writes and deletes the file through the real channel.
- R8 leaves the reader out of the release build until a provider uses it.
