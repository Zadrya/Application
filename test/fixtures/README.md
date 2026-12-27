# Test fixtures

Inputs the tests read from files, one directory per area. `docs/domain-rules.md` traces each domain rule to its source, its code and the cases that pin it.

- `dataset/`: the vendored schema fixtures of Zadrya/Data (`schema/`: valid and invalid manifests and substance files, and `invalid-cases.json`), the signature vectors (see its README), and `update_schedule.json`, when the start-up update check is due, `fallback_notice.json`, what Settings says when a start set a download aside, and `update_check.json`, which release is downloaded, what its manifest may refuse and what each refusal is called (ADR 0046).
- `backup/`: the export format (ADR 0039, ADR 0040), written by `tool/backup-vectors.py` (development only, not run in CI; its docstring has the command) with libraries independent of the app, argon2-cffi and pyca/cryptography, and checked there against Python's `jsonschema`:
  - `argon2id_vectors.json`: RFC 9106 section 5.3 (Argon2id) and the export parameters, including an NFC and an NFD spelling of one password;
  - `aes_gcm_vectors.json`: the AES-256 test cases 13 to 18 of the McGrew and Viega GCM specification;
  - `container_vectors.json`: complete `.zadrya` files, valid (password, salt, nonce, parameters, key, JSON, gzip bytes and file) and invalid (one change each, with the refusal a reader gives);
  - `password_strength.json`: the export password minimum and the strength meter's levels, a few exact estimates and the thresholds (ADR 0039, ADR 0047); written by hand, not by the script;
  - `detection_cases.json`, written by hand: what the import takes a file for, what it then reads or refuses, and the password attempts (ADR 0048);
  - `merge_cases.json`, written by hand: the plan of a merge or a replace, for a journal on the device and a file (ADR 0041), and when the answers about planned doses still hold (ADR 0050);
  - `export_file_names.json`: the name of an export file (ADR 0045); written by hand, not by the script;
  - `samples/`: sample exports for `docs/export/zadrya-export-v1.schema.json`, valid, invalid and refused; `samples.json` lists each with its `source`, for an invalid one the `path` and `keyword` of its one violation, and for a refused one (accepted by the schema, refused by a rule of ADR 0040 a schema cannot state) the refusal it `expect`s and its `path`.

  Run the script again after a change to the schema or the format, and commit its output with the change.
- `database/`: `encrypted_file.json`, a small encrypted database that pins the format on disk (ADR 0061); never written again to make a test pass.
- `onboarding/`: `initialization_cases.json`, the UC-01 first launch, its recovery and the import that ends it (ADR 0013, ADR 0015, ADR 0051), and `wipe_cases.json`, the UC-14 wipe and its confirmation word (ADR 0043), also of a database that cannot be read (ADR 0061).
- `journal/`:
  - `value_types.json`: the `Ingestion`, `Experience`, `ShulginRating`, `TimedNote`, `CustomSubstance` and `CustomUnit` value types;
  - `experience_grouping.json`: automatic assignment to an experience, reassignment after an edit, sort time and dose totals per experience (ADR 0018);
  - `experience_zone.json`: the zone an experience's clock times are shown in (ADR 0034);
  - `calendar.json`: the month grid, time zones, midnight crossings and DST changes (ADR 0021);
  - `calendar_screen.json`: the end of activity the calendar screen passes to the aggregation, and the dots of a day (ADR 0021, ADR 0032);
  - `logging_rules.json`: a future time only as planned (ADR 0026);
  - `consumer_names.json`: the one consumer name rule: who a name means, its one spelling and the companions list (ADR 0038);
  - `logging_inputs.json`: the logging form's dose field, routes and units offered and started with, and custom unit conversion (ADR 0027);
  - `custom_substance_input.json`: the texts of the user's own substances, and the names already taken (ADR 0067);
  - `redose_plan.json`: the redose choices of an experience, the suggested time of a planned redose, and marking a planned dose as taken (ADR 0036);
  - `row_mapping.json`: reading schema v1 rows into the value types, and the problems reported (ADR 0014, ADR 0026).
  - `timeline.json`: the timeline layout: series, custom unit doses, window, scale, peak time, drag reading and axis ticks (ADR 0031).
