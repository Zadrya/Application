# SPDX-License-Identifier: GPL-3.0-or-later
"""Select the Flutter tests affected by a set of changed files, for the
pre-commit check (`make check-fast`, see CLAUDE.md). CI and `make check`
always run the full suite; this only decides what the fast local check runs.

Usage: affected-tests.py < paths, where paths are repository-relative and
separated by NUL characters (`git diff -z --name-only`). Run it from the
repository root. It prints `all` when the whole suite must run, otherwise
the affected test files, one per line (nothing at all when no test is
affected). The reason for each changed file goes to standard error.

The rules, in order, for each changed path:
1. Global inputs run every test: the package and analyzer configuration
   (pubspec.yaml, pubspec.lock, analysis_options.yaml, dart_test.yaml, ...),
   the Makefile, the Flutter pin, the l10n sources and output (lib/l10n/),
   any generated `*.g.dart`, the assets, the shared fixtures
   (test/fixtures/), the Drift schema dumps, every Dart file directly in
   test/ that is not a test (pump_app.dart, ...) and every
   flutter_test_config.dart at any depth.
2. A Dart file under lib/, test/, integration_test/ or tool/ runs the tests
   (`test/**/*_test.dart`) that depend on it, directly or transitively,
   through import, export and part directives, including conditional imports.
   A test file runs itself. When that closure reaches a flutter_test_config.dart
   (Flutter compiles it into every test below its directory, without an
   import) or any other Dart file under test/ that is not a test and that no
   file imports, every test runs. Nothing else can reach a test: Flutter has
   no reflection, and generated code is covered by rule 1.
3. A golden image (a .png in a `goldens/` directory under test/) runs the
   tests in that directory, which are the only ones that compare against it.
4. Any other file whose path starts a string literal in a Dart file under
   test/ (tests that read 'ios/Runner/BackupExclusion.swift', for example)
   runs the tests that do, or every test when a shared helper does. A path
   only named in a comment does not count.
5. Documentation and files no Flutter test reads (docs, Markdown, workflows,
   scripts, hooks, native android/ and ios/ files, integration tests) run
   nothing, unless a Dart file under test/ could still reach them without
   spelling their path: a string literal that starts with one of their parent
   directories ('ios/Runner'), interpolates a path into one ('$root/ios/'),
   or a walk from the repository root (Directory.current, Directory('.'),
   Platform.script). Then every test runs.
6. Anything else is not understood, so every test runs.
"""

from __future__ import annotations

import os
import re
import sys
from collections import deque

# Rule 1: files and directories that can change the result of any test.
GLOBAL_FILES = {
    ".fvmrc",
    ".metadata",
    "Makefile",
    "analysis_options.yaml",
    "build.yaml",
    "dart_test.yaml",
    "l10n.yaml",
    "pubspec.lock",
    "pubspec.yaml",
    "pubspec_overrides.yaml",
    "tool/flutter-sdk.lock",
}
GLOBAL_DIRS = ("assets/", "drift_schemas/", "lib/l10n/", "test/fixtures/")

# Rule 2: the Dart sources whose import graph is read.
GRAPH_ROOTS = ("lib", "test", "integration_test", "tool")

# Rule 5: what no Flutter unit or widget test reads (unless rule 4 says so).
NO_TEST_FILES = {
    ".commitlintrc.yml",
    ".gitignore",
    ".markdownlint-cli2.yaml",
    ".yamllint.yml",
    "LICENSE",
    "NOTICE",
    "REUSE.toml",
    "lefthook.yml",
}
NO_TEST_DIRS = (
    ".claude/",
    ".github/",
    ".lefthook/",
    "LICENSES/",
    "android/",
    "design/",
    "docs/",
    "integration_test/",
    "ios/",
    "scripts/",
    "tool/",
)

