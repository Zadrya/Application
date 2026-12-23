#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Pinned permission list (docs/SPEC.md, "Non-functional requirements"): fails if
# a merged Android manifest requests a permission, an Info.plist declares a
# privacy usage key, or an iOS target claims an entitlement, that
# tool/permissions.allowed does not allow.
#
# The debug manifest may hold `android` and `android-debug` entries, the
# release manifest only `android` entries. Merged manifests include what every
# plugin adds, so they come from a build (`make permissions` builds them).
#
# Usage: tool/check-permissions.sh <debug manifest> <release manifest> <ios> [allowlist]
#   ios  the folder of the Xcode project: checks every Info.plist and
#        entitlements file its build settings name, and fails when one could
#        be missed (tool/ios_privacy_files.py); or a single Info.plist
set -euo pipefail

if [[ $# -lt 3 || $# -gt 4 ]]; then
  echo "usage: $0 <debug manifest> <release manifest> <ios folder or Info.plist> [allowlist]" >&2
  exit 2
fi
debug_manifest="$1"
release_manifest="$2"
ios="$3"
allowlist="${4:-tool/permissions.allowed}"
tool_dir="$(dirname "$0")"

for file in "$debug_manifest" "$release_manifest" "$ios" "$allowlist"; do
  if [[ ! -f "$file" && ! ("$file" == "$ios" && -d "$file") ]]; then
    echo "error: $file not found" >&2
    exit 2
  fi
done

# The names requested by <uses-permission>, <uses-permission-sdk-23> and
# <uses-permission-sdk-m>, read with an XML parser so entities, comments and
# line breaks cannot hide one. A name without the android: namespace counts
# too. A file that is not well-formed XML is an error.
manifest_permissions() {
  python3 -I -c '
import sys
import xml.etree.ElementTree as ET
ANDROID = "{http://schemas.android.com/apk/res/android}"
TAGS = {"uses-permission", "uses-permission-sdk-23", "uses-permission-sdk-m"}
try:
    root = ET.parse(sys.argv[1]).getroot()
except (ET.ParseError, OSError) as error:
    sys.exit(f"error: {sys.argv[1]}: {error}")
names = set()
for element in root.iter():
    if element.tag in TAGS:
        name = element.get(ANDROID + "name") or element.get("name")
        if not name:
            sys.exit(f"error: {sys.argv[1]}: <{element.tag}> without a name")
        names.add(name)
print("\n".join(sorted(names)))
' "$1"
}

# Info.plist keys that ask the user for access to something private, at any
# depth, read with plistlib (XML or binary plist), so the decoded key is what
# is compared.
plist_privacy_keys() {
  python3 -I -c '
import plistlib
import sys
try:
    with open(sys.argv[1], "rb") as handle:
        plist = plistlib.load(handle)
except (plistlib.InvalidFileException, OSError, ValueError) as error:
    sys.exit(f"error: {sys.argv[1]}: {error}")
keys = set()
def walk(value):
    if isinstance(value, dict):
        for key, item in value.items():
            if "UsageDescription" in key:
                keys.add(key)
            walk(item)
    elif isinstance(value, list):
        for item in value:
            walk(item)
walk(plist)
print("\n".join(sorted(keys)))
' "$1"
}

# The entitlements of a target, one "key=value" line for each value, so a new
# app group counts as a new entry. A nested value is written as JSON, and an
# empty list as "key=[]".
entitlements() {
  python3 -I -c '
import json
import plistlib
import sys
try:
    with open(sys.argv[1], "rb") as handle:
        plist = plistlib.load(handle)
    if not isinstance(plist, dict):
        raise ValueError("not a dictionary")
except (plistlib.InvalidFileException, OSError, ValueError) as error:
    sys.exit(f"error: {sys.argv[1]}: {error}")
def text(value):
    return value if isinstance(value, str) else json.dumps(value, default=str)
found = set()
for key, value in plist.items():
    for item in value if isinstance(value, list) and value else [value]:
        found.add(f"{key}={text(item)}")
print("\n".join(sorted(found)))
' "$1"
}

# allowed <scope...>: the names allowed for any of these scopes
allowed() {
  sed -e 's/#.*//' "$allowlist" | awk -v scopes=" $* " 'NF >= 2 && index(scopes, " " $1 " ") { print $2 }' \
    | LC_ALL=C sort -u
}

# compare <label> <found> <allowed>
compare() {
  local unexpected
  unexpected="$(LC_ALL=C comm -23 <(printf '%s\n' "$2") <(printf '%s\n' "$3") | grep -v '^$' || true)"
  if [[ -n "$unexpected" ]]; then
    echo "error: $1 declares entries not allowed by $allowlist:" >&2
    while IFS= read -r name; do echo "  $name" >&2; done <<<"$unexpected"
    failures=$((failures + 1))
  else
    echo "permissions: $1 ok ($(printf '%s\n' "$2" | grep -c . || true) entries)"
  fi
}

debug_found="$(manifest_permissions "$debug_manifest")" || exit 2
release_found="$(manifest_permissions "$release_manifest")" || exit 2
failures=0
if [[ -d "$ios" ]]; then
  status=0
  # Its errors do not stop the check: the files it found are read too.
  ios_files="$(python3 -I "$tool_dir/ios_privacy_files.py" "$ios")" || status=$?
  if ((status == 1)); then
    failures=1
  elif ((status != 0)); then
    exit 2
  fi
else
  ios_files="plist"$'\t'"$ios"
fi

compare "the debug Android manifest" "$debug_found" "$(allowed android android-debug)"
compare "the release Android manifest" "$release_found" "$(allowed android)"
while IFS=$'\t' read -r kind file; do
  case "$kind" in
    plist)
      found="$(plist_privacy_keys "$file")" || exit 2
      compare "$file" "$found" "$(allowed ios)"
      ;;
    entitlements)
      found="$(entitlements "$file")" || exit 2
      compare "$file" "$found" "$(allowed ios-entitlement)"
      ;;
  esac
done <<<"$ios_files"

if ((failures > 0)); then
  echo "Every permission is a privacy decision: discuss it in a pull request before adding it to $allowlist." >&2
  exit 1
fi
