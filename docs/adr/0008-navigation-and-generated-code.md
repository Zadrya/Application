# 8. Navigation layout and committed generated code

- Status: accepted
- Date: 2026-11-28

## Context

The spec ("Architecture and stack") names go_router with typed routes and Riverpod with code generation, and the folders `lib/features/<feature>/{presentation,application,domain,data}` plus `lib/core`, where each layer only uses the one below it. Three points are not covered:

- The router composes the root screen of every feature, but `lib/core` is shared code that must not depend on any feature.
- go_router_builder, riverpod_generator and gen-l10n write Dart files that the rest of the code imports. They can be committed or generated before every analysis, test and build.
- What selecting the tab that is already selected does.

## Decision

- **`lib/navigation/`** holds the typed routes (`routes.dart`), the router provider (`router.dart`) and the tab scaffold (`app_shell.dart`). It sits above `lib/features/`: `lib/app.dart` uses it, it uses the features' `presentation/` layers, and nothing below imports it. The five tabs are one `StatefulShellRoute.indexedStack` with a branch, and so a navigator, per tab, so each tab keeps its stack and widget state while another is shown.
- **Generated code is committed**: `lib/l10n/generated/` and every `*.g.dart`. `make generated` (part of `make lint`, so of the `lint` CI job) reruns gen-l10n and `build_runner build` and fails when the output differs from the committed files or is untracked. Generated files are excluded from analysis and from the hard-coded string check.
- **Selecting the current tab** does nothing for now. go_router's `initialLocation` only resets routes it owns, and no tab has sub-routes yet; Phase 4 decides it together with the first detail screens. (Amended 2026-12-27: it goes back to the tab's first page, closing what is open above it. A form (a dose, a custom unit, a substance of the user's own, a reminder), an import, an export, or the interaction checker once something was entered stays open, `HoldsTab`: the bar is close to its buttons, and a slip would lose what was typed. Back still leaves those.)

## Consequences

- Analysis, tests and builds need no generation step, so every CI job and a fresh clone work after `pub get`, and reviewers see the generated diff in the pull request.
- Changing an ARB file, a route or a provider needs `make generated` and a commit of its output; forgetting it fails the `lint` job, not a build later.
- Generator upgrades show up as diffs in generated files, reviewed like any other change.
