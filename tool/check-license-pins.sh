#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Keeps the license exceptions of the licenses workflow tied to what was
# verified by hand (docs/adr/0005-app-allowlists-and-flutter-install-in-ci.md).
# Fails when:
# - the pkg:pub names in .github/workflows/licenses.yml and the names in
#   tool/license-exceptions.lock differ;
# - pubspec.lock does not resolve a pinned package at its pinned version;
# - the package's LICENSE in the pub cache is missing or has another SHA-256.
# Run it after `pub get` (`make license-pins`), so the pub cache holds the files.
#
# Usage: tool/check-license-pins.sh [pubspec.lock] [workflow] [pins]
# The pub cache is $PUB_CACHE, or ~/.pub-cache when it is not set.
set -euo pipefail

tool_dir="$(cd "$(dirname "$0")" && pwd)"
lockfile="${1:-pubspec.lock}"
workflow="${2:-.github/workflows/licenses.yml}"
pins="${3:-$tool_dir/license-exceptions.lock}"
pub_cache="${PUB_CACHE:-$HOME/.pub-cache}"

for file in "$lockfile" "$workflow" "$pins"; do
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

packages="$(python3 -I "$tool_dir/pubspec_lock.py" "$lockfile")" || exit 2
pinned_lines="$(sed -e 's/#.*//' "$pins" | awk 'NF { if (NF != 3) { print "bad" } else { print $1, $2, $3 } }')"
if grep -qx bad <<<"$pinned_lines"; then
  echo "error: every line of $pins must be: name version sha256" >&2
  exit 2
fi

excepted="$(grep -oE 'pkg:pub/[a-z0-9_]+' "$workflow" | sed 's#^pkg:pub/##' | LC_ALL=C sort -u || true)"
pinned="$(awk '{ print $1 }' <<<"$pinned_lines" | grep -v '^$' | LC_ALL=C sort -u || true)"
while IFS= read -r name; do
  [[ -n "$name" ]] && fail "$name is excepted in $workflow but not pinned in $pins"
done < <(LC_ALL=C comm -23 <(printf '%s\n' "$excepted") <(printf '%s\n' "$pinned"))
while IFS= read -r name; do
  [[ -n "$name" ]] && fail "$name is pinned in $pins but not excepted in $workflow"
done < <(LC_ALL=C comm -13 <(printf '%s\n' "$excepted") <(printf '%s\n' "$pinned"))

checked=0
while read -r name version sha256; do
  [[ -z "$name" ]] && continue
  resolved="$(awk -F'\t' -v n="$name" '$1 == n && $3 == "hosted" { print $4 }' <<<"$packages")"
  if [[ "$resolved" != "$version" ]]; then
    fail "$name is pinned at $version but pubspec.lock resolves ${resolved:-nothing}: read its LICENSE again and update the pin and ADR 0005"
    continue
  fi
  license="$pub_cache/hosted/pub.dev/$name-$version/LICENSE"
  if [[ ! -f "$license" ]]; then
    fail "$license not found, run pub get first"
    continue
  fi
  actual="$(shasum -a 256 "$license" | cut -d ' ' -f 1)"
  if [[ "$actual" != "$sha256" ]]; then
    fail "the LICENSE of $name $version changed (SHA-256 $actual, pinned $sha256): read it again"
    continue
  fi
  checked=$((checked + 1))
done <<<"$pinned_lines"

if ((failures > 0)); then
  exit 1
fi
echo "license pins: $checked excepted packages at their verified version and LICENSE"
