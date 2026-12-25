# 58. Android widget

- Status: accepted (Android's own widget system, not Glance: decided by the owner, 2026-12-24; the rest decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-24 (The file the widget reads, and the widget itself in place of a placeholder, added the same day)

## Context

The spec asks for a widget of the active experience on Android ("Widgets and Live Activities", UC-10) and named Glance for it. A first version of this slice used Glance 1.2.0. It built, but Glance draws through WorkManager, and that brought more than a widget needs:

- **A record of when the user logs.** WorkManager keeps its own database, `no_backup/androidx.work.workdb`, which is not encrypted. For each work it stores when it was asked for and when it started. Every new ingestion redraws the widget, so those times say about when the user last logged something, without the key of the journal. Finished rows stay for more than a day, and a deleted row can stay readable in the file and its WAL.
- **No clean wipe.** The UC-14 wipe does not empty `no_backup/` (ADR 0043), and WorkManager has no public way to close its database, so deleting it safely would need the process to restart in the middle of a wipe.
- **More to review.** Four permissions to remove by hand, three exported components, an `Application` class to start WorkManager late, and R8 rules for classes created by name.

## Decision

- **Android's own widget system.** An `AppWidgetProvider` that sends `RemoteViews` made from XML layouts. It adds no library, permission, `Application` class or R8 rule, and stores nothing. The spec now says so (approved by the owner). A test that draws them with Robolectric may need JUnit 4, whose license is not on the allowlist (ADR 0060).
- **One component.** The receiver of `ExperienceWidgetProvider` is not exported: the broadcasts of the system reach it all the same, and no other app can ask it to draw.
- **Never on the lock screen.** `widgetCategory` is `home_screen|not_keyguard`. Android 16 and later can offer home screen widgets on the lock screen unless they refuse, and anyone can read the lock screen. Offering it there would be a choice for the "Lock Screen visibility" setting.
- **Never woken to redraw.** `updatePeriodMillis` is 0. Android asks for a drawing when a widget is placed, after a restart and after an update of the app, and the app for the rest ("When it is drawn").
- **Resources.** The launcher draws the layout, with the app's Android resources: the colors have a light and a dark value, those of `NightPalette`, and every text is in English and Spanish. All follow the system, not the theme and language chosen in the app. `android_widget_resources_test.dart` checks the colors against the palette and that no text lacks a language.
- **Method channels in one place.** `PlatformChannels.kt` registers every channel of the app, one line each, so that the next slices do not edit `MainActivity`.

### What it shows

`WidgetPlan` and `CurveLine` decide it, in Kotlin without Android; `AndroidHomeScreen` only turns it into views. The choices are those of the iOS widget (ADR 0057) unless Android forces another.

- **While an experience is active**: the time since the last ingestion, and with names shown also the substance, the curve with the date and time of its start and end under it, that the curve is an estimate, and until when the effects may last or that their end is not known. The curve follows ADR 0053, "How a surface draws the points": a gap stays a gap, a partial height is dashed, a lone point is a dot, and an estimate is dotted at full strength with its label, "Estimated curve" or "Estimated curve, incomplete".
- **Everything else is one view**, "Open Zadrya": nothing active, no file, a damaged or newer one, content past its end or from the future, and before the first drawing. It gives no reason, and never says that nothing is active or that anything is safe. Before the first unlock after a restart Android itself keeps the widgets of an app that is not made for that time covered, and this one is not.
- **With names hidden**, only "Since the last entry" and the time, from a layout of its own that has no view for a name, a curve or an end. Home screens reuse the views of the drawing before, so a view that is only hidden could keep its text.
- **The time counts by itself** (`Chronometer`), without the app. Its base is on the clock that runs since the phone started, so it is worked out again after a restart, and when the clock, the zone or the language of the phone changes: Android lets a receiver in the manifest hear those three.
- **Sizes.** From 110 x 40 dp up. What does not fit is left out whole; the time never is, and it shrinks to its width and its height before it would be cut, as a time without its last digits is a wrong one. At the smallest height it is 17 dp high. An estimated curve without room for its label goes too, and so does any curve too narrow for the dates under it. The room for a note is counted in the words of its longest text, the Spanish one with a 12-hour clock, since words do not fill narrow lines. The system's text size counts when the widget is drawn, and every size is then sent in dp: with sp a system text that grows later would push the time out before the next drawing. Each orientation has its own drawing.
- **The curve is an image**, white in the bitmap and colored by the layout, so that it follows the light and dark mode as the texts do, and is drawn at full strength, which reaches 3:1 in both (`android_widget_resources_test.dart`). It has at most 120,000 pixels, under 1 MB for both orientations; Android refuses a widget above one and a half screens (2.3 MB on a screen of 480 by 800).
- **No mark for now on the curve**, unlike on iOS, which prepares its drawings ahead. Android would have to be woken to move it, and a mark that stands still would be false within minutes.
- **A tap opens the app** as its icon does, whether names are hidden or not. The file has no id to open an experience with, and a tap never opens an empty dose form.
- **For TalkBack** the time and the texts are read as they are, and the curve has a description with its start and its end. What has no room is said to TalkBack alone, by a view of its own: the name, what the time counts from, and the end or that it is not known. While names are hidden it only says what the time counts from.
- **The preview** in the list of widgets is the empty view: a made-up experience could be taken for a real one.

### When it is drawn

- **By every write and every delete**, from the app and at once. So hiding names redraws the widgets when the writer writes the file without them.
- **When the content begins or ends**, by two alarms for that one moment. Neither is exact, needs a permission or wakes the phone. `setWindow` asks for ten minutes at most, once the phone is awake; `setAndAllowWhileIdle` also comes while the phone saves battery, and can be later. Without a placed widget there is no alarm. If the alarm cannot be set, the content is not drawn: nothing would take it away.
- **How late the end can be.** By Android's documentation, about ten minutes with the phone in use, and longer in battery saver or while the system limits an app that is seldom opened. An app that was stopped by force gets no alarm until it is opened. Only a phone can show the real figures (docs/manual-checks.md).
- **What a late drawing says is still true.** The time since the last ingestion goes on being right. The start and the end always have a date ("Effects may last until: Thu, 24 Dec, 23:40"), for TalkBack too, and never say "now" or "in two hours": after a force stop a drawing can stay for days, and "Thu 23:40" read on a Monday sounds as if it were still to come. So a drawing that stays too long shows an end that has passed; it never says that something is active, nor that it is over.

### The file the widget reads

`SurfaceStore` (`SurfaceStore.kt`, and `PrivateSurfaceStore` in `lib/features/surfaces/data/surface_store.dart`) writes and deletes one file, over the same channel and with the same Dart port as on iOS (ADR 0057). `SurfaceWriter` decides when (ADR 0053, Keeping the file up to date).

- **Where.** `surfaces/content.json` in the app's private storage (`files/`, Application Support for Dart). No other app can read it. It is not encrypted by the app, and Android decrypts the storage at the first unlock after a restart. The directory exists only while there is a file.
- **Backups.** The rules of ADR 0012 exclude every domain of the app whole, from backup and from device transfer, and `make backup` checks them in the built manifest. So nothing had to be added, and a start has nothing to protect: it does not ask the Kotlin side, and cannot be stopped by it.
- **No record of the file, but one of a drawing.** iOS needs `database/widget-file` because its container can be missing, which leaves nobody to ask whether a file exists. Private storage is always there: a delete is confirmed or it fails, and a failure keeps the wipe unfinished. What Android cannot be asked is whether a widget still shows an old drawing. So a delete whose drawing failed leaves that same record, "out of reach", and the next write or delete that works removes it.
- **Replacing it.** A file of a fixed name next to it, then a rename. The new file is synced before the rename and the directory after it: otherwise a power loss could bring back the content before, with a name that has been hidden since. A system that refuses to sync the directory is no failure, as the file is replaced all the same. A write that fails deletes both, the content before it too, which may hold a name that has been hidden since. A delete syncs the directory too, or a power loss right after a wipe could bring the file back.
- **Reading.** `SurfaceContent.kt`, over the vectors of the Dart and Swift readers (ADR 0053), with a small parser of its own: `org.json` accepts a repeated key, `1.0` and comments. A missing, damaged, too large or newer file is nothing to show.
- **Is a widget placed?** Only providers that draw this content count, those in `PROVIDERS` in `SurfaceStore.kt`. An error is `unknown`. The answer also says whether the file exists, or null when the disk does not tell: removing the last widget deletes it without Dart, and the writer has to know when a widget was placed again before it looked. iOS always answers null, as only the app deletes the file there.
- **Drawing again.** After every write and every delete, also one that failed or found nothing, the store draws each placed widget itself, with `AppWidgetManager.updateAppWidget`. A broadcast would only say that it was sent; this call throws when the system does not take the drawing. A widget that cannot be drawn gets the empty view, and only if that fails too is the answer `notDrawn`.
- **One queue for the process.** The calls run one at a time and in order, away from the main thread, so a disk that does not answer cannot freeze the app. The queue belongs to the process and not to a Flutter engine: Android can end an activity with its engine and start another in the same process, and with a queue for each a write that stalled in the old one could end after the delete of the new one, and bring the file back after a wipe. The widget draws in the same queue when Android asks for it, so a drawing that read the file before a delete ends before it, and cannot put the old content back.
- **What the queue does not cover.** It keeps the order in which the calls arrive, and cannot know that a write should not have been asked for. So the stop that the writer gives to the wipe (ADR 0043, Work in flight) must wait for the call under way and let none begin after it, a retry or a delayed write included.
- **Errors** are a code. Nothing of the content or of the system's text leaves the handler, and nothing is logged.

### In the wipe

The step has the place it has on iOS, first in the files step of ADR 0043, once the key is gone. A failure, or no answer in 10 seconds, stops no other deletion and keeps the marker, and the next start repeats the step, with a new drawing. The file is also in Application Support, which the wipe empties by itself afterwards, so a Kotlin side that never answers does not keep it either.

**First the drawing, then the file.** A delete puts the empty view in every widget and then deletes, and tries the drawing again at the end if it failed. An app that is killed between the two leaves a file that the next start deletes; the other way round it would leave a name on the home screen. The widgets are drawn also when there is no file, as an earlier try may have been killed.

**A drawing that fails does not stop the wipe, and the user is told.** The data is gone, and a home screen that does not answer must not lock the user out. The outcome is `WipeCompleted` with `WidgetRemains.drawing`: the welcome screen never says that everything was deleted, but that a widget may still show the name and the time of the last dose, and that removing it from the home screen takes that away. The record above says so to the later starts: until the onboarding is done each one tries again, and says it again if it fails. Without that record nothing is tried or told, so somebody who never wiped does not read that a journal was deleted, whatever fails. A start that cannot read the record within 10 seconds says nothing either. One that read it and then gets no answer counts as a drawing here, and as a file on iOS: the store decides, as each message asks for something else. A file that really cannot be deleted then is told as a file.

**Nothing is drawn from the file while a wipe is pending.** An app that is killed after the empty view and before the delete leaves the file, and Android can ask for a drawing (a restart, a resize, a change of the clock) before the next start finishes the wipe. So `SurfaceStore.draw` first looks at the `wipe-pending` marker of ADR 0043 and draws the empty view while it authorizes a wipe, or cannot be read. Kotlin has a copy of its path and of its content (`WipeMarker.kt`) and never writes it; `private_surface_store_test.dart` compares both with those of Dart.

**What nobody can detect**: a home screen that takes the new drawing and does not show it, or shows it late.

### What the writer does for it

- **`notDrawn` after a write** means that the file is new and a widget may show the content before, with a name that has been hidden since. The writer writes again, as after any other failure, but does not delete the file: that would only empty the other widgets.
- **`notDrawn` after a delete** is tried again too.
- **A file that is gone** while the writer believes that it holds a content is written again. Everything else it does is in ADR 0053, "Keeping the file up to date".

## Consequences

- The curve has to be drawn by hand into an image, as `RemoteViews` has only a few kinds of view. Glance has no curve either.
- `RemoteViews` accepts only the views and attributes that Android lists. A layout with any other builds and fails in the launcher, which shows an error in place of the widget. No test here sees that: it needs a device.
- The Kotlin tests run without Android: they cover what is drawn, when, and what is answered when a call fails, over a fake home screen. The views, the image, the alarms and the broadcasts are not covered. ADR 0060 keeps the question of Robolectric open.
- `android_widget_resources_test.dart` keeps the layouts to views that a home screen accepts, the unnamed layout without a place for a name, and the text sizes equal to those `WidgetPlan` counts with.
