# 23. Affected tests before each commit

- Status: accepted (approved by the owner on 2026-12-11)
- Date: 2026-12-11

## Context

The build prompt's verification loop defines the check before every commit as "format, analysis, affected tests", and `make ci` before every pull request as everything CI runs. The `pre-commit` hook ran `make check`, which ran the whole Flutter suite (about 6 minutes on the owner's machine) on every commit, however small. The spec does not say how to choose the affected tests, and choosing too few would let a broken test reach a pull request unnoticed.

## Decision

- `make check-fast` is `make check` (lint, licenses, script tests, license and font pins) with only the affected Flutter tests (`make test-affected`, `tool/test-affected.sh`), and the `pre-commit` hook runs it. `make check`, `make ci` and the CI `test` job are unchanged: they run the full suite with coverage, and goldens in CI and `make goldens`.
- The changes are every tracked file that differs from `HEAD`, staged or not, because the tests run on the working tree. A rename counts both paths. Untracked files are not part of a commit and do not count.
- `tool/affected-tests.py` maps them conservatively. A Dart file under `lib/`, `test/`, `integration_test/` or `tool/` selects the tests that depend on it through import, export and part directives, transitively, with conditional imports and relative URIs. When that closure reaches a `flutter_test_config.dart` (Flutter compiles it into every test below its directory without an import, and the root one imports the theme) or another Dart file under `test/` that no file imports, every test runs. Otherwise this is exact for Dart code, since Flutter has no reflection. A golden image selects the tests in its directory. A non-Dart file whose path starts a string literal in a test (a test that reads a Swift file) selects that test. Documentation, workflows, scripts, hooks, native files no test reads and integration tests select nothing, unless a test could reach them without spelling their path: a string literal that is one of their parent directories, a path interpolated into one, or a walk from the repository root (`Directory.current`, `Directory('.')`, `Platform.script`); then every test runs. A plain `Directory(` is not enough, since every use today is on a temporary directory.
- Everything that can change every result runs the whole suite: the package and analyzer configuration, the test configuration and shared helpers directly in `test/`, the `Makefile`, the Flutter pin, `lib/l10n/`, any `*.g.dart`, `assets/`, `test/fixtures/` and `drift_schemas/`. So does any file the rules do not understand, a shared helper that reads the file, and any failure of the selection itself.
- `git commit --amend` compares with the commit being amended, so only the changes added by the amendment select tests: the earlier changes of that commit were checked when it was made. A commit made with `--no-verify` or `LEFTHOOK_EXCLUDE=check` was not, so run `make check` before amending it or opening its pull request.
- When the only affected tests are golden tests on a Mac, where `make` excludes the `golden` tag, Flutter reports "no tests ran" (exit 79); the selection treats that as a pass. The full run keeps it as an error.

## Consequences

- A commit that touches one feature runs that feature's tests in seconds, and a commit of documentation runs no Flutter test.
- A test that depends on a file without importing it or naming its path (a computed path, a directory listing) is invisible to the selection. Such inputs belong in the global list in `tool/affected-tests.py`; the full suite in `make ci` and in CI still catches anything the selection missed, before any merge.
- The coverage gate is not part of the pre-commit check: it needs the full suite and stays in `make ci` and CI.
