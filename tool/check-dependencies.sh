#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Dependency check (docs/SPEC.md, "Quality, testing and CI/CD": network
# dependency check; "Architecture and stack"). It reads the resolved graph from
# pubspec.lock, not pubspec.yaml, so no YAML spelling can hide a dependency.
# Run it after `pub get --enforce-lockfile`, which fails when the lockfile does
# not match pubspec.yaml (`make dependencies` does both).
#
# It fails when:
# - pubspec_overrides.yaml exists (it changes the graph outside pubspec.yaml);
# - a package comes from anything but hosted pub.dev or the Flutter SDK
#   (git and path sources could hide any code under an allowed name);
# - a direct dependency (main, dev or overridden) is not in the direct allowlist;
# - a transitive package is not in the transitive pin list, so every new
#   package in the graph is reviewed before it lands.
#
# Usage: tool/check-dependencies.sh [project dir] [direct allowlist] [transitive allowlist]
set -euo pipefail

tool_dir="$(cd "$(dirname "$0")" && pwd)"
project="${1:-.}"
direct_allowlist="${2:-$tool_dir/dependencies.allowed}"
transitive_allowlist="${3:-$tool_dir/transitive-dependencies.allowed}"
lockfile="$project/pubspec.lock"

for file in "$lockfile" "$direct_allowlist" "$transitive_allowlist"; do
  if [[ ! -f "$file" ]]; then
    echo "error: $file not found" >&2
    exit 2
  fi
done

failures=0
fail() {
  echo "error: $*" >&2
  failures=$((failures + 1))
}

if [[ -e "$project/pubspec_overrides.yaml" ]]; then
  fail "pubspec_overrides.yaml exists: overrides belong in pubspec.yaml, where review sees them"
fi

packages="$(python3 -I "$tool_dir/pubspec_lock.py" "$lockfile")" || exit 2

names() { sed -e 's/#.*//' -e 's/[[:space:]]//g' "$1" | { grep -v '^$' || true; } | LC_ALL=C sort -u; }
direct_allowed="$(names "$direct_allowlist")"
transitive_allowed="$(names "$transitive_allowlist")"
contains() { grep -qxF -- "$2" <<<"$1"; }

direct=0
transitive=0
while IFS=$'\t' read -r name dependency source version origin; do
  case "$source:$origin" in
    hosted:https://pub.dev | sdk:flutter) ;;
    *) fail "$name $version comes from $source ($origin), only hosted pub.dev and the Flutter SDK are allowed" ;;
  esac
  case "$dependency" in
    direct\ *)
      direct=$((direct + 1))
      contains "$direct_allowed" "$name" || fail "direct dependency $name ($dependency) is not in $direct_allowlist"
      ;;
    transitive)
      transitive=$((transitive + 1))
      contains "$transitive_allowed" "$name" || fail "transitive package $name is not in $transitive_allowlist"
      ;;
  esac
done <<<"$packages"

if ((failures > 0)); then
  echo "Every package in the graph is a privacy decision: review it and add it to the allowlist in the same pull request." >&2
  exit 1
fi
echo "dependencies: $direct direct and $transitive transitive packages, all allowed, all from pub.dev or the SDK"
