# 26. Journal data layer, settings storage and the device zone

- Status: accepted (decided on 2026-12-11 by delegation from the owner)
- Date: 2026-12-11
- Amended: 2026-12-12 by ADR 0035 (`journal.view`) and 2026-12-23 by ADR 0052 (`privacy.hideSubstanceNames`)

## Context

Phase 4 builds the journal screens on a data layer that reads and writes experiences, ingestions, ratings, timed notes, custom substances and custom units (docs/SPEC.md, "Local data model", "Logging an ingestion", "Experiences", UC-02 to UC-04). ADR 0014 fixes how rows become domain values, ADR 0018 how an ingestion is assigned to an experience and how `experience.sort_at` is derived, and ADR 0021 that the `timezone` database is initialized once at start. The spec leaves open:

- where preferences such as the grouping window ("Confirmed defaults": 12 h, "configurable") are stored;
- how the app learns the device's IANA zone, which Flutter does not expose;
- what happens to an experience left without ingestions before the user confirms (UC-03), and how reads report rows that ADR 0014 skips or changes;
- the value types of ratings, timed notes, custom substances and custom units, and how a companion's name is normalized when entered (ADR 0018 requires it).

## Decision

### Settings

- **Preferences live in the `setting` table** of the encrypted database (key, JSON value), next to `onboarding.completed`. No `shared_preferences`: it is not in the stack, it stores clear text outside the encrypted database, and it would survive a wipe that deletes the database (UC-14) and miss the export (UC-11). The table is already in schema v1, so no migration is needed.
- `SettingsRepository` (`lib/features/settings/data/`) reads and writes typed keys. Each key has a default and a validator; a missing value reads as the default, and a stored value that is not valid JSON of the expected shape (from an import or a bug) also reads as the default, with `SettingSource.invalid`, so the screen can say so and the next write repairs it. A write of an invalid value throws an `ArgumentError` and stores nothing. A database error on a read, a write or a watched stream is a `SettingsStorageException` that keeps only the error's type, as the journal's writes do.
- Keys of this slice:
  - `journal.groupingWindowMinutes`: whole minutes from 0 to 4320 (72 h), default 720 (12 h). A new value only affects new assignments (ADR 0018, Consequences);
  - `privacy.hideSubstanceNames`: `false` by default ("Substance names visible by default"). What may be shown outside the app is not read from this value but decided by ADR 0052, where an invalid one means hidden;
  - `timeline.timeMode`: `"clock"` (default) or `"relative"` ("Timeline": clock time or relative time mode);
  - `journal.view`: `"list"` (default) or `"calendar"` ("Journal": list view and calendar view, switchable). Amended by ADR 0035: the journal list is always the tab's root and the calendar a screen pushed from its app bar, so no screen reads this key; it stays in the schema for a later toggle.

### Time

- **Clock.** `Clock` (`lib/core/time/clock.dart`) is the only source of the current time in the data layer: `now()` is UTC, truncated to whole milliseconds (the precision of the database and of the domain checks). `SystemClock` in the app, `FixedClock` in tests, injected through `clockProvider`.
- **Time zone database.** `initializeTimeZoneDatabase()` (`lib/core/time/time_zones.dart`) loads `package:timezone/data/latest_all.dart` once; calling it again does nothing. `main` calls it before `runApp`, so it runs once at start for the calendar and notifications (ADR 0021).
- **Device zone.** A platform channel, `io.github.zadrya.app/time_zone`, method `currentZoneId`, answers `TimeZone.autoupdatingCurrent.identifier` on iOS (fresh after travel; `TimeZone.current` is cached) and `java.util.TimeZone.getDefault().id` on Android. No new dependency is added: the packages that do this (`flutter_timezone` and similar) are not in the stack, and the native side is two lines. `DeviceTimeZone.current()` returns a `DeviceZone`:
  - the identifier the device reported when it looks like an IANA identifier (`checkZoneId`), even if the `timezone` database does not know it: the calendar then flags the days it touches (ADR 0021) instead of a guess being stored;
  - otherwise, or when the channel is missing or fails, `UTC` with `isFallback` set, so the logging screen can tell the user and offer to pick the zone. The fallback is never silent, and nothing is logged.

