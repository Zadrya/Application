#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Coverage gate for the domain and data layers (docs/SPEC.md, "Quality, testing
# and CI/CD"; docs/adr/0014-domain-layout-and-purity.md): the lines of
# lib/**/domain/** covered by the tests must reach the domain minimum, and
# those of lib/**/data/** the data minimum, each layer counted on its own.
# Generated files (*.g.dart, *.freezed.dart) are left out. A gated file that
# no test loads is missing from lcov.info, so it would silently not count: the
# gate fails on it instead. When a layer is below its minimum, the files below
# it are listed. It passes when there is no domain or data file yet.
#
# Usage: tool/check-coverage.sh <lcov.info> <domain minimum> <data minimum>
# Run from the repository root, after `flutter test --coverage`.
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <lcov.info> <domain minimum percent> <data minimum percent>" >&2
  exit 2
fi
lcov="$1"
domain_minimum="$2"
data_minimum="$3"

for minimum in "$domain_minimum" "$data_minimum"; do
  if [[ ! "$minimum" =~ ^[0-9]+$ ]] || ((minimum > 100)); then
    echo "error: a minimum must be an integer from 0 to 100, got '$minimum'" >&2
    exit 2
  fi
done

gated="$(find lib -type f -name '*.dart' \
  \( -path 'lib/domain/*' -o -path 'lib/data/*' -o -path 'lib/*/domain/*' -o -path 'lib/*/data/*' \) \
  ! -name '*.g.dart' ! -name '*.freezed.dart' | LC_ALL=C sort)"

if [[ -z "$gated" ]]; then
  echo "coverage: no domain or data files yet, nothing to gate"
  exit 0
fi

if [[ ! -f "$lcov" ]]; then
  echo "error: $lcov not found, run the tests with --coverage first" >&2
  exit 2
fi

# The first input is the list of gated files, the second is lcov.info.
# Paths in lcov.info can be absolute: they are made relative to the root.
# A file is in the domain layer when a `domain` directory holds it, else in data.
# A file in several SF records counts each line once, covered if any record
# covers it. Percentages are rounded down, so a failing layer never shows its
# minimum. File lists are sorted.
awk -v root="$PWD/" -v domain_minimum="$domain_minimum" -v data_minimum="$data_minimum" '
  function percent(covered, total) { return int(1000 * covered / total) / 10 }
  FNR == NR {
    gated[$0] = 1
    layer[$0] = ($0 ~ /^lib\/(.*\/)?domain\//) ? "domain" : "data"
    next
  }
  /^SF:/ {
    file = substr($0, 4)
    if (index(file, root) == 1) file = substr(file, length(root) + 1)
    current = (file in gated) ? file : ""
    if (current != "") seen[current] = 1
    next
  }
  /^DA:/ && current != "" {
    split(substr($0, 4), fields, ",")
    key = current SUBSEP fields[1]
    if (!(key in lines)) { lines[key] = 1; found[current]++ }
    if (fields[2] > 0 && !(key in covered_lines)) { covered_lines[key] = 1; hit[current]++ }
  }
  END {
    missing = 0
    for (file in gated) {
      if (!(file in seen)) {
        print "error: " file " is not loaded by any test" | "LC_ALL=C sort >&2"
        missing++
      }
    }
    close("LC_ALL=C sort >&2")
    if (missing > 0) exit 1
    minimum["domain"] = domain_minimum
    minimum["data"] = data_minimum
    for (file in found) {
      total[layer[file]] += found[file]
      covered[layer[file]] += hit[file]
    }
    status = 0
    split("domain data", layers, " ")
    for (i = 1; i <= 2; i++) {
      name = layers[i]
      if (total[name] == 0) {
        printf "coverage: %s has no executable lines\n", name
        continue
      }
      printf "coverage: %d of %d lines in %s (%.1f %%), minimum %d %%\n", \
        covered[name], total[name], name, percent(covered[name], total[name]), minimum[name]
      if (covered[name] * 100 < minimum[name] * total[name]) {
        print "error: coverage of " name " is below the minimum; files below it:" > "/dev/stderr"
        for (file in found) {
          if (layer[file] == name && hit[file] * 100 < minimum[name] * found[file]) {
            printf "  %s (%.1f %%)\n", file, percent(hit[file], found[file]) | "LC_ALL=C sort >&2"
          }
        }
        close("LC_ALL=C sort >&2")
        status = 1
      }
    }
    exit status
  }
' <(printf '%s\n' "$gated") "$lcov"
