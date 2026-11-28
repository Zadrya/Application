#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Replaces the bundled dataset, assets/dataset/substances.json, with
# dataset/substances.json of a reviewed Zadrya/Data commit
# (docs/adr/0011-dataset-loading.md, "Bundled dataset").
#
# It fails, and leaves the bundled file untouched, when:
# - the commit is not a full 40-character SHA, or the SHA-256 not 64 lowercase
#   hexadecimal characters;
# - the Data clone does not have the commit, or the commit is not on its
#   origin/main (only reviewed data is bundled: fetch first);
# - the file at that commit does not have the expected SHA-256.
#
# The file is written to a temporary sibling and renamed into place. Then
# update the SHA-256 and the commit in assets/dataset/README.md,
# DATA_LICENSES.md and
# test/features/dataset/vendored_files_test.dart, in the same commit.
#
# Usage: tool/update-bundled-dataset.sh <data-commit> <sha256>
# Run from the repository root. ZADRYA_DATA_DIR is the Zadrya/Data clone,
# ../Data by default.
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <data-commit> <sha256>" >&2
  exit 2
fi
commit="$1"
expected="$2"
data_dir="${ZADRYA_DATA_DIR:-../Data}"
target="assets/dataset/substances.json"

if [[ ! "$commit" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: the commit must be a full 40-character SHA, got '$commit'" >&2
  exit 2
fi
if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
  echo "error: the SHA-256 must be 64 lowercase hexadecimal characters, got '$expected'" >&2
  exit 2
fi
if [[ ! -d "$(dirname "$target")" ]]; then
  echo "error: $(dirname "$target") not found, run from the repository root" >&2
  exit 2
fi
if ! git -C "$data_dir" rev-parse --git-dir >/dev/null 2>&1; then
  echo "error: $data_dir is not a git clone of Zadrya/Data (set ZADRYA_DATA_DIR)" >&2
  exit 2
fi

if ! git -C "$data_dir" cat-file -e "$commit^{commit}" 2>/dev/null; then
  echo "error: $data_dir has no commit $commit (git fetch first)" >&2
  exit 1
fi
if ! git -C "$data_dir" merge-base --is-ancestor "$commit" origin/main 2>/dev/null; then
  echo "error: $commit is not on origin/main of $data_dir: only reviewed data is bundled" >&2
  exit 1
fi

temporary="$(mktemp "$target.XXXXXX")"
trap 'rm -f "$temporary"' EXIT
if ! git -C "$data_dir" show "$commit:dataset/substances.json" >"$temporary" 2>/dev/null; then
  echo "error: $commit has no dataset/substances.json" >&2
  exit 1
fi
actual="$(shasum -a 256 "$temporary" | cut -d ' ' -f 1)"
if [[ "$actual" != "$expected" ]]; then
  echo "error: dataset/substances.json at $commit has SHA-256 $actual, expected $expected" >&2
  exit 1
fi
chmod 0644 "$temporary"
mv -f "$temporary" "$target"
trap - EXIT

echo "updated $target from Zadrya/Data $commit (SHA-256 $actual)"
echo "now update the SHA-256 and the commit in assets/dataset/README.md, DATA_LICENSES.md and test/features/dataset/vendored_files_test.dart"
