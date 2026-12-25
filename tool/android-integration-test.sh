#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the integration tests on an Android emulator or device (CI's
# integration-android job, or locally with DEVICE).
#
# Never on a phone whose journal you want to keep: the tests wipe the app, and
# flutter removes it when they end.
#
# - First the debug APK is built through tool/gradle-retry.sh, so a Maven
#   download refused by the server is retried and nothing else is; that build
#   resolves every dependency the test build needs. The tests then run
#   without that wrapper: a test that fails is never retried for a download
#   error Gradle printed and recovered from (review of PR #48).
# - One retry, only when every failure in the output is a test file that
#   could not load because flutter could not start the Dart Development
#   Service: 'Failed to load "<file>": Failed to start Dart Development
#   Service'. On 2026-12-11 two runs failed that way right after installing
#   the APK, before any test ran, and passed on a re-run. The service runs on
#   the host, in the flutter tool, so the cause is outside the app. A test that
#   failed, a file that failed to load for another reason (a compile error), or
#   a second run with the same failure ends the script with flutter's status.
# - In CI only (CI is true and DEVICE is empty) the app may post notifications:
#   nobody can answer the system's question there, and without it no
#   notification is ever really shown (docs/adr/0055-notification-delivery.md).
#   "pm grant" needs the app, which only flutter installs, so it is tried beside
#   the running tests until it succeeds. The tests are told with
#   ZADRYA_NOTIFICATIONS_GRANTED: those that need the permission wait for it, and
#   fail when it does not come. This cannot race with the start of the app:
#   granting starts no process and ends none (Android ends the app when a
#   permission is revoked, or when a granted one has Linux groups, which this one
#   has not). Installing the app before flutter does could: the second install
#   replaces it, and MY_PACKAGE_REPLACED then starts its process for two receivers
#   while flutter launches it. A run ended that way on 2026-12-25, before any
#   test, with "Service connection disposed"; whether that was why is not known.
#   So an app that is there is removed before each run.
#   Only an emulator is touched that way: with another device the script stops
#   first, because removing the app would delete a journal.
# - In CI each failed run, also one that is retried, prints what the emulator
#   logged about the app and about every process that ended, in UTC as the times
#   of the job are, and what adb says about the connection. flutter removes the
#   app before it ends, so what Android itself keeps about the end of its process
#   (dumpsys activity exit-info) is gone by then.
#
# Usage: tool/android-integration-test.sh
# Environment: FLUTTER (default flutter), DEVICE (optional device id), CI, ADB
# (default the adb in PATH or in ANDROID_HOME),
# DDS_RETRY_DELAY (seconds before the retry, default 10), GRANT_LIMIT and
# GRANT_DELAY (seconds in all and between two tries, default 900 and 1),
# EVIDENCE_LIMIT (seconds for each question to adb after a failure, at
# least 1, default 20),
# RUNNER_TEMP, and
# GRADLE_RETRY_DELAYS (tool/gradle-retry.sh).
set -uo pipefail

