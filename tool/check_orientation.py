# SPDX-License-Identifier: GPL-3.0-or-later
"""Device family and orientation check, called by tool/check-orientation.sh.

Usage: python3 -I tool/check_orientation.py <Info.plist> <project.pbxproj> <merged manifest>...
"""
import plistlib
import re
import sys
import xml.etree.ElementTree as ET

ANDROID = "{http://schemas.android.com/apk/res/android}"
failures = 0

def fail(message):
    global failures
    print(f"error: {message}", file=sys.stderr)
    failures += 1

info_plist, pbxproj, manifests = sys.argv[1], sys.argv[2], sys.argv[3:]

# project.pbxproj: objects are "ID /* comment */ = {" ... "\n\t\t};" at two
# tabs; nested dictionaries close deeper, so this split is exact for the
# layout Xcode writes. Anything unexpected is an error, not a pass.
try:
    with open(pbxproj, encoding="utf-8") as handle:
        text = handle.read()
except OSError as error:
    sys.exit(f"error: {pbxproj}: {error}")
objects = {
    match.group(1): match.group(2)
    for match in re.finditer(r"^\t\t([0-9A-F]{24}) (?:/\*.*?\*/ )?= \{\n(.*?)\n\t\t\};$", text, re.M | re.S)
}
def field(body, key):
    match = re.search(r"^\t\t\t" + key + r" = ([^;]+);", body, re.M)
    return match.group(1).split(" /*")[0].strip() if match else None
def configurations(list_id):
    body = objects.get(list_id or "", "")
    match = re.search(r"buildConfigurations = \((.*?)\);", body, re.S)
    if not match:
        sys.exit(f"error: {pbxproj}: configuration list {list_id} not found")
    result = {}
    for config_id in re.findall(r"[0-9A-F]{24}", match.group(1)):
        body = objects.get(config_id)
        if body is None:
            sys.exit(f"error: {pbxproj}: build configuration {config_id} not found")
        setting = re.search(r"^\t\t\t\tTARGETED_DEVICE_FAMILY = ([^;]+);", body, re.M)
        result[field(body, "name")] = setting.group(1).strip().strip(chr(34)) if setting else None
    return result
project = [b for b in objects.values() if field(b, "isa") == "PBXProject"]
runner = [b for b in objects.values() if field(b, "isa") == "PBXNativeTarget" and field(b, "name") == "Runner"]
if len(project) != 1 or len(runner) != 1:
    sys.exit(f"error: {pbxproj}: expected one project and one Runner target")
project_settings = configurations(field(project[0], "buildConfigurationList"))
runner_settings = configurations(field(runner[0], "buildConfigurationList"))
if not runner_settings:
    sys.exit(f"error: {pbxproj}: the Runner target has no build configuration")
for name, value in sorted(runner_settings.items()):
    effective = value if value is not None else project_settings.get(name)
    if effective != "1":
        fail(f"{pbxproj}: Runner configuration {name} has TARGETED_DEVICE_FAMILY {effective!r}, expected \"1\" (iPhone only)")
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

# ADR 0006: the opt-out that keeps the portrait lock on large screens. Android
# reads it from the <activity> and, when the activity has none, from the
# <application>. It is ignored from targetSdk 37, so a target of 37 or higher
# fails until a new decision replaces ADR 0006.
RESIZABILITY = "android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY"
TARGET_SDK_LIMIT = 37

def resizability(element):
    values = [p.get(ANDROID + "value") for p in element.findall("property") if p.get(ANDROID + "name") == RESIZABILITY]
    return values[-1] if values else None

def qualified(name, package):
    return package + name if name and name.startswith(".") else name

for manifest in manifests:
    try:
        root = ET.parse(manifest).getroot()
    except (ET.ParseError, OSError) as error:
        sys.exit(f"error: {manifest}: {error}")
    package = root.get("package") or ""
    sdk = root.find("uses-sdk")
    target = sdk.get(ANDROID + "targetSdkVersion") if sdk is not None else None
    if target is None:
        fail(f"{manifest}: no uses-sdk targetSdkVersion found")
    elif not target.isdecimal():
        fail(f"{manifest}: targetSdkVersion {target!r} is not a number")
    elif int(target) >= TARGET_SDK_LIMIT:
        fail(f"{manifest}: targetSdkVersion {target} ignores {RESIZABILITY} (from {TARGET_SDK_LIMIT}); raising it needs a new decision replacing ADR 0006")
    applications = root.findall("application")
    application = applications[0] if len(applications) == 1 else None
    if application is None:
        fail(f"{manifest}: expected one application element")
    activities = {
        qualified(a.get(ANDROID + "name"), package): a
        for a in (application.findall("activity") if application is not None else [])
    }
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
        # An alias runs its target activity, which is where Android reads both:
        # an alias has no screenOrientation of its own.
        launched = activity
        if activity.tag == "activity-alias":
            launched = activities.get(qualified(activity.get(ANDROID + "targetActivity"), package))
            if launched is None:
                fail(f"{manifest}: launcher alias {name} has no target activity in the application")
                continue
        orientation = launched.get(ANDROID + "screenOrientation")
        if orientation != "portrait":
            fail(f"{manifest}: launcher activity {name} has screenOrientation {orientation!r}, expected \"portrait\"")
        value = resizability(launched)
        if value is None and application is not None:
            value = resizability(application)
        if value != "true":
            fail(f"{manifest}: launcher activity {name} has {RESIZABILITY} {value!r}, expected \"true\" (ADR 0006)")
    if launchers == 0:
        fail(f"{manifest}: no launcher activity found")

if failures:
    sys.exit(1)
print(f"orientation: iPhone only in {len(runner_settings)} Runner configurations, portrait only in Info.plist and in {len(manifests)} merged manifest(s), restricted resizability below targetSdk {TARGET_SDK_LIMIT}")
