#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the integration tests on an iOS simulator (macOS with Xcode, CI).
#
# - Attempt 1 shuts the simulator down and boots it; a retry also erases it.
# - flutter runs with the expanded reporter and --verbose; the verbose log goes
#   to a file, and the console shows the reporter and the main tool steps.
# - Each attempt has a watchdog (ATTEMPT_MINUTES, default 16) that measures
#   wall-clock time from the start of flutter, the build included: a
#   healthy attempt took up to about 13.4 minutes (run 48754152862, 8.5 of
#   them in the Xcode build), which the former 12 cut off. Runs on
#   2026-11-21 and 2026-11-28 hung at "Waiting for VM Service port to be
#   available..." after the app had launched: flutter reads the app's VM
#   service address from the simulator's log stream, which failed ("The log
#   reader failed unexpectedly").
# - The cause is a race in flutter_tools 3.50 (ios/simulators.dart, startApp):
#   the log reader starts `simctl spawn <udid> log stream` asynchronously and
#   `simctl launch` runs at once, so an app that prints its address before the
#   stream is attached is never seen (on 2026-11-28 the app logged it 2 s
#   before flutter began waiting, and flutter waited 7 minutes). flutter calls
#   `xcrun` through PATH, so this script puts a shim first in PATH for the run:
#   on `simctl launch` it waits until flutter's log stream for the simulator is
#   running, plus LAUNCH_DELAY_SECONDS (default 5) for it to attach, then
#   calls the real xcrun. If no stream appears within LOG_STREAM_WAIT_SECONDS
#   (default 30) it launches anyway and says so. Every other call goes
#   straight through. Remove the shim when a flutter_tools later than 3.50
#   starts the log stream before `simctl launch`.
# - On a hang the script collects evidence from the simulator itself: the
#   app's process, its own log (log show) and crash reports.
# - One retry, only when that evidence shows the hang is not in the app: the
#   app wrote "Dart VM service is listening" to the simulator log, so it
#   started and the tool missed the address. Without that line, or when a test
#   fails, there is no retry.
#
# Usage: tool/ios-integration-test.sh
# Environment: FLUTTER (default flutter), ATTEMPT_MINUTES, RUNNER_TEMP. For the
# tests in tool/test-tools.sh: ATTEMPT_SECONDS, POLL_SECONDS (default 5),
# KILL_GRACE_SECONDS (default 5), LAUNCH_DELAY_SECONDS and
# LOG_STREAM_WAIT_SECONDS (default 30).
set -uo pipefail

read -ra flutter <<<"${FLUTTER:-flutter}"
attempt_minutes="${ATTEMPT_MINUTES:-16}"
attempt_seconds="${ATTEMPT_SECONDS:-}"
poll_seconds="${POLL_SECONDS:-5}"
kill_grace_seconds="${KILL_GRACE_SECONDS:-5}"
log_stream_wait_seconds="${LOG_STREAM_WAIT_SECONDS:-30}"
launch_delay_seconds="${LAUNCH_DELAY_SECONDS:-5}"
# Every number is checked before any use: bash arithmetic would evaluate a
# crafted value (an array index can hold a command substitution), and two of
# them are written into the shim.
for setting in attempt_minutes poll_seconds kill_grace_seconds log_stream_wait_seconds launch_delay_seconds; do
  if [[ ! "${!setting}" =~ ^[0-9]+$ ]]; then
    echo "error: $setting must be a non-negative integer, got '${!setting}'" >&2
    exit 2
  fi
done
if [[ -z "$attempt_seconds" ]]; then
  attempt_seconds=$((attempt_minutes * 60))
elif [[ ! "$attempt_seconds" =~ ^[0-9]+$ ]]; then
  echo "error: attempt_seconds must be a non-negative integer, got '$attempt_seconds'" >&2
  exit 2
fi
if ((poll_seconds == 0)); then
  echo "error: poll_seconds must be at least 1" >&2
  exit 2
fi
log_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/ios-integration"
# Line-buffered sed: -u in GNU sed (the Linux test job), -l in BSD sed (macOS).
if sed --version >/dev/null 2>&1; then
  sed_unbuffered=-u
else
  sed_unbuffered=-l
fi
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

