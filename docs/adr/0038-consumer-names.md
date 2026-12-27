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
- **One spelling per person, journal-wide.** The canonical spelling of a person is the cleaned spelling carried by the most rows of the whole journal, counted per row, and on a tie the smallest (by code unit), so it does not depend on the order rows are read in. The repository reads it in one query (`consumer_name` with `COUNT(*)`, grouped by name; `spellingsOf` adds up stored spellings that clean to the same text) and lists it once per person (`watchCompanionNames`, `companionNamesProvider`). That list is the one source: logging and editing store its spelling (`normalizeConsumerName`), and every screen that shows a companion shows it (`journalSpelling`, `companionsWith`): the stats and their consumer picker, the calendar's filter and day sheet, the experience's ingestions, the headers of its totals and the names of its timeline's curves, and the redose choices. A person the list lacks (a read that raced a write) keeps the spelling of the rows at hand, counted the same way (`canonicalSpellings`), and a name nobody has stored yet keeps its own cleaned spelling. The most used spelling is usually the one the user types. The list leaves blank names out.
- **Where it applies.** Logging and editing store the canonical spelling (the repository, as before). The interaction check (ADR 0019), the suggested redose time and the redose choices (ADR 0036), tolerance (ADR 0020), the dose totals of an experience (ADR 0018), the series of its timeline (ADR 0031), the calendar's consumer filter (ADR 0021) and the stats (ADR 0022, ADR 0033) compare and group consumers by `sameConsumer`, never by exact text. The shared `companionNamesProvider` lists one spelling per person: `spellingsOf` over the per-row counts of each stored name (`COUNT(*)` grouped by `consumer_name`), as in the rule above.
- **Stored data is never rewritten.** Rows keep the spelling they were stored with; the rule is applied when names are compared, grouped or shown. A row is written with the canonical spelling only when the user saves it (a log or an edit).

## Consequences

- The name the logging check uses always matches the stored rows of that person, whatever spelling they were stored with, so an older or imported spelling never hides an ingestion from the check (fail closed, ADR 0019).
- The UC-12 import can write names as they come: they join the right person when read.
- The canonical spelling follows the counts: when new rows make another spelling the most used, the spelling shown and stored for new rows changes. That is accepted: the person stays the same (`sameConsumer`), and stored rows are never rewritten, so no data changes silently. The other choice, a fixed rule such as the smallest spelling, would keep showing a spelling the user rarely types.
- A companion who really is two people differing only in case ("Sam" and "SAM") is one person to the app; the user can tell them apart with any other letter.
- ADR 0018 ("consumers compare exactly as stored"), ADR 0020 ("names are compared exactly") and ADR 0033 (the stats' own fold) now follow this rule.
