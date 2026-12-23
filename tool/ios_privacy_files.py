# SPDX-License-Identifier: GPL-3.0-or-later
"""The files that give the iOS targets their privacy keys and entitlements.

Called by tool/check-permissions.sh:

    python3 -I tool/ios_privacy_files.py <ios folder>

Reads every Xcode project in the folder and prints one line for each file its
build settings name, in any target and configuration: "plist<TAB>path" for
INFOPLIST_FILE and "entitlements<TAB>path" for CODE_SIGN_ENTITLEMENTS. Exits
with 1 when a key or an entitlement could reach a build past those files, or a
file looks like it does and does not, and with 2 when a project cannot be read.

It does not see what a build phase script changes in the built product.
"""

import os
import re
import sys
from pathlib import Path

FILE_SETTINGS = {
    "INFOPLIST_FILE": "plist",
    "CODE_SIGN_ENTITLEMENTS": "entitlements",
}
# Other ways to add to an Info.plist or to a signature.
OTHER_SETTING = re.compile(
    r"INFOPLIST_KEY_\w*UsageDescription\w*|INFOPLIST_(FILE_CONTENTS|PREFIX_HEADER|PREPROCESS)"
    r"|CODE_SIGN_ENTITLEMENTS_\w+|OTHER_CODE_SIGN_FLAGS"
)
# Folders that tools write and git ignores. A file in one still counts when a
# setting names it.
GENERATED = {
    ".build", ".symlinks", "App.framework", "DerivedData", "Flutter.framework",
    "Pods", "build", "ephemeral",
}  # fmt: skip

TOKEN = re.compile(
    r'\s+|//[^\n]*|/\*.*?\*/|(?P<mark>[{}()=;,])|"(?P<quoted>(?:[^"\\]|\\.)*)"'
    r"|(?P<plain>[\w.$/:+\-]+)",
    re.S,
)


def parse(text):
    """The value of a project file, an OpenStep property list."""
    tokens, position = [], 0
    while position < len(text):
        match = TOKEN.match(text, position)
        if not match:
            raise ValueError(f"unexpected text at offset {position}")
        position = match.end()
        if match["mark"]:
            tokens.append((True, match["mark"]))
        elif match["quoted"] is not None:
            tokens.append((False, re.sub(r"\\(.)", r"\1", match["quoted"], flags=re.S)))
        elif match["plain"]:
            tokens.append((False, match["plain"]))
    tokens.reverse()

    def expect(mark):
        if tokens.pop() != (True, mark):
            raise ValueError(f"expected {mark!r}")

    def value():
        is_mark, token = tokens.pop()
        if not is_mark:
            return token
        if token == "{":
            result = {}
            while tokens[-1] != (True, "}"):
                is_mark, key = tokens.pop()
                if is_mark or key in result:
                    raise ValueError(f"unexpected or repeated key {key!r}")
                expect("=")
                result[key] = value()
                expect(";")
            tokens.pop()
            return result
        if token == "(":
            items = []
            while tokens[-1] != (True, ")"):
                items.append(value())
                if tokens[-1] != (True, ")"):
                    expect(",")
            tokens.pop()
            return items
        raise ValueError(f"unexpected {token!r}")

    result = value()
    if tokens or not isinstance(result, dict):
        raise ValueError("not one dictionary")
    return result


def written(folder):
    """The files and Xcode projects in the folder that no tool writes."""
    for root, folders, files in os.walk(folder):
        folders[:] = sorted(name for name in folders if name not in GENERATED)
        for name in sorted(files):
            yield Path(root, name)


def main(folder):
    ios = Path(folder)
    failures, found = [], {}

    def named(project, configuration, setting, value):
        where = f"{project}: {setting} in {configuration}"
        name = setting.split("[")[0]
        if OTHER_SETTING.fullmatch(name):
            failures.append(f"{where} can add a privacy key or an entitlement: write it in the file")
        elif name in FILE_SETTINGS:
            if not isinstance(value, str) or "$" in value:
                failures.append(f"{where} must be a plain path, found {value!r}")
                return
            path = project.parent.parent / value
            if not path.is_file():
                failures.append(f"{where} names {value!r}, which is not a file")
            elif not path.resolve().is_relative_to(ios.resolve()):
                failures.append(f"{where} names {value!r}, outside {ios}")
            else:
                found.setdefault((FILE_SETTINGS[name], path.resolve()), path)

    files = list(written(ios))
    projects = [path for path in files if path.name == "project.pbxproj"]
    if not projects:
        print(f"error: no Xcode project in {ios}", file=sys.stderr)
        return 2
    for project in projects:
        try:
            content = parse(project.read_text(encoding="utf-8"))
            objects = content["objects"]
            for item in objects.values():
                if item["isa"] == "PBXProject" and item.get("projectDirPath"):
                    failures.append(f"{project}: projectDirPath moves the paths of the project")
                if item["isa"] != "XCBuildConfiguration":
                    continue
                base = objects.get(item.get("baseConfigurationReference"))
                if base and not base["path"].endswith(".xcconfig"):
                    failures.append(f"{project}: the settings file {base['path']} is not an .xcconfig")
                for setting, value in item["buildSettings"].items():
                    named(project, item["name"], setting, value)
        except (OSError, ValueError, KeyError, IndexError, TypeError, AttributeError) as error:
            print(f"error: {project}: cannot be read: {error!r}", file=sys.stderr)
            return 2

    for path in files:
        if path.suffix == ".xcconfig":
            for line in path.read_text(encoding="utf-8").splitlines():
                setting = re.match(r"\s*(\w+)\s*(\[.*)?=", line)
                include = re.match(r"\s*#\s*include\??\s*(.*)", line)
                if setting and (setting[1] in FILE_SETTINGS or OTHER_SETTING.fullmatch(setting[1])):
                    failures.append(f"{path}: {setting[1]} must be set in the project, where it is checked")
                if include and not re.fullmatch(r'"(?!/|.*\.\./)[^"$<]*\.xcconfig"\s*(//.*)?', include[1]):
                    failures.append(f"{path}: includes {include[1]}, which is not checked")

    entitlements = {path for kind, path in found if kind == "entitlements"}
    for path in files:
        is_one = path.suffix.lower() == ".entitlements" or (
            path.suffix.lower() == ".plist" and "entitlements" in path.name.lower()
        )
        if is_one and path.resolve() not in entitlements:
            failures.append(f"{path}: no target names this entitlements file")

    for failure in failures:
        print(f"error: {failure}", file=sys.stderr)
    for (kind, _), path in sorted(found.items(), key=lambda item: str(item[1])):
        print(f"{kind}\t{path}")
    return 1 if failures else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: ios_privacy_files.py <ios folder>")
    sys.exit(main(sys.argv[1]))
