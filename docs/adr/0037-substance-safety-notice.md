# 37. A notice that nothing is known to be safe, next to every summary

- Status: accepted (decided by the owner, 2026-12-12)
- Date: 2026-12-12

## Context

The substance page shows the summary of the active dataset as PsychonautWiki writes it (docs/adr/0025-catalog-search-and-substance-screens.md). Some summaries call a substance safe: the 1P-LSD summary, for example, says it is "similarly safe" to LSD. The app's own rule is that missing data or "no known interaction" is never presented as safe (ADR 0019, ADR 0025), but the summary is third-party text the app does not write. The dataset is adapted under CC BY-SA 4.0, so the text could be edited in the Data pipeline, but rewording summaries one by one is review work with no end, and a changed summary is no longer PsychonautWiki's wording.

## Decision

- The summary stays as PsychonautWiki writes it.
- Every substance page shows a fixed notice right after the summary (or after the note that there is none): "No substance, dose or combination is known to be safe. The summary is PsychonautWiki's text, shown as written there." (Spanish: "No se sabe de ninguna sustancia, dosis ni combinación que sea segura. El resumen es el texto de PsychonautWiki, tal como está escrito allí.") It is short and states a fact, with no warning color or alarm wording.
- The notice is an outlined box with an information icon, in the text colors of the page (no new color pair). The icon is decorative and left out of the semantics, and the box is read as one sentence. It wraps at any text size.
- Amended 2026-12-26: the notice begins with "Not medical advice." ("No es consejo médico."), which the spec asks for on substance pages (docs/SPEC.md, "Legal notice"; ADR 0067).

## Consequences

- A summary that calls a substance safe is still shown, next to a notice that says otherwise; the reader sees both.
- The notice is the same on every page, whatever the summary says, so the app makes no judgment on individual summaries and needs no list of them to maintain.
- The substance page goldens include the notice.