tool_dir="$(cd "$(dirname "$0")" && pwd)"
read -ra flutter <<<"${FLUTTER:-flutter}"
retry_delay="${DDS_RETRY_DELAY:-10}"
grant_limit="${GRANT_LIMIT:-900}"
grant_delay="${GRANT_DELAY:-1}"
evidence_limit="${EVIDENCE_LIMIT:-20}"
# require_seconds <name> <value>
require_seconds() {
  [[ ! "$2" =~ ^[0-9]+$ ]] || return 0
  echo "error: $1 must be a non-negative integer, got '$2'" >&2
  exit 2
}
require_seconds DDS_RETRY_DELAY "$retry_delay"
require_seconds GRANT_LIMIT "$grant_limit"
require_seconds GRANT_DELAY "$grant_delay"
require_seconds EVIDENCE_LIMIT "$evidence_limit"
# For timeout, 0 is no limit at all.
if ((10#$evidence_limit == 0)); then
  echo "error: EVIDENCE_LIMIT must be at least 1" >&2
  exit 2
fi
build=("${flutter[@]}" build apk --debug)
command=("${flutter[@]}" test integration_test)
if [[ -n "${DEVICE:-}" ]]; then
  command+=(-d "$DEVICE")
fi
app_id=io.github.zadrya.app
adb=("${ADB:-$(command -v adb || echo "${ANDROID_HOME:-}/platform-tools/adb")}")
grants=
if [[ "${CI:-}" == true && -z "${DEVICE:-}" ]]; then
  # Says on stderr that it starts one, which is no part of the serial.
  "${adb[@]}" start-server >/dev/null 2>&1
  serial="$("${adb[@]}" get-serialno 2>&1)"
  if [[ "$serial" != emulator-* ]]; then
    echo "error: with CI=true and no DEVICE the app is removed, which only an emulator may lose, got '${serial:0:300}'" >&2
    exit 2
  fi
  grants=1
  adb+=(-s "$serial")
  command+=(-d "$serial" --dart-define=ZADRYA_NOTIFICATIONS_GRANTED=true)
fi
granter=

# grant_notifications: let the app post notifications, once it is installed
grant_notifications() {
  local output deadline=$((SECONDS + 10#$grant_limit))
  until output="$("${adb[@]}" shell pm grant "$app_id" android.permission.POST_NOTIFICATIONS 2>&1)"; do
    if ((SECONDS >= deadline)); then
      echo "error: could not grant POST_NOTIFICATIONS to $app_id in $grant_limit seconds: ${output:0:300}" >&2
      return 1
    fi
    sleep "$grant_delay"
  done
  echo "granted POST_NOTIFICATIONS to $app_id"
}

stop_granting() {
  [[ -n "$granter" ]] || return 0
  kill "$granter" 2>/dev/null
  wait "$granter" 2>/dev/null
  granter=
}

# ask_adb <argument...>: what adb answers, for at most $evidence_limit seconds.
# "adb logcat" does not fail when its device is gone: it waits for it for ever.
ask_adb() {
  local status=0
  timeout -k 5 "$evidence_limit" "${adb[@]}" "$@" 2>&1 || status=$?
  if ((status == 124 || status == 137)); then
    echo "(stopped: adb did not end in $evidence_limit seconds)"
  fi
}

# print_evidence: what adb and the emulator know about the connection, the app
# and its process
print_evidence() {
  local events='am_(proc_|kill|crash|anr|low_memory)|boot_progress_start|lowmemorykiller'
  events+='|(Zygote|DEBUG|libc|adbd) *\(|waiting for device|^\(stopped'
  echo "--- the emulator for adb, and the log of its server (at most 50 lines)"
  ask_adb get-state
  tail -n 50 "${TMPDIR:-/tmp}/adb.$(id -u).log" 2>&1 | cut -c 1-300
  echo "--- the crash log of the emulator (at most 100 lines)"
  ask_adb logcat -d -b crash -v time -v UTC -t 100 | cut -c 1-300
  echo "--- the app and the processes that ended, as the emulator logged them (at most 200 lines)"
  ask_adb logcat -d -b main,system,events -v time -v UTC |
    grep -E "$app_id|$events" | tail -n 200 | cut -c 1-300
  echo "--- the lines of flutter in the log of the emulator (at most 50)"
  ask_adb logcat -d -b main -v time -v UTC |
    grep -E '[VDIWEF]/(flutter|DartVM)|^\(stopped' | tail -n 50 | cut -c 1-300
  echo "--- end of the evidence"
}

log="$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/android-integration.XXXXXX")"
trap 'stop_granting; rm -f "$log"' EXIT

dds='Failed to start Dart Development Service'

# dds_only: 0 when the run failed only because test files could not load for
# want of the Dart Development Service
dds_only() {
  # Some file failed to load that way...
  grep -qF "$dds" "$log" || return 1
  # ...every file that failed to load did so for that reason...
  if grep -vF "$dds" < <(grep -E 'Failed to load "' "$log") >/dev/null; then
    return 1
  fi
  # ...and no test failed: the GitHub reporter marks a failure with "❌ <name>"
  # and the others with "-<n>: <name> [E]"; a file that does not load shows up
  # as the test "loading <file>".
  if grep -vE '(❌ |-[0-9]+: )loading ' < <(grep -E '❌ |-[0-9]+: .*\[E\]$' "$log") >/dev/null; then
    return 1
  fi
  return 0
}

if ! "$tool_dir/gradle-retry.sh" "${build[@]}"; then
  echo "error: the debug build failed: no test ran" >&2
  exit 1
fi

attempt=1
while :; do
  if [[ -n "$grants" ]]; then
    # Fails when there is none, as in a new emulator.
    "${adb[@]}" uninstall "$app_id" >/dev/null 2>&1
    grant_notifications &
    granter=$!
  fi
  "${command[@]}" 2>&1 | tee "$log"
  status="${PIPESTATUS[0]}"
  stop_granting
  if ((status == 0)); then
    echo "integration tests passed"
    exit 0
  fi
  [[ -z "$grants" ]] || print_evidence
  if ((attempt == 1)) && dds_only; then
    echo "flutter could not start the Dart Development Service before any test ran: retrying once in $retry_delay seconds." >&2
    sleep "$retry_delay"
    attempt=2
    continue
  fi
  if ((attempt == 2)) && dds_only; then
    echo "error: flutter could not start the Dart Development Service twice" >&2
  else
    echo "error: the integration tests failed: no retry" >&2
  fi
  exit "$status"
done
