#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# A schema that a shared version of the app used never changes again
# (docs/adr/0065-android-signed-release.md): the journals on the phones and the
# exports were written with it. For every tag v<version>, each Drift schema dump
# and each export schema in it must still be here, the same to the byte. A
# change of the tables or of the export is a new file next to them.
#
# Without such a tag nothing is frozen. In CI the clone must have the tags, so
# a shallow one is an error there: it would pass without having looked.
#
# Usage: tool/check-frozen-schemas.sh, from the repository. Environment: CI
set -euo pipefail

frozen=(':(glob)drift_schemas/*/drift_schema_v*.json' ':(glob)docs/export/*.schema.json')

if [[ "${CI:-}" == true && "$(git rev-parse --is-shallow-repository)" == true ]]; then
  echo "error: this clone is shallow, so it may lack the tags of the shared versions" >&2
  exit 1
fi
root="$(git rev-parse --show-toplevel)"
cd "$root"

# Not read from a pipe: git failing would look like no tag at all.
tags="$(git tag --list 'v[0-9]*')"
status=0
count=0
while IFS= read -r tag; do
  [[ -n "$tag" ]] || continue
  count=$((count + 1))
  # The working tree, not HEAD: this runs before a commit too. Lower case a: a
  # file that is new since the tag is no change of a frozen one.
  if ! changed="$(git diff --no-renames --name-only --diff-filter=a "refs/tags/$tag" -- "${frozen[@]}")"; then
    echo "error: could not compare the schemas with $tag" >&2
    exit 1
  fi
  while IFS= read -r file; do
    [[ -n "$file" ]] || continue
    echo "error: $file is frozen since $tag: add a new schema version instead of changing it" >&2
    status=1
  done <<<"$changed"
done <<<"$tags"
((status == 0)) || exit "$status"
echo "frozen schemas: unchanged since $count shared version(s)"
