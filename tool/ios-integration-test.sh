#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the integration tests on a fresh iOS simulator (macOS with Xcode, CI).
#
# - The simulator is shut down, erased and booted before each attempt.
# - flutter runs with the expanded reporter and --verbose; the verbose log goes
#   to a file, and the console shows the reporter and the main tool steps.
# - Each attempt has a watchdog (ATTEMPT_MINUTES, default 10). A run on
#   2026-11-21 hung after "Xcode build done" with nothing logged for 36
#   minutes, so a silent hang must end and leave evidence.
# - One retry, only when the hang happened before the app ran: the verbose log
#   has no Dart VM service address of the app, so the time went to installing
#   or launching it, or to the tool. If the app published its VM service, or a
#   test failed, there is no retry: that is a problem in the app or the test.
#
# Usage: tool/ios-integration-test.sh
# Environment: FLUTTER (default flutter), ATTEMPT_MINUTES (or ATTEMPT_SECONDS,
# for tests), RUNNER_TEMP.
set -uo pipefail

read -ra flutter <<<"${FLUTTER:-flutter}"
attempt_seconds="${ATTEMPT_SECONDS:-$((${ATTEMPT_MINUTES:-10} * 60))}"
log_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/ios-integration"
mkdir -p "$log_dir"

udid="$(xcrun simctl list devices available --json \
  | python3 -I -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
for runtime in sorted(devices, reverse=True):
    if "iOS" not in runtime:
        continue
    for device in devices[runtime]:
        if device["name"].startswith("iPhone"):
            print(device["udid"])
            sys.exit(0)
sys.exit("error: no available iPhone simulator")
')" || exit 1
echo "simulator: $udid"
"${flutter[@]}" --version

reset_simulator() {
  xcrun simctl shutdown all >/dev/null 2>&1 || true
  xcrun simctl erase "$udid"
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" >/dev/null
}

stop_follower() {
  pkill -P "$follower" 2>/dev/null
  kill "$follower" 2>/dev/null
  wait "$follower" 2>/dev/null
}

# attempt <n>: 0 passed, 1 failed, 124 hung before the app ran, 125 hung after
attempt() {
  local log="$log_dir/attempt-$1.log" pid follower elapsed=0 status
  echo "::group::attempt $1: reset the simulator"
  reset_simulator
  echo "::endgroup::"
  # Job control gives flutter its own process group, so the watchdog can stop
  # it with everything it started (xcodebuild, simctl, the Dart VM).
  set -m
  "${flutter[@]}" test integration_test -d "$udid" -r expanded --verbose >"$log" 2>&1 &
  pid=$!
  set +m
  # Verbose lines start with a "[ +12 ms]" timing prefix: strip it, then show
  # only the reporter and the main steps.
  (tail -n +1 -f "$log" 2>/dev/null \
    | sed -l -E 's/^\[[^]]*\] //' \
    | grep --line-buffered -E '^[0-9]+:[0-9]+ \+|Xcode build done|Installing|Launching|VM Service|Error|error:') &
  follower=$!
  while kill -0 "$pid" 2>/dev/null; do
    if ((elapsed >= attempt_seconds)); then
      echo "error: attempt $1 did not finish in $attempt_seconds seconds, stopping it" >&2
      kill -TERM -- "-$pid" 2>/dev/null
      sleep 5
      kill -KILL -- "-$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      stop_follower
      echo "::group::last 200 lines of the verbose log of attempt $1"
      tail -n 200 "$log"
      echo "::endgroup::"
      if grep -qE 'VM Service.*https?://127\.0\.0\.1' "$log"; then
        return 125
      fi
      return 124
    fi
    sleep 5
    elapsed=$((elapsed + 5))
  done
  wait "$pid"
  status=$?
  stop_follower
  if ((status != 0)); then
    echo "::group::last 200 lines of the verbose log of attempt $1"
    tail -n 200 "$log"
    echo "::endgroup::"
    return 1
  fi
  return 0
}

attempt 1
status=$?
if ((status == 124)); then
  echo "The hang came before the app ran (no VM service in the log): retrying once." >&2
  attempt 2
  status=$?
fi
case "$status" in
  0) echo "integration tests passed" ;;
  124) echo "error: the app never started on the simulator, twice" >&2 ;;
  125) echo "error: the app started but the test hung: no retry" >&2 ;;
  *) echo "error: the integration tests failed: no retry" >&2 ;;
esac
exit "$status"
