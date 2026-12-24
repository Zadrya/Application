#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the XCTest suite in ios/RunnerTests (the Swift platform channels) on an
# iOS simulator (macOS with Xcode, CI). It needs the files a Flutter debug
# build generates, so run it after `make build-ios-simulator` and before a
# release build, which switches Generated.xcconfig to release.
#
# The tests run in one simulator, not in parallel clones, whose output
# xcodebuild leaves out of its log: the reason of a failure and what a test
# prints would be lost.
#
# The app is signed ad hoc, so that it has its entitlements: without signing
# Xcode leaves them out and the app group does not resolve (ADR 0057). The
# identity "-" needs no Apple account, certificate, team or profile. xcodebuild
# puts this build in its own DerivedData, not in build/ios, where flutter put
# the unsigned one, so that app is not the one tested.
#
# The full xcodebuild log goes to a file; the console shows each test case,
# the totals and what the app group test found (ADR 0057), and the last 200
# lines of the log on a failure. A run that passes fewer than MIN_TESTS test
# cases fails, so a target, a class or a case that silently drops out of the
# scheme cannot pass: raise MIN_TESTS when you add cases.
#
# Usage: tool/ios-native-test.sh
# Environment: RUNNER_TEMP (where the log goes), MIN_TESTS (default 71).
set -euo pipefail

log_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/ios-native-test"
mkdir -p "$log_dir"
log="$log_dir/xcodebuild.log"
min_tests="${MIN_TESTS:-71}"
if [[ ! "$min_tests" =~ ^[1-9][0-9]*$ ]]; then
  echo "error: MIN_TESTS must be a positive integer, got '$min_tests'" >&2
  exit 2
fi

udid="$(xcrun simctl list devices available --json \
  | python3 -I -c '
import json, sys
import re
devices = json.load(sys.stdin)["devices"]
# Runtimes look like com.apple.CoreSimulator.SimRuntime.iOS-26-1: newest
# first by numeric version, so iOS 26 comes before iOS 9.
def version(runtime):
    match = re.search(r"\.iOS-([0-9-]+)$", runtime)
    return tuple(int(part) for part in match.group(1).split("-") if part) if match else None
for runtime in sorted((r for r in devices if version(r)), key=version, reverse=True):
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
  -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES >"$log" 2>&1 || status=$?

# Xcode prints "Test Case '...' passed" for serial runs and "Test case '...'
# passed on 'Clone 1 of ...'" for parallel ones, so the match ignores case.
case_pattern="test case '[^']+' (passed|failed)"
grep -iE "$case_pattern|^Executed [0-9]+ tests?|app group: |error:" "$log" || true
# The app's own output can share a line with another process, or be lost.
if ! grep -q "app group: " "$log"; then
  echo "warning: the log has no \"app group:\" line, so what AppGroupTests found is not shown: only its result says whether the container resolves" >&2
fi
if ((status != 0)); then
  echo "::group::last 200 lines of the xcodebuild log"
  tail -n 200 "$log"
  echo "::endgroup::"
  echo "error: xcodebuild test failed with status $status" >&2
  exit "$status"
fi
passed="$(grep -ciE "test case '[^']+' passed" "$log" || true)"
failed="$(grep -ciE "test case '[^']+' failed" "$log" || true)"
if ((failed > 0 || passed < min_tests)); then
  echo "::group::last 100 lines of the xcodebuild log"
  tail -n 100 "$log"
  echo "::endgroup::"
  echo "error: $passed test case(s) passed and $failed failed, expected at least $min_tests passing and none failing" >&2
  exit 1
fi
echo "RunnerTests passed: $passed test cases"
