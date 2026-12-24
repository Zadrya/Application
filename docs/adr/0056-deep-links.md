# 56. Deep links

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-23

## Context

The spec names go_router for "Typed routes and deep links from widgets and notifications" (docs/SPEC.md, Architecture and stack). It does not say what a link holds, who may send one, or what happens to a link that arrives while the app starts, during a wipe, or over a form that is half filled in. Until now the router sent every location to `/setup` until the launch was ready, and then to the Journal, so a link that started the app was lost.

This record covers the Dart side. The notifications and Live Activities that send links come in later slices. The iOS widget sends none: a tap on it only opens the app (ADR 0057, The widget).

## Decision

### The link

A link is an `AppLink` (`lib/core/domain/app_link.dart`), a closed set of places:

| Text | Place |
| --- | --- |
| `experience:<id>` | one experience; the id is a canonical UUIDv7 |
| `log-ingestion` | the form that logs an ingestion, empty |

- Anything else is refused: nothing is trimmed, decoded or guessed, and an extra part refuses the whole link. A refused link opens nothing, and the app stays where it is.
- It carries ids only, never a substance, a title or a dose: the text ends up in places the app does not control, such as the extras of a notification.
- It is not a URL and not a location of the router. There is no public URL scheme, so no web page can open a place in the app.
- The reminders have no screen yet, so they have no link. A new place is a new class with its reference cases.

It lives in `lib/core/domain/` because the features that will write links cannot import `lib/navigation/`, which is above them (ADR 0008).

### One way in

`AppLinkInbox.receive` (`lib/navigation/app_link_inbox.dart`) is the only entry point. The native side will give it the text, both when the link starts the app and when the app is running.

Flutter has a way in of its own: the engine hands the address of an Android intent, or a URL opened on iOS, to the router as a location. That would skip the rules above and replace the screens of a tab. The app refuses every such address while it runs (`router.dart`). One that starts the app was already lost, since every start goes through `/setup`.

### While the app starts

One link waits until the tabs are there, and a newer one takes its place. It is dropped, and new ones are refused, as soon as the launch goes anywhere else: the welcome screen, the choice, a failure, or a wipe, whether the user asks for it or a start finishes it. A retry after a failure does not bring it back. A link that waits is only in memory: never on disk, and never in a log.

It is also dropped when the app goes to the background, so that it never opens the next day. The app asks for this at the state `paused`, which it enters only on the way out: the tap that brings it back gives its link after that state, and so does a start. Losing the focus for a moment (the notification shade, the app switcher) drops nothing. Leaving while the app still starts, or for a share sheet or a file picker that covers the app, drops it too.

### Over what is on screen

- **The place is pushed on the tab that is shown**, whichever it is. Back returns to the screen that was there (ADR 0030), with what was typed in it. Switching to the Journal tab first would show the place where it belongs, but would leave the user elsewhere after Back. The price is that an experience can be open under another tab's icon.
- **A place already on top is not opened again.** A second empty form over a half filled one would look like lost input. If the user is editing the experience of the link, the edit stays in front.
- **While something covers the tabs, the link waits** until it closes: the password screens, the wipe, the summary of an import, a dialog, or the interaction warning. They are on the root navigator, and none of them is closed or covered by a link. The interaction warning was moved there for this: nothing may hide a safety warning. A picker that opens another one keeps the link waiting for both. If the wipe is confirmed, the link is dropped.
- **Everything inside a tab is opened over**: its pages, bottom sheets, popup and dropdown menus, the substance picker, the form that edits an ingestion or plans a redose, and the page of licences. Each stays below as it was, and Back returns to it.
- **A screen that writes closes only itself.** A link can open while a form saves or an experience is deleted, and the pop after the write would close the place of the link instead. A screen that leaves after an await uses `LeaveOwnRoute` (`lib/core/widgets/leave_own_route.dart`). A page the router owns cannot be taken from below another one, so it closes when it is shown again, and offers no second save until then.

### An experience that is gone

The link opens the experience screen, which already says that the experience is not in the journal and may have been deleted (ADR 0034). Back leaves it. The link does not check first, since the experience can also be deleted while it is open.

## Consequences

- A link waits behind a dialog for as long as the app stays in front. It is what the user asked for, and Back undoes it.
- The order of the states of the app and of the tap that brings it back is read from the engine and from widget tests, not yet seen on a device: the native slices check it when they send the first link.
- The native side must not put a link in the data of an intent or in a `widgetURL` and expect Flutter to deliver it: it reads the link itself and calls `receive`.
- A link kept by the system can be older than the app that opens it. A place that is renamed or removed is refused, so nothing opens.
