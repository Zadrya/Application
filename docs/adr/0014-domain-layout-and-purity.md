# 14. Domain layout, purity and coverage

- Status: accepted (decided on 2026-12-02 by delegation from the owner)
- Date: 2026-12-02

## Context

The spec ("Architecture and stack") puts all the harm reduction logic in a pure Dart domain, testable without a device, and asks that every curve, tolerance and interaction formula be tested against reference cases ("Quality, testing and CI/CD"). Phase 3 builds that domain in parallel slices, so they need one agreed layout, shared value types to build on, and checks that keep the domain pure and well tested. The spec does not say where each area lives, how purity is enforced, or how high domain coverage must be beyond the 85 % shared with data.

## Decision

- **Layout.** Each area lives under the feature that shows it:
  - `lib/features/journal/domain/`: the value types (`models/`: `Ingestion`, `Experience`, `IngestionRoute`), experience grouping and calendar aggregation;
  - `lib/features/substances/domain/`: dose classification and mass units, the curve model, the interaction engine, tolerance and cross-tolerance;
  - `lib/features/stats/domain/`: stats.

  A domain area may import another feature's domain (substances read `Ingestion`, journal reads the dataset's `AdministrationRoute`). Pure code shared by several features and not owned by one goes in `lib/core/domain/`.
- **Purity.** `tool/check-domain-purity.sh`, in `make lint`, allows a file under `lib/**/domain/**` to import, export or include only `dart:async`, `dart:collection`, `dart:convert`, `dart:core`, `dart:math` and `dart:typed_data`; the packages `meta` and `cryptography`; of `timezone` (which the calendar slice adds as a dependency), only `timezone.dart` and `data/*`, because `standalone.dart` imports `dart:io`; and other `domain` files of the app, by package or relative URI, after resolving `.` and `..`. Same-package imports are limited to domain files so the rule holds transitively: a domain file cannot reach Flutter through `lib/core`. Conditional imports and exports are refused whatever the condition. The directives are tokenized (`tool/check_domain_purity.py`), not grepped, and a directive whose URI cannot be read fails. Only packages the domain needs today are listed; adding one (`collection`, for example) is a reviewed change to the script, like the dependency allowlists.
- **Coverage.** `tool/check-coverage.sh` gates each layer on its own: 95 % of the lines of `lib/**/domain/**` and 85 % of `lib/**/data/**` (the spec's minimum). When a layer fails, it lists the files below its minimum, sorted. Percentages are rounded down, so a failing layer never shows its minimum.
- **Reference cases.** Every domain rule has at least one case in `test/fixtures/<area>/`, with its input, expected output and source (a spec line, a schema constraint, an ADR or a worked example), read by the tests. `test/fixtures/README.md` describes the format.
- **Value types.** Plain immutable Dart classes with `==` and `hashCode`, no freezed: the domain has no freezed code yet, and the build step and generated files are not worth it for a few types. They mirror schema v1 (`lib/core/database/tables.dart`) field for field, including `stomach` and `notes` of `ingestion` and `location_text` and `notes` of `experience`, so the data layer's mapper loses no field. Instants are `DateTime` in UTC with millisecond precision, the precision of the database, and the IANA zone is a separate string (`zoneId`, the column `tz`). Constructors throw an `ArgumentError` naming the field for what schema v1 refuses, and also, as the more conservative choice:
  - an identifier that is not a canonical lowercase UUIDv7, as `UuidV7` writes them;
  - an estimate deviation without `isEstimate` or without a dose (a deviation of nothing has no meaning);
  - a non-finite dose or deviation;
  - a zone that does not look like an IANA identifier;
  - a blank substance, stomach fullness or companion name (null means "not given" and "me"; an empty string would blur both).
- **Routes.** `IngestionRoute` is either a `DatasetRoute` of the dataset's `AdministrationRoute` or a `CustomRoute` with any other non-blank name. `IngestionRoute.parse` turns the stored text back into the same route. A custom route cannot take a dataset route's name, even in another case or with spaces around it ("Oral", " oral "), so the text never changes meaning and a dataset route never loses its doses and durations behind a custom one.
- **Reading rows the types refuse.** Schema v1 accepts some rows the constructors refuse, for example from an import. The data layer's mapper keeps them readable with these rules, tested in its slice:
  - identifiers are canonicalized where they enter, not on every read: SQLite compares text case-sensitively, so an identifier lowercased only in memory would make an update miss the original row or an upsert duplicate it. The import lowercases identifiers before it writes (UC-12), and a migration that meets an uppercase identifier rewrites it in place, in the row and in every row that refers to it, in one transaction. A row whose identifier is still not a UUIDv7, or whose substance or route is blank, is skipped and reported, never a crash;
  - a blank stomach fullness or companion name becomes null ("not given", "me");
  - a route is trimmed and lowercased when that names a dataset route, and is otherwise kept as a custom route;
  - a deviation without the estimate flag sets the flag, since a deviation only describes an estimate; a deviation without a dose is dropped;
  - a zone that does not look like an IANA identifier is read as `UTC` and reported.

## Consequences

- A Flutter, `dart:io` or networking import in the domain fails `make lint` before review, and so does a domain file that imports the data, application or presentation layer.
- A domain slice with untested branches fails `make ci` even when data coverage is high; the gate names the files to fix.
- The mapper rules above change some stored values when they are read back (a flag set, a blank name read as null). Writing the value back stores the normalized form, which the constructors accept.
- Planned ingestions in the future (UC-02) need the current time, so that rule belongs to the logging use case, not to the constructor.