# import, export and part directives (not `part of`), up to their semicolon,
# across lines; every quoted URI in one counts, so conditional imports
# (`import 'a.dart' if (dart.library.io) 'b.dart';`) give both files.
DIRECTIVE = re.compile(
    r"""^[ \t]*(?:import|export|part(?![ \t\r\n]+of\b))\b((?:'[^'\n]*'|"[^"\n]*"|[^;'"])*);""",
    re.MULTILINE,
)
URI = re.compile(r"""'([^'\n]*)'|"([^"\n]*)\"""")


class Unsure(Exception):
    """The mapping cannot be trusted, so every test must run."""


def package_name() -> str:
    try:
        with open("pubspec.yaml", encoding="utf-8") as pubspec:
            for line in pubspec:
                match = re.match(r"name:\s*([A-Za-z_][A-Za-z0-9_]*)\s*$", line)
                if match:
                    return match.group(1)
    except OSError as error:
        raise Unsure(f"cannot read pubspec.yaml: {error}") from error
    raise Unsure("pubspec.yaml has no package name")


def dart_files() -> list[str]:
    found = []
    for root in GRAPH_ROOTS:
        for directory, subdirectories, files in os.walk(root):
            subdirectories[:] = sorted(
                d for d in subdirectories if not d.startswith(".") and d != "build"
            )
            found.extend(
                os.path.join(directory, name).replace(os.sep, "/")
                for name in sorted(files)
                if name.endswith(".dart")
            )
    return found


def resolve(uri: str, source: str, package: str) -> str | None:
    """The repository path a URI in `source` points to, or None outside it."""
    prefix = f"package:{package}/"
    if uri.startswith(prefix):
        return os.path.normpath("lib/" + uri[len(prefix) :]).replace(os.sep, "/")
    if ":" in uri:  # dart:, another package, or an absolute URI
        return None
    return os.path.normpath(os.path.join(os.path.dirname(source), uri)).replace(
        os.sep, "/"
    )


def dependents_graph(files: list[str], package: str) -> dict[str, set[str]]:
    """For each path, the Dart files that import, export or include it."""
    dependents: dict[str, set[str]] = {}
    for source in files:
        try:
            with open(source, encoding="utf-8") as handle:
                text = handle.read()
        except (OSError, UnicodeDecodeError) as error:
            raise Unsure(f"cannot read {source}: {error}") from error
        for directive in DIRECTIVE.finditer(text):
            for single, double in URI.findall(directive.group(1)):
                target = resolve(single or double, source, package)
                if target is not None:
                    dependents.setdefault(target, set()).add(source)
    return dependents


def is_test(path: str) -> bool:
    return path.startswith("test/") and path.endswith("_test.dart")


TEST_CONFIG = "flutter_test_config.dart"


def is_shared_test_helper(path: str) -> bool:
    return path.startswith("test/") and (
        os.path.basename(path) == TEST_CONFIG
        or (path.count("/") == 1 and path.endswith(".dart") and not is_test(path))
    )


def affected_by_dart(path: str, dependents: dict[str, set[str]]) -> set[str] | None:
    """The tests that depend on `path`, or None for every test when the
    closure reaches a Dart file under test/ that Flutter loads without an
    import (a flutter_test_config.dart) or that nothing imports."""
    seen = {path}
    queue = deque([path])
    while queue:
        for dependent in dependents.get(queue.popleft(), ()):
            if dependent not in seen:
                seen.add(dependent)
                queue.append(dependent)
    for reached in sorted(seen):
        if (
            reached.startswith("test/")
            and not is_test(reached)
            and (os.path.basename(reached) == TEST_CONFIG or not dependents.get(reached))
        ):
            note(path, f"reaches {reached}, which no test imports")
            return None
    return {p for p in seen if is_test(p) and os.path.isfile(p)}


# A walk that starts at the repository root can reach any file.
ROOT_WALK = re.compile(
    r"""Directory\.current|Platform\.script|Directory\(\s*(?:'\.?/?'|"\.?/?")\s*\)"""
)


