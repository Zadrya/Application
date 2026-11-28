#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Device family and orientation (docs/SPEC.md, "Non-functional requirements":
# phones in portrait, iPad and tablets in compatibility mode; ADR 0006).
# Fails when:
# - a build configuration of the Runner target does not resolve to
#   TARGETED_DEVICE_FAMILY = 1 (iPhone only) in project.pbxproj; the target's
#   own setting counts, otherwise the project-level one it inherits;
# - Info.plist allows any orientation but UIInterfaceOrientationPortrait, or
#   has an iPad orientation list (the app is iPhone-only, iPadOS runs it in
#   its compatibility window);
# - a launcher activity (action MAIN, category LAUNCHER) of a merged Android
#   manifest has no android:screenOrientation="portrait";
# - a launcher activity (for an alias, its target activity) does not resolve
#   android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY to "true",
#   from its own <property> or else the <application>'s, which keeps the
#   portrait lock on large screens;
# - a merged manifest has no numeric uses-sdk targetSdkVersion, or one of 37
#   or higher, where Android ignores that property (ADR 0006 must be replaced
#   by a new decision first).
# Files are parsed (XML, plistlib, the pbxproj object layout Xcode writes),
# never grepped for a line.
#
# Usage: tool/check-orientation.sh <Info.plist> <project.pbxproj> <merged manifest>...
set -euo pipefail

if [[ $# -lt 3 ]]; then
  echo "usage: $0 <Info.plist> <project.pbxproj> <merged manifest>..." >&2
  exit 2
fi

python3 -I "$(dirname "$0")/check_orientation.py" "$@"
