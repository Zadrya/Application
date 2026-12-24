#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Decides whether a change needs CI's macOS job (the iOS builds, the Swift
# tests and the iOS integration test): prints "ios=true" or "ios=false", in
# the form of $GITHUB_OUTPUT. macOS runners are scarce (jobs are cancelled
# after 15 to 18 minutes in the queue, ADR 0024), so a pull request that
# changes only files that cannot reach the iOS app skips that job. Every
# push to main runs it regardless (the workflow decides that).
#
# A path can be skipped only when it matches the list below; anything else,
# a path the list does not know included, needs the job. Markdown under
# assets/, ios/, lib/ or integration_test/ is never skipped, as it may be
# bundled or read. With no changed path, or when git fails, the answer is
# "true": the job runs whenever the change is in doubt.
#
# Renames count as a deletion and an addition, so moving a file out of lib/
# needs the job.
#
# Usage: tool/ios-needed.sh <base>   the changes from <base> to HEAD (in CI,
#                                    HEAD^1 of the pull request's merge commit)
#        tool/ios-needed.sh -        one changed path per line on stdin
set -uo pipefail

if (($# != 1)); then
  echo "usage: tool/ios-needed.sh <base> | -" >&2
  exit 2
fi

if [[ "$1" == - ]]; then
  paths="$(cat)"
elif ! paths="$(git diff --no-renames --name-only "$1" HEAD)"; then
  echo "warning: could not list the changes against $1, running the iOS job" >&2
  echo "ios=true"
  exit 0
fi

# skippable <path>: 0 when the path cannot change the iOS app or its tests
skippable() {
  case "$1" in
    assets/* | ios/* | lib/* | integration_test/*) return 1 ;;
    # The Swift tests read it from the checkout.
    test/fixtures/surfaces/surface_content_file.json) return 1 ;;
    *.md | docs/* | .claude/* | android/* | test/* | LICENSES/*) return 0 ;;
    .github/CODEOWNERS | .github/dependabot.yml) return 0 ;;
    .markdownlint-cli2.yaml | .yamllint.yml | .commitlintrc.yml) return 0 ;;
    *) return 1 ;;
  esac
}

needed=false
count=0
while IFS= read -r path; do
  [[ -z "$path" ]] && continue
  count=$((count + 1))
  if ! skippable "$path"; then
    echo "iOS job needed for $path" >&2
    needed=true
    break
  fi
done <<<"$paths"
if ((count == 0)); then
  echo "no changed path found, running the iOS job" >&2
  needed=true
fi
echo "ios=$needed"
