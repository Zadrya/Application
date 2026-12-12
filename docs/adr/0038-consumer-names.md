# 38. One consumer name rule

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

An ingestion belongs to the user (`consumer_name` null) or to a companion, by name (docs/SPEC.md, Local data model). ADR 0018 assumed names compare exactly because the data layer normalizes a name when it is entered (ADR 0026, `normalizeConsumerName`). That holds only for names written by this app since that rule existed. Rows stored with another spelling ("alex", " Alex", a blank name from an import) did not match: the logging form folded the typed name onto one stored spelling and the interaction check then compared it exactly, so the ingestions of "alex" were not checked when "Alex" logged; the shared companions list kept every raw spelling and blank names; the stats folded names their own way. UC-12 will import raw names, which makes the gap wider. The spec does not settle how names compare.

## Decision

One rule, in `lib/features/journal/domain/consumer_names.dart`, used everywhere a consumer is compared, grouped or listed:

- **Clean.** A name is trimmed and every run of white space becomes one space (`cleanConsumerName`).
- **Blank is the user.** A null, empty or blank name is the user ("you"), never a companion.
- **Who a name means.** Two names are the same consumer when their cleaned forms match ignoring case (`consumerKey`, `sameConsumer`; Dart's `toLowerCase`, so letters beyond ASCII fold too). Nothing else is folded: "Alex" and "Alexa", or "Álex" and "Alex", stay two people, because merging different people would add one person's doses to another's.
- **One spelling per person.** The canonical spelling is the smallest (by code unit) cleaned spelling among the stored names of that person, so it does not depend on the order rows are read in; a name nobody has stored yet keeps its own cleaned spelling (`normalizeConsumerName`). The companions list (`companionsOf`) shows that spelling once per person and leaves blank names out.
- **Where it applies.** Logging and editing store the canonical spelling (the repository, as before). The interaction check (ADR 0019), the suggested redose time and the redose choices (ADR 0036), tolerance (ADR 0020), the dose totals of an experience (ADR 0018), the calendar's consumer filter (ADR 0021) and the stats (ADR 0022, ADR 0033) compare and group consumers by `sameConsumer`, never by exact text. The shared `companionNamesProvider` lists `companionsOf`.
- **Stored data is never rewritten.** Rows keep the spelling they were stored with; the rule is applied when names are compared, grouped or shown. A row is written with the canonical spelling only when the user saves it (a log or an edit).

## Consequences

- The name the logging check uses always matches the stored rows of that person, whatever spelling they were stored with, so an older or imported spelling never hides an ingestion from the check (fail closed, ADR 0019).
- The UC-12 import can write names as they come: they join the right person when read.
- A companion who really is two people differing only in case ("Sam" and "SAM") is one person to the app; the user can tell them apart with any other letter.
- ADR 0018 ("consumers compare exactly as stored"), ADR 0020 ("names are compared exactly") and ADR 0033 (the stats' own fold) now follow this rule.
