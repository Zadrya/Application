#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the golden tests (tagged `golden`) where their images are produced: on
# Linux x64 with the Flutter version pinned in .fvmrc, as in CI's test job.
# Font rasterization differs slightly between macOS and Linux, so goldens
# rendered on macOS are not committed (see CLAUDE.md).
#
# On Linux (CI) it runs flutter directly. Anywhere else it runs the same
# command in a Docker container (ubuntu 24.04, linux/amd64, pinned by digest)
# that installs Flutter with tool/install-flutter.sh, from a copy of the
# tracked and untracked-but-not-ignored files, so the working tree's
# .dart_tool is never touched (COPYFILE_DISABLE keeps macOS tar from adding
# AppleDouble ._ files). With --update, only the PNG files under test/
# are copied back.
#
# Usage: tool/goldens.sh [--update]
# Environment: FLUTTER (default: flutter on Linux), GOLDENS_IMAGE.
set -euo pipefail

update=""
case "${1:-}" in
  "") ;;
  --update) update="--update-goldens" ;;
  *) echo "usage: $0 [--update]" >&2; exit 2 ;;
esac

if [[ "$(uname -s)" == Linux && "$(uname -m)" == x86_64 ]]; then
  read -ra flutter <<<"${FLUTTER:-flutter}"
  exec "${flutter[@]}" test --tags golden $update
fi

image="${GOLDENS_IMAGE:-ubuntu:24.04@sha256:562111b88caa79c71391c0c4d3c2114a7d5c35915c20561fd893cb1e07929e6b}"
if ! docker info >/dev/null 2>&1; then
  echo "error: goldens are rendered on Linux x64: start Docker, or let CI run them" >&2
  exit 1
fi

# Runs inside the container; UPDATE comes from docker run -e.
# shellcheck disable=SC2016
script='
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq --no-install-recommends ca-certificates curl git unzip xz-utils perl >/dev/null
git config --global --add safe.directory "*"
mkdir /work
tar -x -C /work
cd /work
tool/install-flutter.sh /opt/cache/flutter-sdk >&2
export PATH="/opt/cache/flutter-sdk/flutter/bin:$PATH"
flutter pub get --enforce-lockfile >&2
status=0
flutter test --tags golden ${UPDATE:+"$UPDATE"} >&2 || status=$?
if [[ -n "${UPDATE:-}" ]]; then
  find test -name "*.png" -print0 | tar -c --null -T -
fi
exit "$status"
'

cd "$(git rev-parse --show-toplevel)"
out="$(mktemp)"
trap 'rm -f "$out"' EXIT
status=0
git ls-files -z --cached --others --exclude-standard |
  COPYFILE_DISABLE=1 tar -c --null -T - |
  docker run --rm -i --platform linux/amd64 -e UPDATE="$update" \
    -v zadrya-goldens-flutter:/opt/cache \
    -v zadrya-goldens-pub-cache:/root/.pub-cache \
    "$image" bash -c "$script" >"$out" || status=$?

if [[ -n "$update" && -s "$out" ]]; then
  tar -x -f "$out"
  echo "goldens updated from Linux x64: review them with git diff --stat test/" >&2
fi
exit "$status"
