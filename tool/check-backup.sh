#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Android backup exclusion (docs/SPEC.md, "Backup exclusion"; ADR 0012).
# Fails when, in a merged Android manifest, the <application>:
# - has no android:allowBackup="false" (Auto Backup and adb backup);
# - has no android:fullBackupContent="false" (Android 11 and earlier);
# - has no android:dataExtractionRules="@xml/<name>" (Android 12 and later),
#   or the file res/xml/<name>.xml is missing;
# and when that rules file:
# - is not a <data-extraction-rules> with exactly one <cloud-backup> and one
#   <device-transfer>, and nothing else;
# - has an <include> anywhere, or an element other than <exclude> in a section;
# - does not exclude every domain whole (path ".") in both sections.
# Files are parsed as XML, never grepped for a line.
#
# Usage: tool/check-backup.sh <res directory> <merged manifest>...
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: $0 <res directory> <merged manifest>..." >&2
  exit 2
fi

python3 -I "$(dirname "$0")/check_backup.py" "$@"
