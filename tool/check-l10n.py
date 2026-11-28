# SPDX-License-Identifier: GPL-3.0-or-later
"""Missing-translation and hard-coded string lint (docs/SPEC.md, "Non-functional
requirements", i18n: complete English and Spanish, no strings in code).

It fails when:
- an ARB file in the ARB directory has a message key the template lacks, or
  lacks one the template has;
- a message uses other placeholders than the template's message;
- the template has a message without its "@key" metadata or description;
- a Dart file under the source directory passes a string literal with letters
  to a widget that shows it: in a positional argument of Text, SelectableText
  or Text.rich, or in a named argument such as label, tooltip, message, title,
  text (TextSpan) or semanticsLabel (see NAMED).

Each file is read whole by a small Dart lexer (see Lexer): comments are
ignored, and so is anything inside another string or an interpolation. The
whole argument expression is scanned, up to the next comma or closing bracket
at its own bracket depth, and every literal that can become the value counts:
a literal on the line after `Text(` or `message:` (as `dart format` writes
it), both branches of `on ? 'On' : 'Off'`, each part of `'a' + 'b'` or of
adjacent literals, raw and triple-quoted strings, and positional arguments
after a named one. Two kinds of bracket are transparent, so literals inside
them count too (see top_level_literals):
- grouping parentheses, a `(` with no identifier, `>`, `)` or `]` before it
  (`('Hello')`, `a ? 'A' : (b ? 'B' : 'C')`); a closure inside one, as in
  `(() => 'x')()`, is therefore checked as well;
- the body of a switch expression, where the value after each arm's `=>`
  counts and its pattern does not (`switch (s) { A() => 'Hello', _ => 'Bye' }`).
Every other bracket hides its literals: a call (a date pattern in
`DateFormat('HH:mm')`), a collection (`['a', 'b'][i]`, a map or a set) and a
block. Errors give the line of the literal.

Known limit: a literal inside an interpolation is not checked, so
`Text('${'Hidden'}')` passes; the lexer blanks interpolations as code that
computes the value.

Generated files (lib/l10n/generated, *.g.dart, *.freezed.dart) are skipped. A
literal that must stay (a brand name, a debug-only label) needs a trailing
comment on the line where the literal starts, outside any string or
interpolation, matching `// l10n-ignore: <reason>` with a non-empty reason.
One such comment covers every literal that starts on its line.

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

# Widgets whose positional arguments are shown text.
POSITIONAL = ("Text", "SelectableText", "Text.rich")

# The patterns run on the code view of a file, where comments and string
# contents are blanked, so they never match inside either. A call matches up to
# its opening parenthesis, a named argument (after `(` or `,`, so never the
# middle of a ternary) up to its colon.
CALL = re.compile(
    r"(?<![\w$.])(?:" + "|".join(re.escape(name) for name in POSITIONAL) + r")\s*\("
)
NAMED_ARGUMENT = re.compile(r"[(,]\s*(?:" + "|".join(NAMED) + r")\s*:")
NAME_COLON = re.compile(r"\s*[A-Za-z_$][\w$]*\s*:(?!:)")
OPENING = "([{"
CLOSING = ")]}"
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


def argument_end(code, start):
    """The end of the argument expression that starts at `start`: the first
    comma or unmatched closing bracket at its own bracket depth."""
    depth = 0
    for index in range(start, len(code)):
        character = code[index]
        if character in OPENING:
            depth += 1
        elif character in CLOSING:
            if depth == 0:
                return index
            depth -= 1
        elif character == "," and depth == 0:
            return index
    return len(code)


def previous_token_end(code, index):
    """The index of the last non-whitespace character before `index`, or -1."""
    index -= 1
    while index >= 0 and code[index].isspace():
        index -= 1
    return index


def is_grouping(code, index):
    """True when the ( at `index` groups an expression instead of starting
    the arguments of a call.

    It is a call when something callable comes right before it: an identifier
    or a keyword (keywords are not told apart, so `switch (s)`, `if (x)` and
    `await (f)` count as calls and their parentheses hide literals), the > that
    closes type arguments (`f<T>(`), a ) or ] (`f()(`, `list[0](`), the } that
    ends a closure body (`() {...}(`), or a postfix ! (`fn!(`). Otherwise it
    groups: after an operator, a comma, an opening bracket, a prefix ! (`!(a)`)
    or the arrow of `=> (...)`, whose > belongs to => and not to type
    arguments."""
    before = previous_token_end(code, index)
    if before < 0:
        return True
    character = code[before]
    if character == ">":
        return code[previous_token_end(code, before)] == "="
    if character == "!":
        # A postfix null check follows an expression; a prefix not does not.
        prior = previous_token_end(code, before)
        return not (prior >= 0 and (code[prior].isalnum() or code[prior] in "_$)]!"))
    return not (character.isalnum() or character in "_$)]}")


def is_switch_body(code, index, matching_open):
    """True when the { at `index` is the body of a switch expression: it
    follows the ) of a parenthesized subject that follows `switch`."""
    before = previous_token_end(code, index)
    if before < 0 or code[before] != ")" or before not in matching_open:
        return False
    keyword_end = previous_token_end(code, matching_open[before])
    return re.search(r"(?<![\w$])switch$", code[: keyword_end + 1]) is not None


def top_level_literals(code, strings, start, end):
    """Start offsets of the literals in code[start:end] that can become the
    value of the expression: at depth 0, or inside brackets that are all
    transparent (grouping parentheses, and the arm values of a switch
    expression body)."""
    found = []
    # One frame per open bracket: [kind, after_arrow], where kind is "group",
    # "switch" or "opaque", and after_arrow says whether a switch body is
    # past the => of its current arm.
    frames = []
    opened = []
    matching_open = {}
    index = start
    while index < end:
        character = code[index]
        if character in OPENING:
            if character == "(" and is_grouping(code, index):
                kind = "group"
            elif character == "{" and is_switch_body(code, index, matching_open):
                kind = "switch"
            else:
                kind = "opaque"
            frames.append([kind, False])
            opened.append(index)
        elif character in CLOSING:
            if frames:
                frames.pop()
                matching_open[index] = opened.pop()
        elif frames and frames[-1][0] == "switch" and code.startswith("=>", index):
            frames[-1][1] = True
            index += 2
            continue
        elif frames and frames[-1][0] == "switch" and character == ",":
            frames[-1][1] = False
        elif index in strings:
            if all(
                kind == "group" or (kind == "switch" and after_arrow)
                for kind, after_arrow in frames
            ):
                found.append(index)
            index = strings[index][0]
            continue
        index += 1
    return found


def shown_literals(code, strings):
    """Start offsets of every literal passed where it is shown."""
    found = set()
    for match in CALL.finditer(code):
        start = match.end()
        while start < len(code) and code[start] not in CLOSING:
            end = argument_end(code, start)
            # Named arguments are left to NAMED_ARGUMENT: key, style and
            # the like are not shown text.
            if not NAME_COLON.match(code, start):
                found.update(top_level_literals(code, strings, start, end))
            if end >= len(code) or code[end] in CLOSING:
                break
            start = end + 1
    for match in NAMED_ARGUMENT.finditer(code):
        start = match.end()
        found.update(top_level_literals(code, strings, start, argument_end(code, start)))
    return sorted(found)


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
        for start in shown_literals(code, lexer.strings):
            end, text = lexer.strings[start]
            if not any(character.isalpha() for character in text):
                continue
            line = lexer.line_of(start)
            if IGNORE.match(lexer.line_comments.get(line, "")):
                continue
            shown = source[start:end].split("\n")[0]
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
