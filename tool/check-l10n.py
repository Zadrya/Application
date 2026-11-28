# SPDX-License-Identifier: GPL-3.0-or-later
"""Missing-translation and hard-coded string lint (docs/SPEC.md, "Non-functional
requirements", i18n: complete English and Spanish, no strings in code).

It fails when:
- an ARB file in the ARB directory has a message key the template lacks, or
  lacks one the template has;
- a message uses other placeholders than the template's message;
- the template has a message without its "@key" metadata or description;
- a Dart file under the source directory passes a string literal with letters
  to a widget that shows it: the first argument of Text, or a named argument
  such as label, tooltip, title or semanticsLabel (see NAMED).

Generated files (lib/l10n/generated, *.g.dart, *.freezed.dart) are skipped. A
line that must keep a literal (a brand name, a debug-only label) ends with
`// l10n-ignore: <reason>`.

Usage: python3 -I tool/check-l10n.py [arb dir] [template] [source dir]
Defaults: lib/l10n app_en.arb lib
"""

import json
import pathlib
import re
import sys

# Named arguments of Flutter widgets whose string value reaches the screen or a
# screen reader.
NAMED = (
    "label",
    "labelText",
    "hintText",
    "helperText",
    "errorText",
    "counterText",
    "prefixText",
    "suffixText",
    "tooltip",
    "message",
    "title",
    "hint",
    "semanticsLabel",
    "semanticLabel",
    "semanticsValue",
    "text",
)

STRING = r"""r?(?:'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*")"""
PATTERNS = (
    re.compile(r"\bText\(\s*(" + STRING + ")"),
    re.compile(r"\b(?:" + "|".join(NAMED) + r")\s*:\s*(" + STRING + ")"),
)
INTERPOLATION = re.compile(r"\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*")
IGNORE = "// l10n-ignore:"
GENERATED = re.compile(r"(^|/)l10n/generated/|\.g\.dart$|\.freezed\.dart$")


def load(path):
    try:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError) as error:
        raise SystemExit(f"error: cannot read {path}: {error}") from None
    if not isinstance(data, dict):
        raise SystemExit(f"error: {path} is not a JSON object")
    return data


def messages(data):
    return {key: value for key, value in data.items() if not key.startswith("@")}


def placeholders(message, declared):
    """The declared placeholder names a message uses, as {name} or {name, ...}.

    Only names declared in the template's metadata count, so a one-word plural
    case body such as =1{Done} is never taken for a placeholder.
    """
    return {
        name
        for name in declared
        if re.search(r"\{\s*" + re.escape(name) + r"\s*[,}]", message)
    }


def check_arb(arb_dir, template_name):
    errors = []
    template_path = arb_dir / template_name
    template = load(template_path)
    expected = messages(template)
    for key, value in expected.items():
        meta = template.get("@" + key)
        if not isinstance(meta, dict) or not meta.get("description"):
            errors.append(f"{template_path}: {key} has no @{key} description")
        if not isinstance(value, str) or not value.strip():
            errors.append(f"{template_path}: {key} is empty")
    others = sorted(p for p in arb_dir.glob("*.arb") if p.name != template_name)
    if not others:
        errors.append(f"{arb_dir}: no translation next to {template_name}")
    for path in others:
        actual = messages(load(path))
        for key in sorted(expected.keys() - actual.keys()):
            errors.append(f"{path}: missing {key}")
        for key in sorted(actual.keys() - expected.keys()):
            errors.append(f"{path}: {key} is not in {template_name}")
        for key in sorted(expected.keys() & actual.keys()):
            value = actual[key]
            meta = template.get("@" + key)
            declared = set((meta if isinstance(meta, dict) else {}).get("placeholders") or {})
            if not isinstance(value, str) or not value.strip():
                errors.append(f"{path}: {key} is empty")
                continue
            used, wanted = placeholders(value, declared), placeholders(expected[key], declared)
            if used != wanted:
                errors.append(
                    f"{path}: {key} uses placeholders {sorted(used)}, "
                    f"{template_name} uses {sorted(wanted)}"
                )
    return errors, len(expected), len(others)


def has_letters(literal):
    body = literal[1:] if literal.startswith("r") else literal
    body = INTERPOLATION.sub("", body[1:-1])
    return any(character.isalpha() for character in body)


def check_sources(source_dir):
    errors = []
    files = 0
    for path in sorted(source_dir.rglob("*.dart")):
        if GENERATED.search(path.as_posix()):
            continue
        files += 1
        lines = path.read_text(encoding="utf-8").splitlines()
        for number, line in enumerate(lines, start=1):
            stripped = line.lstrip()
            if stripped.startswith("//") or IGNORE in line:
                continue
            for pattern in PATTERNS:
                for match in pattern.finditer(line):
                    if has_letters(match.group(1)):
                        errors.append(
                            f"{path}:{number}: user-facing string literal "
                            f"{match.group(1)}: move it to the ARB files"
                        )
    return errors, files


def main(argv):
    if len(argv) > 4:
        print(__doc__, file=sys.stderr)
        return 2
    arb_dir = pathlib.Path(argv[1] if len(argv) > 1 else "lib/l10n")
    template = argv[2] if len(argv) > 2 else "app_en.arb"
    source_dir = pathlib.Path(argv[3] if len(argv) > 3 else "lib")
    if not (arb_dir / template).is_file() or not source_dir.is_dir():
        print(f"error: {arb_dir / template} or {source_dir} not found", file=sys.stderr)
        return 2
    arb_errors, keys, translations = check_arb(arb_dir, template)
    source_errors, files = check_sources(source_dir)
    for error in arb_errors + source_errors:
        print(f"error: {error}", file=sys.stderr)
    if arb_errors or source_errors:
        return 1
    print(
        f"l10n: {keys} messages in {template} and {translations} translation(s), "
        f"no user-facing literal in {files} Dart files"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
