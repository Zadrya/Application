#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Device family and orientation (docs/SPEC.md, "Non-functional requirements":
# phones in portrait, iPad and tablets in compatibility mode; ADR 0006).
# Fails when:
# - a launcher activity (action MAIN, category LAUNCHER) of a merged Android
#   manifest has no android:screenOrientation="portrait";
# - Info.plist allows any orientation but UIInterfaceOrientationPortrait, or
#   has an iPad orientation list (the app is iPhone-only, iPadOS runs it in
#   its compatibility window).
# Files are parsed (XML, plistlib), never grepped.
#
# Usage: tool/check-orientation.sh <Info.plist> <merged manifest>...
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: $0 <Info.plist> <merged manifest>..." >&2
  exit 2
fi

python3 -I -c '
import plistlib
import sys
import xml.etree.ElementTree as ET

ANDROID = "{http://schemas.android.com/apk/res/android}"
failures = 0

def fail(message):
    global failures
    print(f"error: {message}", file=sys.stderr)
    failures += 1

info_plist, manifests = sys.argv[1], sys.argv[2:]
try:
    with open(info_plist, "rb") as handle:
        plist = plistlib.load(handle)
except (plistlib.InvalidFileException, OSError, ValueError) as error:
    sys.exit(f"error: {info_plist}: {error}")
orientations = plist.get("UISupportedInterfaceOrientations")
if orientations != ["UIInterfaceOrientationPortrait"]:
    fail(f"{info_plist}: UISupportedInterfaceOrientations must be only portrait, found {orientations}")
for key in plist:
    if key.startswith("UISupportedInterfaceOrientations~"):
        fail(f"{info_plist}: {key} must not exist, the app is iPhone-only")

for manifest in manifests:
    try:
        root = ET.parse(manifest).getroot()
    except (ET.ParseError, OSError) as error:
        sys.exit(f"error: {manifest}: {error}")
    launchers = 0
    for activity in root.iter():
        if activity.tag not in ("activity", "activity-alias"):
            continue
        is_launcher = any(
            any(a.get(ANDROID + "name") == "android.intent.action.MAIN" for a in f.iter("action"))
            and any(c.get(ANDROID + "name") == "android.intent.category.LAUNCHER" for c in f.iter("category"))
            for f in activity.iter("intent-filter")
        )
        if not is_launcher:
            continue
        launchers += 1
        name = activity.get(ANDROID + "name")
        orientation = activity.get(ANDROID + "screenOrientation")
        if orientation != "portrait":
            fail(f"{manifest}: launcher activity {name} has screenOrientation {orientation!r}, expected \"portrait\"")
    if launchers == 0:
        fail(f"{manifest}: no launcher activity found")

if failures:
    sys.exit(1)
print(f"orientation: portrait only in Info.plist and in {len(manifests)} merged manifest(s)")
' "$@"
