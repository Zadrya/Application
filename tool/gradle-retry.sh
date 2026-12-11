#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs a command that runs Gradle (a Flutter Android build, ./gradlew) and
# runs it again after a pause only when it failed because a Maven repository
# refused or dropped a download. On 2026-12-11 repo.maven.apache.org answered
# "Received status code 429 from server: Too Many Requests" to the Android
# jobs of several runs, for the Kotlin plugin BOM, Tink and the Flutter
# engine's own artifacts (Gradle asks Maven Central before Flutter's
# repository, and a 429 ends the resolution instead of moving on), and
# Flutter's own retry, a few seconds later, met the same limit.
#
# A failure counts as a download failure when the output has all of:
# - a failed Gradle build: "BUILD FAILED" (Gradle) or "Gradle task <task>
#   failed with exit code" (Flutter);
# - a Gradle resolution error ("Could not resolve", "Could not download",
#   "Could not get resource", "Could not GET" or "Could not HEAD");
# - a transient cause: status 429, 500, 502, 503 or 504 from the server, a
#   timeout, a reset connection or a dropped TLS handshake;
# and no output of a test runner ("✅", "❌", a "00:05 +1:" progress line or a
# "[E]" failure): once tests ran, the build had succeeded, and a download
# error Gradle recovered from must not turn a failing test into a retry.
# Every other failure, a dependency that does not exist ("Could not find", a
# 404) included, ends the script at once with the command's own status, so a
# real build or test failure is never retried or hidden. Wrap builds only,
# never a command that also runs tests.
#
# Usage: tool/gradle-retry.sh <command> [<argument>...]
# Environment: GRADLE_RETRY_DELAYS, the pause in seconds before each retry
# (default "60 180": at most three attempts and four minutes of waiting, which
# outlasts a short rate limit and stays far inside the jobs' timeouts).
set -uo pipefail

if (($# == 0)); then
  echo "usage: tool/gradle-retry.sh <command> [<argument>...]" >&2
  exit 2
fi
read -ra delays <<<"${GRADLE_RETRY_DELAYS-60 180}"
for delay in ${delays[@]+"${delays[@]}"}; do
  if [[ ! "$delay" =~ ^[0-9]+$ ]]; then
    echo "error: GRADLE_RETRY_DELAYS must be non-negative integers, got '$delay'" >&2
    exit 2
  fi
done

log="$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/gradle-retry.XXXXXX")"
trap 'rm -f "$log"' EXIT

build_failed='BUILD FAILED|Gradle task [[:alnum:]:]+ failed with exit code'
tests_ran='✅|❌|(^|[[:space:]])[0-9]+:[0-9]+ \+[0-9]+|\[E\]$'
resolution='Could not (resolve|download|get resource|GET|HEAD) '
transient='Received status code (429|500|502|503|504) from server|[Rr]ead timed out|[Cc]onnect(ion)? timed out|Connection reset|Remote host terminated the handshake'

attempt=1
while :; do
  "$@" 2>&1 | tee "$log"
  status="${PIPESTATUS[0]}"
  if ((status == 0)); then
    exit 0
  fi
  if ! grep -qE "$build_failed" "$log" || ! grep -qE "$resolution" "$log" \
    || ! grep -qE "$transient" "$log" || grep -qE "$tests_ran" "$log"; then
    exit "$status"
  fi
  if ((attempt > ${#delays[@]})); then
    echo "error: Gradle could not download its dependencies in $attempt attempts: giving up" >&2
    exit "$status"
  fi
  delay="${delays[attempt - 1]}"
  echo "A Maven repository refused or dropped a download (attempt $attempt, status $status): retrying in $delay seconds." >&2
  sleep "$delay"
  attempt=$((attempt + 1))
done
