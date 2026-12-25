# 62. The live display of the active experience

- Status: accepted (the question, its three answers, what is shown and that no push ends it decided by the owner; the rest decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-24

## Context

UC-10 asks for a Live Activity on iOS and an ongoing notification on Android while an experience is active: "it ends on its own when the last ingestion's offset ends, or manually", with the edge case of the "iOS Live Activity duration limits (renewed or degraded to the widget)". Both put something of an encrypted journal on a locked phone for hours, without the user adding anything to a screen, as a widget needs.

"Live display" is the name of both here. What it shows is the content of ADR 0053. This record decides when it is on show. The native parts come in slices of their own, and answer the port below.

## Decision

### The answer

- After the first logged dose the app asks once whether to show it with substance names, without them, or not at all (owner). Nothing is shown before the answer, and nothing of the journal is read for it. The answer can be changed in Settings.
- **One source of truth for names.** Whether a name may leave the app is still only `substanceNamesVisibleProvider` (ADR 0052). The answer stores two things that already mean something on their own:

  | Answer | `liveDisplay.wanted` | `privacy.hideSubstanceNames` |
  | --- | --- | --- |
  | with substance names | `true` | not touched |
  | without substance names | `true` | `true` |
  | not at all | `false` | not touched |

  So "without names" hides them in widgets and notifications too, and the question says so. A second switch for names, of this surface alone, would let someone believe that names are hidden everywhere (ADR 0052, One switch). No answer ever shows a name that Settings hides: "with substance names" is not offered then.
- Only a stored `true` shows a live display. A value that is absent, cannot be understood or cannot be read shows none, and ends one that is on show.
- "Without names" stores both settings in one transaction. The controller still asks the database about the names right before each step, because it can hear of the wish before it hears of the names.
- The question and the row in Settings exist only where the port says that there can be a live display.
- **After an update nothing changes until the user answers.** Someone with doses in the journal, also with an experience that is active at that moment, finds the question in the Journal tab. Until a yes is stored the app only asks the system what is there, at every start, and gives it nothing. That look is there for what a wipe may leave (The wipe, below), so it must stay also while there is no answer.
- **The question is a card in the Journal tab, not a dialog.** It covers nothing, not even the undo of the dose just logged, the answers look the same, and it can be left alone: it stays there, and nothing is shown. It comes under the first experience, which is the one just logged unless a favorite is pinned above it: above the first one, it hid the dose just logged on a phone of 320 x 640. It stays there with favorites too, since many of them would push it far down. On that phone the first experience, the question and its warning are now in view together, and the answers follow after a scroll. The text was not shortened, since the warning and what "without names" changes elsewhere do not fit above the list with three answers of 48 dp. It appears once the journal has a dose of the user, not a planned one or one of someone else. So it also appears after an import or an update of the app, for someone who logged long ago. It is not asked again over a stored value that cannot be understood: Settings says so.
- The system's own question (notifications on Android) follows only a yes. When the phone still does not allow a live display after it, a message says that nothing is shown until that changes in the settings of the phone. The yes stays stored. Settings says the same under the switch, only while it is on: before a yes, the permission may be missing only because nobody asked.
- The first tap is the answer: the card takes no other while it is stored, or after.

### Start, change and end

`liveDisplayPlanFor` (`lib/features/surfaces/domain/live_display_rule.dart`) is the pure rule. Its reference cases are in `test/fixtures/surfaces/live_display_steps.json`.

- **Start.** When there is an active experience and none is on show. iOS starts one only while the app is in the foreground, so the rule waits for that on both systems.
- **Change.** When the content is another one, also in the background. What an earlier process left is always written again: the app may have been killed before it took a hidden name off.
- **End.** When nothing is active, when the content on show is past its end, and with the answer "not at all". It leaves the screen at once.
- Which experience is shown, with two active, and what is shown without duration data, is the content's rule (ADR 0053): the one with the latest dose, and the grouping window without a curve.

### Names hidden

The neutral content of ADR 0053, with no name, title, route, dose or curve. There is no link, with names or without: a tap only opens the app, as with the iOS widget. The content has no identifier to make one of, and an identifier tells when the experience was created (ADR 0055).

When names are hidden, the one on show is replaced at once by the unnamed content. When the app does not know what is on show (it is of an earlier process), it ends if it had a name, or if nothing is remembered of it. What the system has already ended cannot change but can still be seen, so it goes too: another takes its place, and when the system refuses that one, the old one is ended all the same.

### Not known

- A content that has not been read yet keeps what is on show, except for the two cases above: a hidden name, and one past its end.
- While the system does not say what is on show nothing starts. What is known to be wrong, or may hold a hidden name, is ended.

### Ended by hand

A live display that the user ended stays away until a dose **later than the last dose it was about**. This is simpler than "for that experience", and stricter in one case: when an older experience is still active, it does not take the place of the one that was ended. Someone who has just taken it off the Lock Screen does not expect another.

- It is ended by hand when the system says so, or when it is gone before its end and before its longest life, and the system does not say why. The second includes a restart of the phone or an update of the app that the native part cannot tell from a removal by hand. It errs towards not showing. A native part that can tell them apart says "ended by the system", also when nothing can be seen any more, and another starts when the app is opened.
- One that is gone because the user forbids live displays in the system's settings was not ended by hand: it comes back when they are allowed.
- "Not at all" forgets it, so asking for the live display again shows it at once. The app then ends the live display once more, because the system keeps saying that the user ended it until then. An answer that is missing or cannot be read forgets nothing.
- A dose it was ended for that is later than now is ignored and forgotten: the clock was wrong then, and nothing would show until that time.
- A dose that is edited to a later time counts as a new one, and one logged with an earlier time does not.

### A limited life

iOS ends a Live Activity after some hours. `maxLife` of the port says how many. No push extends it (owner; `pushType` is nil).

- It is renewed, with a new start, when the experience outlives it and the app comes back to the foreground, once an eighth of its life is gone. So the life left is always most of it after the app was used, without a new one at each return.
- One that the system ended, or that is gone after its longest life, starts again the next time the app is opened. Until then only the widget is left.
- **A closed app cannot end one on time.** The system gets the end of the content with it: on Android it takes the notification away then, on iOS it only marks it as out of date (`staleDate`). The iOS view must then show neutral text and no elapsed time, and never that nothing is active.

### What is remembered

`liveDisplay.record`, in the encrypted database: the last dose, end and start of the one on show and whether it had a name, and the last dose of the one ended by hand. No name. It is what tells, in a new process, a live display that was ended by hand from one that never was. It is written after the system answered, with one exception: before a content with a name replaces one without, the note already says that there may be a name. If that note cannot be stored, the name is not given to the system. So an app that is killed in between, or that hears of a failure although the change is on the screen, still takes the name off when names are hidden.

A record that cannot be read is read again. Until then nothing starts, since the user may have ended one by hand. One that cannot be understood counts as empty.

### Exports and imports

The answer and the record belong to the device (`SettingKey.ofDevice`). No export has them, so the format of ADR 0040 does not change, and no import touches them, not even a replace: a file must not put a journal on the Lock Screen of a phone whose user said no, or was never asked. An import still follows the rule of ADR 0052 for hidden names.

### The port

`LiveDisplayPort` (`lib/features/surfaces/data/live_display_port.dart`) is the same for both systems: `look`, `askPermission`, `start`, `update`, `end` and `maxLife`. What it demands of an implementation is in its comments; "not allowed" also means that nothing is on the screen, "ended by the user" is only said when that is certain, and `maxLife` has a margin. The states are unsupported, not allowed, on show, nothing, ended by the user, ended by the system and unknown. The results are done, not allowed, refused, gone and failed.

`LiveDisplayPort.forPlatform` gives iOS `LiveActivityChannel` (ADR 0057, The Live Activity) and Android `AndroidLiveDisplay` (ADR 0064). Any other platform gets `NoLiveDisplay`, where nothing is shown and nothing can be asked.

**No test reaches a real one by accident.** `pumpApp` starts the app without a live display, a test that builds `ZadryaApp` itself overrides `liveDisplayPortProvider`, and `test/flutter_test_config.dart` fails any test that calls the channel of a real one without a handler of its own. A port reads every failure as an answer, so nothing else would tell.

### The controller

`LiveDisplayController` (`lib/features/surfaces/application/live_display_controller.dart`) has the discipline of `SurfaceWriter` (ADR 0053, Keeping the file up to date): only while the launch is ready (apart from what a wipe may leave, below), one call at a time, the latest state wins, a burst of 300 ms, 2 seconds for the system to say what is on show, the same waits before a call that failed is tried again, a provider that fails does not end it, no failure is logged, and a stop registered with `workInFlightProvider`. What differs:

- A call the system **refused** is not tried again by a timer, but the next time the app comes back or the content changes. When a renewal is refused the one on show is changed instead, and one the system has already ended is taken off the screen.
- A change that **failed** is followed by an end.
- `askPermission` is called only right after the user turned the live display on, never at a start. After it the reminders are planned again (`ReminderScheduler.planAgain`): on Android it is their permission too, and someone who had refused it with a reminder on would otherwise get none until the next reason to plan. On iOS Live Activities have a permission of their own, so there the new plan changes nothing.

The two classes repeat some code. They were not joined because their steps, their failures and what they remember differ; a third surface should make us think again.

### The wipe

The wipe ends the live display first of the files step (ADR 0043), before the file of the widgets, since anyone can read it on a locked phone. If that fails, or takes more than 10 seconds, the other files are deleted all the same, the wipe stays unfinished and the next start repeats it.

**What a wipe may leave.** The wipe believes the system when it lists none. iOS may list one only later, after the wipe was reported as complete (ADR 0057, What only a phone can confirm): it is then on the Lock Screen, perhaps with a name, and the answer and the record are gone. So the app looks again, and ends what it finds:

- **While no journal is open**: on the welcome screen and at the choice after it, after a wipe in the same process and at a later start. Nothing may be on show then, so it needs no database, key or setting. It looks at once, 3 and 10 seconds after the look before, and each time the app comes back. The screen waits for none of it, and it is one call at a time with those of the journal that is opened next.
- **At every start with a journal, also without an answer.** An absent answer is no proof that nothing was started.
- **An end that fails** is tried at the next of these looks. The user is told nothing more: the app does not know what is there. Someone who wipes and never opens the app again keeps what iOS listed late, until the system takes it off.
- **Not while the start has failed**: there may be a journal, and a wipe that is unfinished ends the live display itself.

## Consequences

- A live display can stay on an iOS Lock Screen after its end, marked as out of date, until the app is opened or the system removes it.
- After a restart of an Android phone, or an update of the app, it is not there until the app is opened, or until the next dose if the native part cannot tell that from a removal by hand.
- An app killed between a start and the note of it, whose live display is then ended by hand before the next start, shows it once more, unless the system says that the user ended it.
- While the launch fails, a live display of an earlier process stays as it is, like the notifications (ADR 0055).
- The native slices have to prove what no test here can: that the system ends it, or marks it, on time, that nothing of the content is in a log, and that `end` leaves nothing on the screen.
