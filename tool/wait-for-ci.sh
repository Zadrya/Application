#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Waits until the named jobs of GitHub Actions passed on a commit, and fails when
# one ended in another way. The release workflow asks the owner for the approval
# only then (docs/adr/0069-release-on-github.md).
#
# Usage: tool/wait-for-ci.sh <commit> <job>...
# Environment: GITHUB_REPOSITORY, GH_TOKEN, WAIT_SECONDS between two looks
# (default 60), WAIT_LOOKS (default 90).
set -euo pipefail

(($# > 1)) || {
  echo "usage: $0 <commit> <job>..." >&2
  exit 2
}
commit="$1"
shift
looks="${WAIT_LOOKS:-90}"
for ((look = 1; look <= looks; look++)); do
  # Only the last run of each job, and no check of another app with its name. A
  # look that fails is no answer, so the next one decides.
  runs="$(gh api "repos/$GITHUB_REPOSITORY/commits/$commit/check-runs?filter=latest&per_page=100" \
    --jq '.check_runs[] | select(.app.slug == "github-actions") | "\(.name)=\(.status)/\(.conclusion)"')" || runs=
  open=()
  for job in "$@"; do
    states="$(sed -n "s|^$job=||p" <<<"$runs")"
    if [[ -z "$states" ]] || grep -qv '^completed/' <<<"$states"; then
      open+=("$job")
    elif grep -qvx 'completed/success' <<<"$states"; then
      echo "error: $job did not pass on $commit ($states)" >&2
      exit 1
    fi
  done
  if ((${#open[@]} == 0)); then
    echo "passed on $commit: $*"
    exit 0
  fi
  echo "waiting for: ${open[*]}"
  ((look == looks)) || sleep "${WAIT_SECONDS:-60}"
done
echo "error: no result for ${open[*]} on $commit" >&2
exit 1