### Reads

- **Streams of `JournalRead<T>`.** Every read is a Drift stream of the items and the `ReadProblem`s met while mapping them, so a problem is never dropped: the screens show the items and can tell the user that some rows could not be read.
- **Mapping rules** are ADR 0014's, in `lib/features/journal/data/row_mapping.dart`, with reference cases in `test/fixtures/journal/row_mapping.json`:
  - a row whose identifier (its own, its experience's, its custom unit's) is not a canonical UUIDv7 is skipped (`SkippedRow`, `SkipReason.invalidIdentifier`); identifiers are never lowercased on read;
  - an ingestion whose substance or route is blank is skipped (`blankSubstance`, `blankRoute`);
  - a blank stomach fullness or companion name reads as null;
  - a route that names a dataset route once trimmed and lowercased reads as that route, any other as a custom route;
  - a deviation without the estimate flag sets the flag; a deviation without a dose is dropped and reported (`DeviationDropped`), the only field a read loses;
  - a zone that does not look like an IANA identifier reads as `UTC` and is reported (`ZoneReadAsUtc`);
  - any other row the value types refuse (a blank custom substance name, an instant out of range, an unknown rating) is skipped (`SkipReason.invalidValue`), never a crash.

  A problem carries the table, the row id and the reason, never the row's free text, and nothing is logged.

### Writes

