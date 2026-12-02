#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Purity check for the domain layer (docs/SPEC.md, "Architecture and stack";
# docs/adr/0014-domain-layout-and-purity.md): every Dart file under
# lib/**/domain/** may import, export or include as a part only
#
# - the Dart libraries in ALLOWED_DART (never dart:io, dart:ui, dart:ffi or
#   dart:isolate);
# - the packages in ALLOWED_PACKAGES (never package:flutter or
#   package:material_ui);
# - other domain files of this package, by package or relative URI, so the
#   rule holds transitively.
#
# Conditional imports (`if (dart.library.io)`) are refused: they would let a
# platform library in through a second URI.
#
# Usage: tool/check-domain-purity.sh
# Run from the repository root.
set -euo pipefail

ALLOWED_DART=(async collection convert core math typed_data)
ALLOWED_PACKAGES=(cryptography freezed_annotation json_annotation meta timezone)

package="$(awk '$1 == "name:" { print $2; exit }' pubspec.yaml)"
if [[ -z "$package" ]]; then
  echo "error: no package name in pubspec.yaml" >&2
  exit 2
fi

# in_list <value> <list...>
in_list() {
  local value="$1" item
  shift
  for item in "$@"; do [[ "$item" == "$value" ]] && return 0; done
  return 1
}

# is_domain <path relative to the root>
is_domain() {
  [[ "$1" == lib/domain/* || "$1" == lib/*/domain/* ]]
}

# normalize <path>: resolves . and .. without touching the file system
normalize() {
  local part
  local -a parts=()
  IFS='/' read -r -a segments <<<"$1"
  for part in "${segments[@]}"; do
    case "$part" in
      '' | .) ;;
      ..) if ((${#parts[@]} > 0)); then unset 'parts[${#parts[@]}-1]'; else parts+=(..); fi ;;
      *) parts+=("$part") ;;
    esac
  done
  local IFS=/
  echo "${parts[*]}"
}

violations=0
fail() { # <file:line> <message>
  echo "error: $1: $2" >&2
  violations=$((violations + 1))
}

while IFS= read -r file; do
  while IFS=: read -r line rest; do
    fail "$file:$line" "conditional import: $rest"
  done < <(grep -nE 'dart\.library\.' "$file" || true)

  while IFS=$'\t' read -r line uri; do
    where="$file:$line"
    case "$uri" in
      dart:*)
        library="${uri#dart:}"
        in_list "$library" "${ALLOWED_DART[@]}" || fail "$where" "$uri is not allowed in the domain"
        ;;
      package:*)
        name="${uri#package:}"
        name="${name%%/*}"
        if [[ "$name" == "$package" ]]; then
          target="lib/${uri#package:"$package"/}"
          is_domain "$target" || fail "$where" "$uri is outside the domain layer"
        else
          in_list "$name" "${ALLOWED_PACKAGES[@]}" || fail "$where" "$uri is not allowed in the domain"
        fi
        ;;
      *:*)
        fail "$where" "$uri is not allowed in the domain"
        ;;
      *)
        target="$(normalize "$(dirname "$file")/$uri")"
        is_domain "$target" || fail "$where" "$uri is outside the domain layer"
        ;;
    esac
  done < <(awk '
    match($0, /^[[:space:]]*(import|export|part)[[:space:]]+["\047][^"\047]+["\047]/) {
      uri = substr($0, RSTART, RLENGTH)
      sub(/^[[:space:]]*(import|export|part)[[:space:]]+["\047]/, "", uri)
      print FNR "\t" substr(uri, 1, length(uri) - 1)
    }' "$file")
done < <(find lib -type f -name '*.dart' \( -path 'lib/domain/*' -o -path 'lib/*/domain/*' \) | LC_ALL=C sort)

if ((violations > 0)); then
  echo "error: $violations import(s) break the purity of the domain layer (docs/adr/0014-domain-layout-and-purity.md)" >&2
  exit 1
fi
echo "domain purity: ok"
