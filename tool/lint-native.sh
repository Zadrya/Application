#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Lints the hand-written native code (docs/adr/0060-native-lint-and-tests.md):
# ktlint on every Kotlin file and Gradle script in android/ (rules in
# android/.editorconfig), SwiftLint on every Swift file in ios/ (rules in
# ios/.swiftlint.yml). A file that git ignores, such as Flutter's generated
# ones, is left out.
#
# Both linters are downloaded once, in the version tool/native-linters.lock
# pins, and checked against its SHA-256 before they run. SwiftLint runs only
# where the lock has a binary, Linux x64 as in CI's lint job; elsewhere the
# script says that it was skipped.
#
# Usage: tool/lint-native.sh [--changed | --fix]
#   --changed  do nothing unless native code or its lint setup differs from
#              HEAD, for the pre-commit check
#   --fix      correct what the linters can correct by themselves
# Environment: NATIVE_LINTERS_DIR, where the linters are kept (default
# ~/.cache/zadrya/native-linters).
set -euo pipefail

mode="${1:-}"
if (($# > 1)); then mode=invalid; fi
case "$mode" in
  "" | --changed | --fix) ;;
  *)
    echo "usage: tool/lint-native.sh [--changed | --fix]" >&2
    exit 2
    ;;
esac
cd "$(git rev-parse --show-toplevel)"
lock=tool/native-linters.lock
store="${NATIVE_LINTERS_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zadrya/native-linters}"
kotlin=('android/*.kt' 'android/*.kts')
swift=('ios/*.swift')
setup=(android/.editorconfig ios/.swiftlint.yml tool/lint-native.sh "$lock")

if [[ "$mode" == --changed ]] && git rev-parse --verify --quiet HEAD >/dev/null; then
  changed="$(git diff --name-only HEAD -- "${kotlin[@]}" "${swift[@]}" "${setup[@]}")"
  untracked="$(git ls-files --others --exclude-standard -- "${kotlin[@]}" "${swift[@]}" "${setup[@]}")"
  if [[ -z "$changed$untracked" ]]; then
    echo "lint-native: no native code changed"
    exit 0
  fi
fi

# sources <pattern...>: the files git knows or would add, one per line
sources() {
  local file
  git ls-files --cached --others --exclude-standard -- "$@" | while IFS= read -r file; do
    if [[ -f "$file" ]]; then printf '%s\n' "$file"; fi
  done
}

# fetch <tool>: sets `linter` to the path of its pinned file, downloading it
# when needed, or to nothing when the lock has none for this system
fetch() {
  local version sha256 url actual partial
  linter=""
  read -r version sha256 url < <(awk -v t="$1" -v o="$(uname -s)" -v a="$(uname -m)" \
    '$1 == t && ($3 == o || $3 == "any") && ($4 == a || $4 == "any") { print $2, $5, $6; exit }' "$lock") || true
  if [[ -z "${url:-}" ]]; then return 0; fi
  linter="$store/$1-$version-${sha256:0:12}"
  if [[ -x "$linter" ]]; then return 0; fi
  echo "lint-native: downloading $1 $version"
  mkdir -p "$store"
  partial="$(mktemp -d "$store/partial.XXXXXX")"
  # shellcheck disable=SC2064 # the directory of this call
  trap "rm -rf '$partial'" EXIT
  curl --fail --silent --show-error --location --retry 3 --output "$partial/download" "$url"
  actual="$(shasum -a 256 "$partial/download" | cut -d ' ' -f 1)"
  if [[ "$actual" != "$sha256" ]]; then
    echo "error: SHA-256 mismatch for $url: expected $sha256, got $actual" >&2
    exit 1
  fi
  if [[ "$url" == *.zip ]]; then
    unzip -q "$partial/download" "$1-static" -d "$partial"
    mv "$partial/$1-static" "$partial/download"
  fi
  chmod +x "$partial/download"
  mv "$partial/download" "$linter"
  rm -rf "$partial"
}

# find_java: sets `java` to a Java that runs. macOS has a /usr/bin/java that
# only says that there is none, but Android Studio brings its own.
find_java() {
  local candidate
  for candidate in "${JAVA_HOME:+$JAVA_HOME/bin/java}" java \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java"; do
    if [[ -n "$candidate" ]] && "$candidate" -version >/dev/null 2>&1; then
      java="$candidate"
      return 0
    fi
  done
  echo "error: ktlint needs Java: set JAVA_HOME" >&2
  exit 1
}

failures=0
files=()
while IFS= read -r file; do files+=("$file"); done < <(sources "${kotlin[@]}")
if ((${#files[@]} > 0)); then
  fetch ktlint
  if [[ -z "$linter" ]]; then
    echo "error: no ktlint in $lock" >&2
    exit 1
  fi
  find_java
  options=(--relative --log-level=error)
  if [[ "$mode" == --fix ]]; then options+=(--format); fi
  if "$java" -jar "$linter" "${options[@]}" "${files[@]}"; then
    echo "lint-native: ktlint found nothing in ${#files[@]} Kotlin files"
  else
    failures=1
  fi
fi

files=()
while IFS= read -r file; do files+=("$file"); done < <(sources "${swift[@]}")
if ((${#files[@]} > 0)); then
  fetch swiftlint
  if [[ -n "$linter" ]]; then
    options=(lint --strict --quiet --no-cache --config ios/.swiftlint.yml)
    if [[ "$mode" == --fix ]]; then "$linter" "${options[@]}" --fix "${files[@]}"; fi
    if "$linter" "${options[@]}" "${files[@]}"; then
      echo "lint-native: SwiftLint found nothing in ${#files[@]} Swift files"
    else
      failures=1
    fi
  elif [[ "$(uname -s)" == Linux && "$(uname -m)" == x86_64 ]]; then
    echo "error: no SwiftLint for Linux x64 in $lock" >&2
    exit 1
  else
    echo "lint-native: SwiftLint skipped, it runs on Linux x64 only (CI's lint job)"
  fi
fi

if ((failures > 0)); then
  echo "make format-native corrects what the linters can correct by themselves." >&2
  exit 1
fi
