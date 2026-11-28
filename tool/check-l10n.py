# SPDX-License-Identifier: GPL-3.0-or-later
"""Missing-translation and hard-coded string lint (docs/SPEC.md, "Non-functional
requirements", i18n: complete English and Spanish, no strings in code).

It fails when:
- an ARB file in the ARB directory has a message key the template lacks, or
  lacks one the template has;
- a message uses other placeholders than the template's message;
- the template has a message without its "@key" metadata or description;
- a Dart file under the source directory passes a string literal with letters
  to a widget that shows it: the first argument of Text, SelectableText or
  Text.rich, or a named argument such as label, tooltip, message, title, text
  (TextSpan) or semanticsLabel (see NAMED).

Each file is read whole by a small Dart lexer (see lex), so a literal on the
line after `Text(` or `message:`, as `dart format` writes it, is found, and so
are raw and triple-quoted strings. Comments are ignored, and so is anything
inside another string. Errors give the line of the literal.

Generated files (lib/l10n/generated, *.g.dart, *.freezed.dart) are skipped. A
literal that must stay (a brand name, a debug-only label) needs a trailing
comment on its own line, outside any string, matching
`// l10n-ignore: <reason>` with a non-empty reason.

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

# Widgets whose first positional argument is shown text.
POSITIONAL = ("Text", "SelectableText", "Text.rich")

# Where a string literal starting right after the match is user-facing. The
# patterns run on the code view of a file, where comments and string contents
# are blanked, so they never match inside either.
PATTERNS = (
    re.compile(
        r"(?<![\w$.])(?:" + "|".join(re.escape(name) for name in POSITIONAL) + r")\(\s*"
    ),
    re.compile(r"(?<![\w$.])(?:" + "|".join(NAMED) + r")\s*:\s*"),
)
IGNORE = re.compile(r"^//\s*l10n-ignore:\s*\S.*$")
IDENTIFIER = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
STRING_FILLER = "\0"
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


class Lexer:
    """Splits Dart source into code, comments and string literals.

    After run(): `code` is the source with every comment blanked with spaces
    and every string literal with STRING_FILLER (newlines kept, so offsets and
    line numbers still match),
    `strings` maps the start offset of each top-level string literal to
    (end offset, constant text), where the constant text leaves out
    interpolations, and `line_comments` maps a line number to the text of the
    `//` comment on it. Literals nested in an interpolation are blanked but not
    listed: they are not what the widget is given.
    """

    def __init__(self, source):
        self.source = source
        self.code = list(source)
        self.strings = {}
        self.line_comments = {}
        self.position = 0

    def blank(self, start, end, filler=" "):
        """Replaces source[start:end] in the code view, keeping newlines."""
        for index in range(start, end):
            if self.code[index] != "\n":
                self.code[index] = filler

    def line_of(self, offset):
        return self.source.count("\n", 0, offset) + 1

    def run(self):
        self.lex_until(None)
        return self

    def lex_until(self, closing):
        """Lexes code until `closing` (the } of an interpolation) or the end."""
        source = self.source
        depth = 0
        while self.position < len(source):
            character = source[self.position]
            pair = source[self.position : self.position + 2]
            if pair == "//":
                end = source.find("\n", self.position)
                end = len(source) if end == -1 else end
                if closing is None:
                    # A comment inside an interpolation is inside a string.
                    self.line_comments.setdefault(
                        self.line_of(self.position), source[self.position : end]
                    )
                self.blank(self.position, end)
                self.position = end
            elif pair == "/*":
                self.block_comment()
            elif character in "'\"" or (character == "r" and source[self.position + 1 : self.position + 2] in ("'", '"')
                                          and not self.after_identifier()):
                start = self.position
                text = self.string()
                if closing is None:
                    self.strings[start] = (self.position, text)
                # Not whitespace, so the patterns' \\s* stops at a literal.
                self.blank(start, self.position, STRING_FILLER)
            elif closing and character == "{":
                depth += 1
                self.position += 1
            elif closing and character == "}":
                if depth == 0:
                    return
                depth -= 1
                self.position += 1
            else:
                self.position += 1

    def after_identifier(self):
        """True when the r at the current position ends a longer identifier."""
        return self.position > 0 and (self.source[self.position - 1].isalnum() or self.source[self.position - 1] in "_$")

    def block_comment(self):
        """Skips a block comment, which Dart lets nest."""
        start = self.position
        depth = 0
        while self.position < len(self.source):
            pair = self.source[self.position : self.position + 2]
            if pair == "/*":
                depth += 1
                self.position += 2
            elif pair == "*/":
                depth -= 1
                self.position += 2
                if depth == 0:
                    break
            else:
                self.position += 1
        self.blank(start, self.position)

    def string(self):
        """Reads one string literal and returns its constant text."""
        source = self.source
        raw = source[self.position] == "r"
        if raw:
            self.position += 1
        quote = source[self.position]
        delimiter = quote * 3 if source.startswith(quote * 3, self.position) else quote
        self.position += len(delimiter)
        text = []
        while self.position < len(source):
            if source.startswith(delimiter, self.position):
                self.position += len(delimiter)
                break
            character = source[self.position]
            if character == "\n" and len(delimiter) == 1:
                break  # unterminated: stop at the end of the line
            if not raw and character == "\\":
                text.append(source[self.position : self.position + 2])
                self.position += 2
            elif not raw and source.startswith("${", self.position):
                self.position += 2
                self.lex_until("}")
                self.position += 1
            elif not raw and character == "$":
                identifier = IDENTIFIER.match(source, self.position + 1)
                self.position = identifier.end() if identifier else self.position + 1
            else:
                text.append(character)
                self.position += 1
        return "".join(text)


def check_sources(source_dir):
    errors = []
    files = 0
    for path in sorted(source_dir.rglob("*.dart")):
        if GENERATED.search(path.as_posix()):
            continue
        files += 1
        source = path.read_text(encoding="utf-8")
        lexer = Lexer(source).run()
        code = "".join(lexer.code)
        for pattern in PATTERNS:
            for match in pattern.finditer(code):
                literal = lexer.strings.get(match.end())
                if literal is None:
                    continue
                end, text = literal
                if not any(character.isalpha() for character in text):
                    continue
                line = lexer.line_of(match.end())
                comment = lexer.line_comments.get(line, "")
                if IGNORE.match(comment):
                    continue
                shown = source[match.end() : end].split("\n")[0]
                errors.append(
                    f"{path}:{line}: user-facing string literal "
                    f"{shown}: move it to the ARB files"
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
