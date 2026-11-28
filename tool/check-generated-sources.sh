#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Fails when a tracked *.g.dart file, anywhere in the repository, is orphaned:
# it has no `part of '<file>';` directive, the file that directive names does
# not exist, or that file no longer declares `part '<basename>.g.dart';`.
# build_runner never deletes a part whose source was removed, renamed or no
# longer uses code generation, so `make generated` would otherwise keep a stale
# file forever (CLAUDE.md, generated code;
# docs/adr/0008-navigation-and-generated-code.md).
#
# Usage: tool/check-generated-sources.sh [repository directory]
set -euo pipefail

cd "${1:-.}"
failures=0
checked=0
while IFS= read -r -d '' part; do
  checked=$((checked + 1))
  source="$(sed -n "s/^part of ['\"]\([^'\"]*\)['\"];.*/\1/p" "$part" | head -n 1)"
  if [[ -z "$source" ]]; then
    echo "error: $part has no part of '<file>'; directive" >&2
    failures=$((failures + 1))
  elif [[ ! -f "$(dirname "$part")/$source" ]]; then
    echo "error: $part is part of $source, which does not exist: delete it" >&2
    failures=$((failures + 1))
  else
    base="$(basename "$part")"
    if ! grep -Eq "^part ['\"]${base//./\\.}['\"];" "$(dirname "$part")/$source"; then
      echo "error: $part is part of $source, which no longer declares it (part '$base';): delete it" >&2
      failures=$((failures + 1))
    fi
  fi
done < <(git ls-files -z -- '*.g.dart')

if ((failures > 0)); then
  exit 1
fi
echo "generated sources: $checked tracked *.g.dart file(s), each with its source"
