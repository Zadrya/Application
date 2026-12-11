#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs only the Flutter tests affected by the uncommitted changes, for the
# pre-commit check (`make check-fast`, CLAUDE.md). The changes are every
# tracked file that differs from HEAD, staged or not (the tests run on the
# working tree), and tool/affected-tests.py maps them to tests: all of them
# for a global input or anything it does not understand, none for docs.
# `make check`, `make ci` and CI always run the full suite.
#
# Usage: tool/test-affected.sh [flutter test option...]
# FLUTTER is the Flutter command (default: fvm flutter).
set -euo pipefail

tool_dir="$(cd "$(dirname "$0")" && pwd)"
read -r -a flutter <<<"${FLUTTER:-fvm flutter}"

if ! git rev-parse --verify --quiet HEAD >/dev/null; then
  echo "test-affected: no commit to compare with, running every test"
  exec "${flutter[@]}" test "$@"
fi

changes="$(mktemp)"
trap 'rm -f "$changes"' EXIT
# Old and new paths of a rename both count (--no-renames).
git diff -z --name-only --no-renames HEAD -- >"$changes"

if ! selection="$(python3 -I "$tool_dir/affected-tests.py" <"$changes")"; then
  echo "test-affected: the test selection failed, running every test"
  exec "${flutter[@]}" test "$@"
fi

if [[ "$selection" == "all" ]]; then
  echo "test-affected: running every test"
  exec "${flutter[@]}" test "$@"
fi
if [[ -z "$selection" ]]; then
  echo "test-affected: no Flutter test is affected by the changes"
  exit 0
fi

tests=()
while IFS= read -r test; do
  tests+=("$test")
done <<<"$selection"
echo "test-affected: running ${#tests[@]} affected test file(s)"
status=0
"${flutter[@]}" test "$@" "${tests[@]}" || status=$?
# 79 is "no tests ran": every selected test was excluded by a tag (only golden
# tests selected on a Mac, where `make` excludes them), which is not a failure.
if ((status == 79)); then
  echo "test-affected: the options exclude every affected test"
  exit 0
fi
exit "$status"
