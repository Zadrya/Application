#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the integration tests on an Android emulator or device (CI's
# integration-android job, or locally with DEVICE).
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
#   The phone or emulator of a developer is left as it is.
# - In CI a failed run prints what the emulator logged about the app and its
#   process.
#
# Usage: tool/android-integration-test.sh
# Environment: FLUTTER (default flutter), DEVICE (optional device id), CI, ADB
# (default the adb in PATH or in ANDROID_HOME),
# DDS_RETRY_DELAY (seconds before the retry, default 10), GRANT_LIMIT and
# GRANT_DELAY (seconds in all and between two tries, default 900 and 1),
# RUNNER_TEMP, and
# GRADLE_RETRY_DELAYS (tool/gradle-retry.sh).
set -uo pipefail

tool_dir="$(cd "$(dirname "$0")" && pwd)"
read -ra flutter <<<"${FLUTTER:-flutter}"
retry_delay="${DDS_RETRY_DELAY:-10}"
if [[ ! "$retry_delay" =~ ^[0-9]+$ ]]; then
  echo "error: DDS_RETRY_DELAY must be a non-negative integer, got '$retry_delay'" >&2
  exit 2
fi
build=("${flutter[@]}" build apk --debug)
command=("${flutter[@]}" test integration_test)
if [[ -n "${DEVICE:-}" ]]; then
  command+=(-d "$DEVICE")
fi
grants=
if [[ "${CI:-}" == true && -z "${DEVICE:-}" ]]; then
  grants=1
  command+=(--dart-define=ZADRYA_NOTIFICATIONS_GRANTED=true)
fi
app_id=io.github.zadrya.app
adb="${ADB:-$(command -v adb || echo "${ANDROID_HOME:-}/platform-tools/adb")}"

grant_limit="${GRANT_LIMIT:-900}"
grant_delay="${GRANT_DELAY:-1}"
granter=

# grant_notifications: let the app post notifications, once it is installed
grant_notifications() {
  local output deadline=$((SECONDS + grant_limit))
  until output="$("$adb" shell pm grant "$app_id" android.permission.POST_NOTIFICATIONS 2>&1)"; do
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

# print_evidence: what the emulator knows about the app and its process
print_evidence() {
  echo "--- the crash log of the emulator (at most 100 lines)"
  "$adb" logcat -d -b crash -t 100 2>&1 | cut -c 1-300
  echo "--- the app and its process in the log of the emulator (at most 200 lines)"
  "$adb" logcat -d -v time -b main,system,events 2>&1 |
    grep -E "$app_id|am_(proc_|kill|crash|anr)|lowmemorykiller|[VDIWEF]/flutter" |
    tail -n 200 | cut -c 1-300
  echo "--- end of the log of the emulator"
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
    "$adb" uninstall "$app_id" >/dev/null 2>&1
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
