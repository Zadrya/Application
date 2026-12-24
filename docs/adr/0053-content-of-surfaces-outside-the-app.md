# 53. Content of the surfaces outside the app

- Status: accepted (owner's decisions of 2026-12-23; the rest decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23

## Context

The spec asks for an "active experience widget (mini curve and time since the last ingestion)", a Live Activity and an Android ongoing notification (docs/SPEC.md, "Widgets and Live Activities"), which end "when the last ingestion's offset ends, or manually" (UC-10). They run outside the app: they cannot open the encrypted database, they are drawn on the Lock Screen, and they redraw for hours while the app is not running.

The owner decided that only the user's own doses count, never a companion's nor a planned one; that hidden names leave no name, title, route, dose, person, color or note, not even an identifier; and that an unencrypted copy of the content may exist outside the database only while a widget is installed, so it holds the least a surface needs.

This ADR covers the content and its file format. The iOS store of the file is in ADR 0057.

## Decision

### What is active

`surfaceContentAt` (`lib/features/surfaces/domain/surface_content_rule.dart`) is pure:

- Of the ingestions, only the user's own count (ADR 0038), and not a planned one. An unplanned dose in the future of the clock is left out too: the clock was set back.
- A dose is active until its longest effects end, the calendar's rule (`calendarActiveUntil`, ADR 0021). An experience is active until its last dose to end is: a short last dose never ends it while an earlier one lasts.
- The end is known only with all four phases (onset, come-up, peak, offset), or a total that the known phases do not outlast (`EffectDuration.isEndKnown`; ADR 0017, Amendment 2026-12-24: 18 more bundled routes, such as Kratom, oral). With a phase missing and no total, the sum of only some phases is a lower bound: ten bundled routes are like this, and Datura, oral, has only an onset and a come-up, so its sum ends as the peak begins. Such a dose is active until the later of that sum and the grouping window, and its end is not known.
- No duration data: the dose is active for the grouping window in the settings, counted from the last moment taken.
- One dose whose end is not known makes `isEndKnown` false for the whole experience, and there is no curve: the surface stops at `showUntil`, but never shows it as an end.
- Two active experiences: the one with the latest dose is shown, by the last moment taken, then the start, then the identifier. Once it is over the other is shown, when the app next computes the content.

### What is shown

With names: the substance of the last dose, the last moment taken (the end of a time range), the end, whether that end is known, and the curve. Not the title, route, dose, color, notes or the other substances: no surface needs them. The name of a custom substance is cut to 60 characters; one that cannot be read gives the content without names, never its identifier.

The curve is the experience's: 33 evenly spaced heights, from its first dose to the end, in percent of the highest.

- It takes the longest shape of every dose, the late edge of the timeline's shading (ADR 0017), and not the expected one the timeline draws as its line. A surface has no room for the shading, and a line that falls early could suggest a redose. The widget therefore falls later than the line in the app.
- The drawn shape can end long before the effects do: when the total is longer than the four phases, or the four phases longer than the total. That is so for heroin, alcohol and MDMA, among others, and also between two doses. As in the timeline (ADR 0031, Reading), a drawn zero must never read as "the effects are over" while a conservative end has not passed. So each dose is checked on its own, and from the end of its shape to the end of its effects:
  - a point where no dose has a height is **null**: nothing is known to draw, but the effects may last. The surface must leave a gap there: no line at zero, and none that joins the points on either side. When it can, it says that effects may last until the end;
  - a point where another dose has a height keeps it, and is listed in **`partial`**: the height is not the whole. The surface must draw it dashed, not as the solid line. The timeline does the same with its dotted segment under the curve. Making these points null too would hide the peak of a redose.
- A positive height is rounded up to a whole percent, so effects that have begun or not ended never read as zero. A zero is then only an onset before any effect, a time after every end, or the end itself.
- Phases of zero minutes can leave the peak after the end of the effects (an onset and nothing else). There is no curve then.
- Every dose has one height, and the longest shape does not depend on the dose, so no dose size can be read from the curve. How many doses there were, and when, can be.
- Substances and routes are not added (ADR 0017). Each is a percentage of its own peak, and the highest is drawn.
- One dose without a curve leaves the experience without one: a line that ignores it would say it has no effects.
- A curve with a part drawn from a total only is marked `isApproximate`, and the surface must draw it as an estimate.
- A corner between two points goes to the later one, so a short peak is never lost, nor drawn early.

How a surface draws the points, the same on both systems:

- The line has a segment between two neighboring points that both have a height (zero included), and nowhere else: none touches a null.
- A segment is dashed when either of its ends is in `partial`, and solid otherwise.
- A point with a height and no neighbor that has one is drawn as a dot, so that a short peak between two gaps is seen.
- When `isApproximate`, the whole line is dotted, as in the timeline of the app (ADR 0031, Drawing), and the surface writes next to it that the curve is an estimate, at every size. Without room for that text it leaves out the curve too. The dots also replace the dashes, so when `partial` is not empty the text says that the estimate is incomplete. It does not say that the end is unknown: a curve is only written when the end is known.
- Dots and dashes can be told apart at every size, and a dashed stretch begins with a break, so that a short one does not look solid.
- Every line has the full color, with a contrast of 3:1 or more: no opacity carries a meaning. The first version of this record had estimates at half opacity, which gave 2.94:1 in dark and 1.77:1 in light (changed on 2026-12-24, before any widget had shipped).

The vectors of the file hold the segments and dots expected of each curve (`line`).

### Names hidden

`ActiveWithoutNames` has two fields, the last moment taken and when to stop showing. It has no parameter for anything else, so no caller can pass a name, and the file has no such field, not even an empty one.

The curve is left out. A shape alone can identify a substance: of the 198 routes of the bundled dataset with all four phases, 154 have longest phases that no other route has, and the dataset is public. The rounding below would be pointless next to it.

The end is a length, which also tells: of the 394 routes with durations, 56 have a longest length no other route has (with the default grouping window). So it is rounded up to whole hours after the last dose, which leaves 11, all of them longer than 16 hours. The surface can stay up to an hour longer than with names, which errs late. It never shows this end.

What the content still gives away while names are hidden: that something was taken, when, and roughly how long it lasts. A long length still narrows the candidates.

### Time

- Every instant is absolute UTC. The surface computes the elapsed time when it draws, and nothing in the content is a relative text or a local time, so a zone change alters nothing.
- From `showUntil` on, and before `lastTakenAt` (the clock was set back), it shows nothing (`SurfaceContent.visibleAt`). A clock set forward ends it early, and a clock set back within the interval shows too short a time: nothing on the device can tell.

### The file

UTF-8 JSON, described by `docs/surfaces/surface-content-v1.schema.json`, whose `$comment` lists the rules a schema cannot state, those on the text included: a key given twice, a number written `1.0`, half a surrogate pair and a name of only white space are refused. Many native JSON parsers let some of these pass, so each reader checks them itself. Three states: `none`, `active` (names hidden) and `activeNamed`. At most 4096 bytes; the largest real one is under 1 KiB.

Readers are strict: another version, a missing, unknown or null field, a value out of range or damaged JSON all read as nothing to show, never as a part of the content. Any change to the format, an added field included, is a new version. The app and its widgets are updated together, so no reader supports two versions; after an update the surface is empty until the app writes the file again.

`test/fixtures/surfaces/surface_content_file.json` holds the vectors for the Dart, Swift and Kotlin readers.

### Providing it

`surfaceContentProvider` gives the content, or null while something it needs has not been read: at the start, and again for a moment when a dose begins a new experience or the dataset changes. Null is not "nothing active": a new value follows, and until then the writer keeps what is shown, with one exception. When names are hidden meanwhile, it replaces a content with a name at once by the one without, with its end rounded up to whole hours after `lastTakenAt` as under Names hidden: the exact end would say too much. It listens to `substanceNamesVisibleProvider`, so hiding the names changes the content at once. A journal that cannot be read gives nothing active: an old content with a name must not outlive the switch. A dataset that cannot be read leaves every duration unknown.

A read that fails is not repeated at once, but by Riverpod's retries (after 200 ms, then twice as long each time up to 6.4 s, ten in all, less than a minute) and when its table changes (ADR 0026, Amendment 2026-12-24). When it can be read again the content follows. After the last retry only a change of the table brings it back, so the writer also has the failed reads made again when the app comes to the foreground.

It does not read the whole journal at each change. It reads the doses of the longest time any route lasts, or of the grouping window when that is longer (`surfaceReach`), and then the whole of the experiences those doses belong to, since an older dose moves the start of the curve and can make the end unknown.

It is computed in another isolate, from plain values (`SurfaceInput`), since the cost grows with the time ranges of one experience: with 200 of them the review measured 368 ms in debug mode. So it is null after every change, for as long as that takes. A content that cannot be computed is nothing active, like a journal that cannot be read.

It does not follow the clock: the writer has it computed again (below).

### Keeping the file up to date

`SurfaceWriter` (`lib/features/surfaces/application/surface_writer.dart`) is the only caller of `SurfaceStore.write`. `ZadryaApp` keeps it for the whole run. What it does with the file is the pure rule `surfaceStepFor` (`lib/features/surfaces/domain/surface_file_rule.dart`), from four things: whether a widget that shows the content is installed, whether names may be shown, the content, and what the file holds as far as this process knows.

- **When it works.** Only while the launch is ready. ADR 0057 depends on it: a file found before the onboarding is done is of an earlier journal.
- **When it asks for a widget.** Each time the launch becomes ready, when the app is shown again, and before every write. Without a widget the file is deleted, once, and nothing of the journal is read or computed for it.
- **When it computes.** When the journal, the dataset, the grouping window or the hidden names change, when the content shown ends, when the language changes, and when the app is shown again, which also reads again every read that failed. Nothing in the file depends on the language today, so that alone never writes.
- **When it writes.** 300 ms after a new content, so once for a burst such as an import, and only when the content is another one. The first content of a process is always written: an earlier process may have been killed before it took a hidden name off, or between the write and the drawing. That costs one drawing for each start.
- **Hidden names do not wait** for the burst nor for the new content: a content with a name is replaced at once by the one without. They wait only for a call of the system that is under way and for the answer about widgets, 2 seconds at most. One exception: while the writer does not know what the file holds, just after a start, or after a write and the delete that followed it both failed, there is no content to take the name from. A name hidden just then stays until the new content has been computed, or until a delete works.
- **No answer about widgets** is neither yes nor no. Nothing is written. The file is deleted when it is known to be wrong, or when it may hold a name that is hidden, also one of an earlier process; otherwise it stays. An empty widget says nothing, so a delete is the safe side.
- **One call at a time**, and each decides from what is true when its turn comes, so the latest content wins.
- **A provider that fails** does not end the writer: a content that failed is one that is not known, names that cannot be asked for are hidden, and the pass is tried again like a call that failed.
- **A write that failed** is followed by a delete, since one that did not start leaves the file before it. It is never taken for written, and nobody is told: there is nothing the user could do, and the empty widget asks to open the app.
- **Written, but not drawn.** On Android a widget can refuse the new drawing (ADR 0058). The write is tried again, without the delete, as the file is right and the other widgets show it.
- **A file that is gone.** The answer about widgets also says whether the file exists, where the platform knows. Android deletes it by itself with the last widget, so one that is missing while the writer believes that it holds a content is written again. Without that a widget removed and placed again between two looks would stay empty.
- **Trying again.** A write or delete that failed, and an answer that did not come, are tried again after 5 s, 30 s and 2 min, then every 2 min while the app runs. It does not give up, unlike the reminders (ADR 0054): what is left could be a name that was hidden. Any other reason to look at the file begins again with 5 s.
- **The wipe.** It registers its stop with `workInFlightProvider`. The stop ends only when the store has answered the call under way, so nothing is queued on the platform either; without an answer in 10 seconds the wipe deletes the key and the files all the same, keeps its marker and is reported as unfinished, and the next start finishes it (ADR 0043). Nothing begins after the stop, and the wipe then deletes the file. A cancelled wipe brings the launch back, and the file with it.

The bytes are made on the UI isolate: a content with a name of 60 emoji and a full curve, 661 bytes, took 0.09 ms the first time and 0.02 ms on average, compiled ahead of time on an x64 server. It was not measured on a phone, but a phone could be fifty times slower and still fit it in a frame.

**Only a widget that shows the content counts.** The writer trusts the answer of the store, which has to tell the kinds of widget apart (ADR 0057): a placeholder is no reason to write. Where there is no store, nothing is written.

### Nothing to show

An empty surface must not say that nothing is active, in words or by a picture. The content can have ended while another experience goes on, the file can be missing, damaged or of another version, and a companion's dose is never in it. The neutral text says at most to open the app. `none` means that there is nothing to show, not that it is safe to take something.

### Conditions for storing it

Whatever writes the file must meet all of these, and otherwise must not write:

- It is written only while a widget that shows it is installed, and deleted when the last one goes. iOS does not tell the app when a widget is removed, so there it is checked at every start, every return to the foreground and before every write.
- Its directory is excluded from backups before the first write and at every start, as in ADR 0012, and on Android it is in the backup rules. A failure means no file. On iOS the store does this itself (ADR 0057).
- The wipe has its own step for it (ADR 0043; on iOS it exists, ADR 0057), since a directory shared with an extension is outside those the wipe empties, and the writer registers its stop with `workInFlightProvider`.
- It is replaced whole (a temporary file in the same directory, then a rename), and holds only the current content: no history and no second copy.
- When names become hidden, the file is written again and the surfaces reload at once.
- Nothing about it is logged.

A Live Activity and a notification need no file: the app gives the content to the system.

## Consequences

- The widget, Live Activity and notification slices only draw this content and add no rule of their own. Each tests its reader against the vectors.
- Ending a Live Activity manually is the state of that surface, not of this content.
- When the shown experience ends before another active one, a widget is empty until the app runs again, which is why an empty surface never says "nothing active".
- A row of the journal that cannot be read is not counted, so a last dose in such a row is missing here. The app's screens report those rows; a surface has no room to.
- When the bundled dataset changes, the counts above change, not the decision.
