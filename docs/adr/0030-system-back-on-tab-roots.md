# 30. System Back on the root of a tab

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

Each of the five tabs is a `StatefulShellRoute` branch with its own navigator (ADR 0008). System Back (the Android key, the three-button bar or the predictive back gesture) on a page inside a tab already pops that page: go_router's `popRoute` tries the active branch navigator before the root one. On the root of a tab, though, nothing could pop, so go_router returned false and Android closed the app, from any tab. A report of "Back from a substance page closed the app" on the emulator could not be reproduced on a detail page in widget tests, but it is exactly what happens on the root of the Substances tab.

The spec says nothing about Back. Android's navigation principles (developer.android.com/guide/navigation/principles, "Fixed start destination") say the start destination is the first screen of the app and also the last one the user sees before Back returns to the launcher; the Navigation component and `NavigationUI` do this for bottom navigation by default. go_router has no built-in rule for it.

Older Material guidance for bottom navigation (Material Design 2) said the system Back button should not navigate between bottom navigation destinations, which is the behavior the app had: Back on any tab root left the app. That option was rejected because it is the one that produced the report: from four of the five tabs, a single Back closes the app without warning, whereas Android's current principles, and the Navigation component that implements them, return to the start destination first. Leaving takes one more Back, which costs little; closing by surprise in the middle of a session costs more.

## Decision

- Back on the root of any tab other than Journal shows the Journal tab, the start destination. Back on the root of Journal leaves the app.
- Back inside a tab is unchanged: it pops that tab's own pages first, one at a time, and only then reaches the tab root.
- Going to Journal keeps the stack of the tab that was left, like tapping the Journal destination does.
- `AppShell` implements it with one `PopScope` whose `canPop` is true only on Journal. Because the shell's route then refuses the pop, the framework tells Android that it handles Back (`SystemNavigator.setFrameworkHandlesBack(true)`), which keeps the predictive back gesture from closing the app.

## Consequences

- The app no longer closes by surprise from a secondary tab, which also avoids losing the place of someone using it during a session.
- Leaving the app from a secondary tab takes one more Back. Android does not show the "back to home" predictive animation on those tab roots, because the app, not the system, handles that Back.
- `test/navigation/system_back_test.dart` checks these rules on Android: Back on a tab root, on pages inside the Substances and Journal tabs, on the interaction checker, and over a dialog or a bottom sheet, with the plain Back or the predictive back gesture (not both for every case), and what the app reports to the platform. It runs in widget tests only; no emulator test covers it.
