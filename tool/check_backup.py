# SPDX-License-Identifier: GPL-3.0-or-later
"""Android backup exclusion check, called by tool/check-backup.sh.

Usage: python3 -I tool/check_backup.py <res directory> <merged manifest>...
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

ANDROID = "{http://schemas.android.com/apk/res/android}"
# Every domain a data extraction rule can name (developer.android.com,
# "Back up user data with Auto Backup", XML syntax for Android 12 and later).
DOMAINS = {
    "root", "file", "database", "sharedpref", "external",
    "device_root", "device_file", "device_database", "device_sharedpref",
}
SECTIONS = ("cloud-backup", "device-transfer")
failures = 0

def fail(message):
    global failures
    print(f"error: {message}", file=sys.stderr)
    failures += 1

def check_rules(path):
    """Checks one data extraction rules file; returns nothing, counts failures."""
    try:
        root = ET.parse(path).getroot()
    except (ET.ParseError, OSError) as error:
        fail(f"{path}: {error}")
        return
    if root.tag != "data-extraction-rules":
        fail(f"{path}: root element is <{root.tag}>, expected <data-extraction-rules>")
        return
    for element in root.iter("include"):
        fail(f"{path}: <include domain={element.get('domain')!r}> lets data out, no include is allowed")
    for child in root:
        if child.tag not in SECTIONS:
            fail(f"{path}: unexpected <{child.tag}> in <data-extraction-rules>")
    for section in SECTIONS:
        found = root.findall(section)
        if len(found) != 1:
            fail(f"{path}: expected one <{section}>, found {len(found)}")
            continue
        excluded = set()
        for element in found[0]:
            if element.tag == "include":
                continue  # already reported above
            if element.tag != "exclude":
                fail(f"{path}: unexpected <{element.tag}> in <{section}>")
                continue
            domain = element.get("domain")
            if domain not in DOMAINS:
                fail(f"{path}: <{section}> excludes unknown domain {domain!r}")
            elif element.get("path") == ".":
                excluded.add(domain)
        missing = sorted(DOMAINS - excluded)
        if missing:
            fail(f"{path}: <{section}> does not exclude these domains whole (path \".\"): {', '.join(missing)}")

res_dir, manifests = sys.argv[1], sys.argv[2:]
checked = set()
for manifest in manifests:
    try:
        root = ET.parse(manifest).getroot()
    except (ET.ParseError, OSError) as error:
        sys.exit(f"error: {manifest}: {error}")
    applications = root.findall("application")
    if len(applications) != 1:
        fail(f"{manifest}: expected one application element, found {len(applications)}")
        continue
    application = applications[0]
    for attribute in ("allowBackup", "fullBackupContent"):
        value = application.get(ANDROID + attribute)
        if value != "false":
            fail(f"{manifest}: android:{attribute} is {value!r}, expected \"false\"")
    rules = application.get(ANDROID + "dataExtractionRules")
    match = re.fullmatch(r"@xml/([a-z0-9_]+)", rules or "")
    if not match:
        fail(f"{manifest}: android:dataExtractionRules is {rules!r}, expected \"@xml/<name>\"")
        continue
    path = os.path.join(res_dir, "xml", match.group(1) + ".xml")
    if not os.path.isfile(path):
        fail(f"{manifest}: android:dataExtractionRules points to {path}, which does not exist")
        continue
    if path not in checked:
        checked.add(path)
        check_rules(path)

if failures:
    sys.exit(1)
print(f"backup: Auto Backup off and every domain excluded from cloud backup and device transfer in {len(manifests)} merged manifest(s)")