- `journal_list/`: `journal_list.json`, the journal list's order, what a card shows and the search (ADR 0035).
- `substances/`:
  - `catalog_search.json`: the catalog search and its class filter (ADR 0025);
  - `dose_classification.json` and `mass_units.json`: dose classes and mass unit conversion (ADR 0016);
  - `dose_text.json`: the one rule for reading a typed dose and showing a stored one, shared by the logging form and the custom unit form (ADR 0027, ADR 0029);
  - `dose_table.json`: the dose table of a substance page, consistent with the dose classes (ADR 0016, ADR 0025);
  - `effect_duration.json`: how long effects last, and whether that is their end or only a lower bound (ADR 0017);
  - `intensity_curve.json`: the curve model, its readings, the redose time and the end of effects (ADR 0017);
  - `substance_colors.json`: the color family of a substance, the shade it gets, and what a stored color says (ADR 0066);
  - `tolerance/tolerance_cases.json`: tolerance and cross-tolerance (ADR 0020);
  - `interactions/`: `pairs.json` (one pair), `logging_check.json` (the check on logging and its window) and `matrix.json` (the manual checker), ADR 0019, and `substance_interactions.json` (the interactions of a substance page, ADR 0025).
- `guides/`: `guide_catalog.json`, the guide catalog format and the comparison of two languages (ADR 0028).
- `settings/`: `settings_rules.json`, the grouping window choices and the custom unit input (ADR 0029).
- `surfaces/`: `name_visibility.json`, when substance names may be shown outside the app (ADR 0052), `surface_content.json`, what a widget, the Live Activity and the ongoing notification show, and `surface_content_file.json`, the vectors of the file they read and of how its curve is drawn, for the Dart, Swift and Kotlin readers (ADR 0053); bytes a JSON reader could drop from `file` stand before it, as numbers, in `leadingBytes`; `surface_file_steps.json`, when that file is written, deleted or left (ADR 0053); `live_display_steps.json`, when the live display starts, changes and ends (ADR 0062).
- `backup/pwj/`: PsychonautWiki Journal v11.11 export files, the input of the UC-01 and UC-12 import. They are input files, not reference cases: `tool/pwj_fixtures.py` writes them byte for byte as v11.11 would (`python3 -I tool/pwj_fixtures.py --check`, in `make test-scripts`, keeps them in step), `cases.json` gives each file what it shows, its expected counts and its `source` (the upstream file it follows), and `test/features/backup/pwj_export_fixtures_test.dart` checks every file against `docs/pwj-export-format.md`. `edited-values.json` holds values v11.11 reads but never writes, one per import rule. `backup/pwj_mapping.json` holds the reference cases of the import itself: the shape check, the reading refusals, the ids (of the generator and of mapped records), each fixture's counts once mapped and the mapping rules (ADR 0042), read by the tests in `test/features/backup/domain/pwj/`.
- `links/`: `app_links.json`, the text of a link into the app and what is refused (ADR 0056).
- `reminders/`: `reminder.json`, the schedule and parameters of each kind of reminder, `planner.json`, the notifications planned from them (ADR 0054), and `reminder_choices.json`, what the reminder screens offer and show (ADR 0063).
- `stats/`: `periods.json` (the periods and their bars), `substance_stats.json` (frequency and totals) and `dose_history.json` (the history with time between doses), ADR 0022.

## Reference cases for domain rules

Every rule of the domain (`lib/**/domain/**`) has at least one reference case here, written before the code it checks (docs/adr/0014-domain-layout-and-purity.md). Each slice adds its cases to the file of its area, or a new file next to it.

A case file is JSON with a `$comment` that names the code under test and explains the fields, and a list of cases. Each case has:

- `name`: what the case shows, in a few words; the test uses it in its own name;
- the input: the values the code receives, written out, or a `change` applied to a shared `base` when many cases differ in one field;
- the expected output: `expect`, the exact value or verdict, with the tolerance next to it when the result is a real number;
- `source`: where the expectation comes from, one of
  - a spec line: `docs/SPEC.md, <section>: <quoted words>`;
  - a schema constraint: `schema v1: <the CHECK>`;
  - an ADR: `docs/adr/<file>: <the decision>`;
  - a worked example: the calculation by hand in the case's `$comment`, or a published reference (an article, PsychonautWiki Journal v11.11 with the file and function), so a reviewer can redo it without the code.

A case that comes from a decision rather than the spec cites the ADR that made it. When a rule changes, change its cases and their source in the same commit as the code.

`test/fixtures/journal/value_types.json` shows the format.