def may_reach(path: str, test_sources: dict[str, str]) -> str | None:
    """A Dart file under test/ that could read `path` without spelling it."""
    parents = []
    directory = os.path.dirname(path)
    while directory:
        parents.append(directory)
        directory = os.path.dirname(directory)
    patterns = [ROOT_WALK]
    for parent in parents:
        escaped = re.escape(parent)
        # The directory itself ('ios/Runner', 'ios/Runner/', 'ios/$name').
        patterns.append(re.compile(r"""['"]""" + escaped + r"""/?(?:['"]|\$)"""))
        # A path built into it ('$root/ios/Runner/X.swift').
        patterns.append(
            re.compile(r"""['"][^'"\n]*\$[^'"\n]*/""" + escaped + r"""['"/$]""")
        )
    for source, text in sorted(test_sources.items()):
        if any(pattern.search(text) for pattern in patterns):
            return source
    return None


def mentions(path: str, test_sources: dict[str, str]) -> set[str]:
    """The Dart files under test/ with a string literal that starts with the
    path, as in File('ios/Runner/BackupExclusion.swift'); a path named only in
    a comment does not count."""
    literal = re.compile(r"""['"]""" + re.escape(path) + r"""['"/$]""")
    return {source for source, text in test_sources.items() if literal.search(text)}


def select(changed: list[str]) -> set[str] | None:
    """The affected tests, or None for every test."""
    package = package_name()
    files = dart_files()
    dependents = dependents_graph(files, package)
    test_sources: dict[str, str] = {}
    for source in files:
        if source.startswith("test/"):
            with open(source, encoding="utf-8") as handle:
                test_sources[source] = handle.read()

    selected: set[str] = set()
    for path in changed:
        if path in GLOBAL_FILES or path.startswith(GLOBAL_DIRS):
            note(path, "global input")
            return None
        if path.endswith(".g.dart"):
            note(path, "generated code")
            return None
        if is_shared_test_helper(path):
            note(path, "shared test helper")
            return None
        if path.endswith(".dart") and path.startswith(
            tuple(root + "/" for root in GRAPH_ROOTS)
        ):
            tests = affected_by_dart(path, dependents)
            if tests is None:
                return None
            note(path, f"{len(tests)} test file(s) depend on it")
            selected |= tests
            continue
        directory, name = os.path.split(path)
        if (
            path.startswith("test/")
            and name.endswith(".png")
            and os.path.basename(directory) == "goldens"
        ):
            tests = {
                f"{directory}/{n}"
                for n in sorted(os.listdir(directory) if os.path.isdir(directory) else [])
                if is_test(f"{directory}/{n}")
            }
            if not tests:
                note(path, "golden image with no test next to it")
                return None
            note(path, f"golden image, {len(tests)} test file(s) in its directory")
            selected |= tests
            continue
        reacher = may_reach(path, test_sources)
        if reacher is not None:
            note(path, f"{reacher} may read it through its directory")
            return None
        readers = mentions(path, test_sources)
        if any(not is_test(reader) for reader in readers):
            note(path, "read by a shared test helper")
            return None
        if readers:
            note(path, f"read by {len(readers)} test file(s)")
            selected |= readers
            continue
        if (
            path in NO_TEST_FILES
            or path.startswith(NO_TEST_DIRS)
            or path.endswith(".md")
        ):
            note(path, "no Flutter test reads it")
            continue
        note(path, "not understood")
        return None
    return selected


def note(path: str, reason: str) -> None:
    print(f"affected-tests: {path}: {reason}", file=sys.stderr)


def main() -> int:
    changed = sorted(
        {
            os.path.normpath(p).replace(os.sep, "/")
            for p in sys.stdin.read().split("\0")
            if p.strip()
        }
    )
    try:
        tests = select(changed)
    except (Unsure, OSError, UnicodeDecodeError) as error:
        print(f"affected-tests: {error}: running every test", file=sys.stderr)
        tests = None
    if tests is None:
        print("all")
    else:
        for test in sorted(tests):
            print(test)
    return 0


if __name__ == "__main__":
    sys.exit(main())
