# SPDX-License-Identifier: GPL-3.0-or-later
"""Strict reader of pubspec.lock, the file pub generates.

pub writes the lockfile in one fixed layout. This reader accepts only that
layout and fails on anything else, so a hand-edited or unexpected lockfile is
an error instead of being half understood. CI runs `pub get --enforce-lockfile`
first, which fails if the lockfile does not match pubspec.yaml.

Usage: python3 -I tool/pubspec_lock.py <pubspec.lock>
Prints one line per package, tab-separated:
    name  dependency  source  version  origin
where dependency is "direct main", "direct dev", "direct overridden" or
"transitive", and origin is the hosted url, the sdk name, or the git url or
path. Exits 2 if the file does not have the expected layout.
"""

import re
import sys

# Pub package names are lowercase Dart identifiers, which may start with an
# underscore (_fe_analyzer_shared, a dependency of analyzer).
NAME = re.compile(r"^[a-z_][a-z0-9_]*$")
TOP = re.compile(r"^([a-z]+):$")
PACKAGE = re.compile(r"^  ([^ :]+):$")
FIELD = re.compile(r"^    ([a-z-]+):(?: (.*))?$")
SUBFIELD = re.compile(r"^      ([a-z0-9-]+): (.+)$")
SDK = re.compile(r"^  (dart|flutter): (.+)$")

DEPENDENCIES = {"direct main", "direct dev", "direct overridden", "transitive"}
SOURCES = {"hosted", "sdk", "git", "path"}


class LockError(Exception):
    pass


def unquote(value):
    if len(value) >= 2 and value[0] == value[-1] == '"':
        inner = value[1:-1]
        if '"' in inner or "\\" in inner:
            raise LockError(f"unexpected escape in {value}")
        return inner
    if '"' in value or "'" in value:
        raise LockError(f"unexpected quoting in {value}")
    return value


def parse(text):
    packages = {}
    section = None
    package = None
    in_description = False
    for number, line in enumerate(text.splitlines(), 1):
        try:
            if line == "" or line.startswith("#"):
                continue
            match = TOP.match(line)
            if match:
                section = match.group(1)
                if section not in ("packages", "sdks"):
                    raise LockError(f"unknown section {section}")
                package = None
                in_description = False
                continue
            if section == "sdks":
                if not SDK.match(line):
                    raise LockError("unexpected line in sdks")
                continue
            if section != "packages":
                raise LockError("line outside any section")
            match = PACKAGE.match(line)
            if match:
                name = match.group(1)
                if not NAME.match(name) or name in packages:
                    raise LockError(f"invalid or repeated package name {name}")
                package = packages[name] = {"description": {}}
                in_description = False
                continue
            if package is None:
                raise LockError("field outside a package")
            match = FIELD.match(line)
            if match:
                key, value = match.group(1), match.group(2)
                if key in package and key != "description":
                    raise LockError(f"repeated field {key}")
                if key == "description":
                    if value is None:
                        in_description = True
                    else:
                        package["description"] = unquote(value)
                        in_description = False
                    continue
                if key not in ("dependency", "source", "version") or value is None:
                    raise LockError(f"unexpected field {key}")
                package[key] = unquote(value)
                in_description = False
                continue
            match = SUBFIELD.match(line)
            if match and in_description and isinstance(package["description"], dict):
                package["description"][match.group(1)] = unquote(match.group(2))
                continue
            raise LockError("unexpected line")
        except LockError as error:
            raise LockError(f"line {number}: {error}: {line!r}") from None
    if not packages:
        raise LockError("no packages")
    for name, package in packages.items():
        for key in ("dependency", "source", "version"):
            if key not in package:
                raise LockError(f"package {name} has no {key}")
        if package["dependency"] not in DEPENDENCIES:
            raise LockError(f"package {name}: unknown dependency {package['dependency']}")
        if package["source"] not in SOURCES:
            raise LockError(f"package {name}: unknown source {package['source']}")
    return packages


def origin(package):
    description = package["description"]
    if isinstance(description, str):
        return description
    return description.get("url") or description.get("path") or ""


def main(argv):
    if len(argv) != 2:
        print("usage: pubspec_lock.py <pubspec.lock>", file=sys.stderr)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as handle:
            packages = parse(handle.read())
    except (OSError, UnicodeDecodeError, LockError) as error:
        print(f"error: {argv[1]}: {error}", file=sys.stderr)
        return 2
    for name in sorted(packages):
        package = packages[name]
        fields = (name, package["dependency"], package["source"], package["version"], origin(package))
        if any("\t" in field or "\n" in field for field in fields):
            print(f"error: {argv[1]}: control character in package {name}", file=sys.stderr)
            return 2
        print("\t".join(fields))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