# The xcrun shim described above. The real xcrun is resolved now, before the
# shim directory goes first in PATH.
real_xcrun="$(command -v xcrun)"
shim_dir="$log_dir/xcrun-shim"
mkdir -p "$shim_dir"
cat >"$shim_dir/xcrun" <<SHIM
#!/bin/bash
if [[ "\${1:-}" == simctl && "\${2:-}" == launch ]]; then
  waited=0
  until pgrep -f "simctl spawn \$3 log stream" >/dev/null; do
    if ((waited >= $log_stream_wait_seconds)); then
      echo "xcrun shim: no log stream for \$3 after ${log_stream_wait_seconds}s, launching anyway" >&2
      exec "$real_xcrun" "\$@"
    fi
    sleep 1
    waited=\$((waited + 1))
  done
  sleep $launch_delay_seconds
  echo "xcrun shim: launching after flutter's log stream started (waited \${waited}s)" >&2
fi
exec "$real_xcrun" "\$@"
SHIM
chmod +x "$shim_dir/xcrun"
"${flutter[@]}" --version

# reset_simulator [erase]
reset_simulator() {
  xcrun simctl shutdown all >/dev/null 2>&1 || true
  if [[ "${1:-}" == erase ]]; then
    xcrun simctl erase "$udid"
  fi
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" >/dev/null
}

# evidence <n>: what the simulator itself saw; returns 0 when the app wrote
# its VM service address to the simulator log
evidence() {
  local system_log="$log_dir/attempt-$1-simulator.log"
  echo "::group::simulator evidence for attempt $1"
  echo "app process:"
  xcrun simctl spawn "$udid" launchctl list 2>/dev/null | grep -i 'zadrya' || echo "  not running"
  echo "crash reports:"
  find "$HOME/Library/Logs/DiagnosticReports" -name 'Runner*' -mmin -30 2>/dev/null | sed 's/^/  /' || true
  xcrun simctl spawn "$udid" log show --last 15m --style compact \
    --predicate 'process == "Runner"' >"$system_log" 2>&1 || true
  echo "simulator log of the app (last 60 lines):"
  tail -n 60 "$system_log"
  echo "::endgroup::"
  grep -qiE 'Dart VM service is listening on' "$system_log"
}

stop_follower() {
  pkill -P "$follower" 2>/dev/null
  kill "$follower" 2>/dev/null
  wait "$follower" 2>/dev/null
}

# attempt <n> [erase]: 0 passed, 1 failed, 124 hung outside the app (the app
# announced its VM service), 125 hung with no proof that the app started
attempt() {
  local log="$log_dir/attempt-$1.log" pid follower start status
  echo "::group::attempt $1: reset the simulator ${2:-}"
  reset_simulator "${2:-}"
  echo "::endgroup::"
  # Job control gives flutter its own process group, so the watchdog can stop
  # it with everything it started (xcodebuild, simctl, the Dart VM).
  set -m
  PATH="$shim_dir:$PATH" "${flutter[@]}" test integration_test -d "$udid" -r expanded --verbose >"$log" 2>&1 &
  pid=$!
  set +m
  # Verbose lines start with a "[ +12 ms]" timing prefix: strip it, then show
  # only the reporter, the main steps and what the system said of the live
  # display, which no test demands (docs/adr/0057-ios-widget-extension.md).
  (tail -n +1 -f "$log" 2>/dev/null \
    | sed "$sed_unbuffered" -E 's/^\[[^]]*\] //' \
    | grep --line-buffered -E '^[0-9]+:[0-9]+ \+|Xcode build done|Installing|Launching|VM Service|xcrun shim|The live display:|Error|error:') &
  follower=$!
  # Wall-clock time: counting poll intervals ran about 11 % slow on a busy
  # runner (run 48754152862 stopped "after 720 seconds" 800 seconds in).
  start=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    if ((SECONDS - start >= attempt_seconds)); then
      echo "error: attempt $1 did not finish in $attempt_seconds seconds, stopping it" >&2
      kill -TERM -- "-$pid" 2>/dev/null
      sleep "$kill_grace_seconds"
      kill -KILL -- "-$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      stop_follower
      echo "::group::last 200 lines of the verbose log of attempt $1"
      tail -n 200 "$log"
      echo "::endgroup::"
      if evidence "$1"; then
        return 124
      fi
      return 125
    fi
    sleep "$poll_seconds"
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
  echo "The app announced its VM service in the simulator log but flutter never connected: the hang is in the tool, retrying once on an erased simulator." >&2
  attempt 2 erase
  status=$?
fi
case "$status" in
  0) echo "integration tests passed" ;;
  124) echo "error: flutter missed the app's VM service twice" >&2 ;;
  125) echo "error: the run hung and nothing shows the app started: no retry" >&2 ;;
  *) echo "error: the integration tests failed: no retry" >&2 ;;
esac
exit "$status"