- **One transaction per operation** (`AppDatabase.write`), so a failure leaves the database as it was. SQLite errors become `JournalStorageException` carrying only the error's type: its message could quote a value. Other refusals are typed `JournalException`s: `RecordNotFound` (with the table and the id: an experience, ingestion, rating, note, custom substance or custom unit that is not stored), `IngestionMoved`, `FutureIngestionNotPlanned`, `CustomUnitOfAnotherSubstance`, `CustomUnitInUse` and `CustomSubstanceInUse`. A value the value types refuse is an `ArgumentError`, after the rollback.
- **Logging** (`IngestionRepository.log`) reads, inside the transaction, the ingestions that could be within the grouping window, asks `assignExperience` (with the user's override, if any), creates the experience when the result is `NewExperience`, inserts the ingestion, stores the substance color when one is given, and sets `experience.sort_at` from `experienceSortAt`. A chosen experience that does not exist is refused.
- **Edits** (`IngestionRepository.edit`) go through `reassignExperience`: an edit never moves an ingestion unless the user chooses. The stored row must still be in the experience the screen read it from (`IngestionMoved` otherwise), and `sort_at` is recomputed for both experiences.
- **Planned and future ingestions.** An ingestion that is not planned may not start or end after `Clock.now()` (UC-02: a future time is allowed only as planned). The rule is the domain's `isUnplannedFuture`; the repository refuses with `FutureIngestionNotPlanned`. Turning a planned ingestion into a real one (UC-04) is an edit with `isPlanned` false, so it follows the same rule: the screen sets the time to now when the planned time has not come. The same holds for a time range that is still running (its end after now): it is a future time, so the logging screen must handle it deliberately, either logging it as planned or ending the range at now.
- **Emptied experiences.** An operation that would leave an experience without any ingestion (deleting its last ingestion, or moving it elsewhere) writes nothing and returns `NeedsEmptiedExperienceConfirmation` with the experience's id, unless it is called with `deleteEmptiedExperience: true`; then the experience is deleted in the same transaction, with its ratings and timed notes (cascade). The screen asks first (UC-03), so no experience is deleted silently and no empty experience is left behind. The count uses the stored rows, so a row the mapper skips still keeps its experience.
- **Sort time.** After every add, move or delete, `sort_at` of each experience involved is set to `experienceSortAt` of its readable ingestions (ADR 0018). When none is readable but rows remain, `sort_at` is left as it was rather than guessed.
- **Companions.** A companion's name is normalized when it is entered (`normalizeConsumerName`, in the domain): white space trimmed and collapsed, blank meaning "me" (null), and a name that matches a stored companion ignoring case takes that person's one spelling, so "alex " joins "Alex" (ADR 0018, Dose totals). The rule, and how every reader compares names, is ADR 0038.
- **Custom substances and units.** A custom substance or unit needs a non-blank name and unit (the value types refuse it; a substance or unit nobody can read would show as nothing). A `substanceRef` that is a UUIDv7 must name a stored custom substance. A custom unit used by an ingestion cannot be deleted (`CustomUnitInUse`; the screen archives it instead, ADR 0010), and a custom substance used by an ingestion or a custom unit cannot be deleted (`CustomSubstanceInUse`). Its unit cannot change either (`CustomSubstanceInUse`): the dose per unit of a custom unit is counted in it, so "2 cups" would become another amount. For the same reason a new custom unit of a custom substance says which unit its form showed, and is refused in the transaction when the stored one is another (`CustomSubstanceUnitChanged`). Its name and its description may change: an ingestion refers to it by its id, and shows the new name. An ingestion's custom unit must exist and be a unit of the ingestion's own substance (`CustomUnitOfAnotherSubstance` otherwise), when it is logged and when it is edited: a dose counted in another substance's unit would mean another amount. A custom unit an ingestion counts in keeps its meaning: changing its substance, its unit, its dose per unit or its estimate flag is refused (`CustomUnitInUse`), because every dose already counted in it would silently change; the screen archives it and creates a new unit. Its name may change and it may be archived, which changes no dose. An unused unit can be corrected freely.

### Providers

- `appDatabaseProvider` (`lib/features/onboarding/application/`) gives the database opened by the first launch, and throws a `StateError` until the launch is ready; tests override it with an in-memory database. The repositories, the clock, the device zone and the settings each have a provider, and every read has a stream provider, all generated (ADR 0008).

## Consequences

- Widget tests of journal screens override `appDatabaseProvider` (and `clockProvider`, `deviceTimeZoneProvider` when the time matters); `pumpApp` alone gives a launch with no database.
- Undo (UC-03, 5 s) is the screen's: it keeps the deleted values and writes them back, or delays the delete.
- An import (UC-12) writes rows directly and must lowercase identifiers first (ADR 0014); the data layer here never rewrites them.
- The native time zone handlers are platform channels in `AppDelegate.swift` and `PlatformChannels.kt`; iOS is compiled and tested only in CI (ADR 0003).

## Amendment 2026-12-24: a read that fails is not repeated at once

A table that could not be read was read again without pause: with the settings, custom substance or ingestion table unreadable, the content of the surfaces (ADR 0053) gave thousands of provider updates in 1.5 s. Three behaviors, each reasonable alone, made the loop:

- Riverpod notifies every error, also one equal to the last, and builds the provider that watches it again;
- while it does, it pauses what that provider watches. When nothing else listens to the failed stream, the pause reaches Drift;
- Drift gives a listener that resumes the last rows without a read, but keeps no error: it runs the query again, which fails again.

Riverpod's retries are not the cause (they wait 200 ms, then twice as long each time, up to 6.4 s), nor is disposal, nor the typed errors.

Every read stream therefore goes through `keepReadErrors` (`lib/core/database/read_errors.dart`), in `journalStream` and in `SettingsRepository.watch`: after an error, a pause reaches Drift only once it has lasted 1 s, longer than any rebuild. A pause after rows is as before, so a screen that is not visible still reads nothing. The table is read again when it changes, by Riverpod's retries, and when a listener comes back after a longer pause.

It is at the source and not in each provider that watches, so a new one cannot bring the loop back. A second, steady listener in each consumer would also stop it, but has to be remembered every time. `AppDatabase` cannot do it for every query: the method to override takes a type Drift does not export. So a new repository must use one of the two functions.
