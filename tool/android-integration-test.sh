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
#   The APK is installed and granted POST_NOTIFICATIONS before each run. flutter
#   then installs its own with "adb install -r", which keeps the permission, and
#   uninstalls the app only after the run. The tests are told with
#   ZADRYA_NOTIFICATIONS_GRANTED, so they fail when the permission is not there.
#   The phone or emulator of a developer is left as it is.
#
# Usage: tool/android-integration-test.sh
# Environment: FLUTTER (default flutter), DEVICE (optional device id), CI, ADB
# (default the adb in PATH or in ANDROID_HOME),
# DDS_RETRY_DELAY (seconds before the retry, default 10), RUNNER_TEMP, and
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
apk=build/app/outputs/flutter-apk/app-debug.apk
adb="${ADB:-$(command -v adb || echo "${ANDROID_HOME:-}/platform-tools/adb")}"

# grant_notifications: install the app and let it post notifications
grant_notifications() {
  "$adb" install -t -r "$apk" &&
    "$adb" shell pm grant "$app_id" android.permission.POST_NOTIFICATIONS
}

log="$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/android-integration.XXXXXX")"
trap 'rm -f "$log"' EXIT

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
    if ! grant_notifications; then
      echo "error: could not install the app and grant it POST_NOTIFICATIONS: no test ran" >&2
      exit 1
    fi
    echo "granted POST_NOTIFICATIONS to $app_id"
  fi
  "${command[@]}" 2>&1 | tee "$log"
  status="${PIPESTATUS[0]}"
  if ((status == 0)); then
    echo "integration tests passed"
    exit 0
  fi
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
