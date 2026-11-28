#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the XCTest suite in ios/RunnerTests (the Swift platform channels) on an
# iOS simulator (macOS with Xcode, CI). It needs the files a Flutter debug
# build generates, so run it after `make build-ios-simulator` and before a
# release build, which switches Generated.xcconfig to release.
#
# The full xcodebuild log goes to a file; the console shows each test case and
# the totals, and the last 200 lines of the log on a failure. A run that
# executes no test fails, so a target that silently drops out of the scheme
# cannot pass.
#
# Usage: tool/ios-native-test.sh
# Environment: RUNNER_TEMP (where the log goes).
set -euo pipefail

log_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/ios-native-test"
mkdir -p "$log_dir"
log="$log_dir/xcodebuild.log"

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
')"
echo "simulator: $udid"

status=0
xcodebuild test \
  -workspace ios/Runner.xcworkspace \
  -scheme Runner \
  -configuration Debug \
  -destination "id=$udid" \
  -only-testing:RunnerTests \
  CODE_SIGNING_ALLOWED=NO >"$log" 2>&1 || status=$?

# Xcode prints "Test Case '...' passed" for serial runs and "Test case '...'
# passed on 'Clone 1 of ...'" for parallel ones (the scheme runs RunnerTests
# in parallel), so the match ignores case.
case_pattern="test case '[^']+' (passed|failed)"
grep -iE "$case_pattern|^Executed [0-9]+ tests?|error:" "$log" || true
if ((status != 0)); then
  echo "::group::last 200 lines of the xcodebuild log"
  tail -n 200 "$log"
  echo "::endgroup::"
  echo "error: xcodebuild test failed with status $status" >&2
  exit "$status"
fi
if ! grep -qiE "$case_pattern" "$log"; then
  echo "::group::last 100 lines of the xcodebuild log"
  tail -n 100 "$log"
  echo "::endgroup::"
  echo "error: xcodebuild test passed but ran no test case" >&2
  exit 1
fi
echo "RunnerTests passed"
