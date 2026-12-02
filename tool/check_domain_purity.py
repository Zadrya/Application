# SPDX-License-Identifier: GPL-3.0-or-later
"""Domain purity check, called by tool/check-domain-purity.sh.

Reads the directives (import, export, part) at the top of every Dart file
under lib/**/domain/** with a small Dart tokenizer: a byte order mark, a
script tag, comments, annotations (generic ones too), raw, triple-quoted and
adjacent strings, several directives on one line and directives over several
lines are all handled. Anything it cannot read is an error, never a pass:
after the directives, the rest of the file is tokenized too, and an import,
export or part followed by a string anywhere in it fails (a false positive in
code is reworded). URIs with a percent sign are refused, since a
percent-encoded dot segment would hide a `..`.

Usage: python3 -I tool/check_domain_purity.py (from the repository root)
"""
import pathlib
import posixpath
import re
import sys

ALLOWED_DART = {"async", "collection", "convert", "core", "math", "typed_data"}


def timezone_allowed(path):
    """timezone without dart:io: the main library and the bundled data."""
    return path == "timezone.dart" or re.fullmatch(r"data/[^/]+\.dart", path)


# Each allowed package, with the libraries of it that may be imported.
ALLOWED_PACKAGES = {
    "cryptography": lambda path: True,
    "meta": lambda path: True,
    "timezone": timezone_allowed,
}

failures = 0


def fail(where, message):
    global failures
    print(f"error: {where}: {message}", file=sys.stderr)
    failures += 1


class Unreadable(Exception):
    """The source cannot be tokenized safely."""


def tokens(text):
    """Yields (kind, value, line, flags): kind is 'id', 'str' or 'punct'.

    flags of a string: 'interpolated' or 'escaped' when it is not a plain
    literal. Comments are skipped, nested block comments included.
    """
    i, line, n = 0, 1, len(text)
    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
            i += 1
        elif c.isspace():
            i += 1
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
        elif text.startswith("/*", i):
            depth, i = 1, i + 2
            while depth:
                if i >= n:
                    raise Unreadable(f"line {line}: unterminated comment")
                if text.startswith("/*", i):
                    depth, i = depth + 1, i + 2
                elif text.startswith("*/", i):
                    depth, i = depth - 1, i + 2
                else:
                    line += text[i] == "\n"
                    i += 1
        elif c in "rR" and i + 1 < n and text[i + 1] in "'\"":
            start = line
            value, i, line, flags = string(text, i + 1, line, raw=True)
            yield "str", value, start, flags
        elif c in "'\"":
            start = line
            value, i, line, flags = string(text, i, line, raw=False)
            yield "str", value, start, flags
        elif c.isalpha() or c in "_$":
            j = i
            while j < n and (text[j].isalnum() or text[j] in "_$"):
                j += 1
            yield "id", text[i:j], line, set()
            i = j
        else:
            yield "punct", c, line, set()
            i += 1


def string(text, i, line, raw):
    """Reads the string literal whose quote is at i."""
    quote = text[i : i + 3] if text[i : i + 3] in ("'''", '"""') else text[i]
    i += len(quote)
    start, flags = i, set()
    while True:
        if i >= len(text):
            raise Unreadable(f"line {line}: unterminated string")
        if text.startswith(quote, i):
            return text[start:i], i + len(quote), line, flags
        c = text[i]
        if c == "\n":
            if len(quote) == 1:
                raise Unreadable(f"line {line}: unterminated string")
            line += 1
        elif c == "\\" and not raw:
            flags.add("escaped")
            i += 1
        elif c == "$" and not raw:
            flags.add("interpolated")
            if text.startswith("${", i):
                depth, i = 1, i + 2
                while depth:
                    if i >= len(text):
                        raise Unreadable(f"line {line}: unterminated string")
                    depth += {"{": 1, "}": -1}.get(text[i], 0)
                    line += text[i] == "\n"
                    i += 1
                continue
        i += 1


def skip_balanced(stream, close):
    """Consumes tokens up to the bracket that closes the one just read."""
    depth = 1
    for _, value, _, _ in stream:
        depth += {"(": 1, "[": 1, "{": 1, ")": -1, "]": -1, "}": -1}.get(value, 0)
        if depth == 0:
            return
    raise Unreadable(f"no closing '{close}'")


def skip_type_arguments(stream):
    """Consumes the tokens of <...> after the '<' just read; returns the next."""
    depth = 1
    for token in stream:
        depth += {"<": 1, ">": -1}.get(token[1], 0)
        if depth == 0:
            return next(stream, None)
    raise Unreadable("no closing '>'")


def directives(stream):
    """Yields (keyword, uri, line, conditional) for each directive.

    Directives come before every declaration (the Dart grammar), so reading
    stops at the first token that starts neither an annotation nor one; the
    caller then scans the rest of the stream.
    """
    for kind, value, line, _ in stream:
        if kind == "punct" and value == "@":
            kind, value, line, _ = next(stream, ("", "", line, None))
            if kind != "id":
                raise Unreadable(f"line {line}: annotation without a name")
            peek = next(stream, None)
            while peek and peek[1] in (".", "<"):
                if peek[1] == "<":
                    peek = skip_type_arguments(stream)
                else:
                    next(stream, None)
                    peek = next(stream, None)
            if peek and peek[1] == "(":
                skip_balanced(stream, ")")
                continue
            if peek is None:
                return
            kind, value, line, _ = peek
        if kind == "id" and value == "library":
            for token in stream:
                if token[1] == ";":
                    break
            continue
        if kind != "id" or value not in ("import", "export", "part"):
            return
        keyword, start = value, line
        rest = []
        for token in stream:
            if token[1] == ";":
                break
            rest.append(token)
        else:
            raise Unreadable(f"line {start}: {keyword} without ';'")
        if keyword == "part" and rest and rest[0][:2] == ("id", "of"):
            continue
        if not rest or rest[0][0] != "str" or rest[0][3]:
            raise Unreadable(f"line {start}: no plain string URI after {keyword}")
        if len(rest) > 1 and rest[1][0] == "str":
            raise Unreadable(f"line {start}: adjacent strings after {keyword}")
        conditional = any(token[:2] == ("id", "if") for token in rest[1:])
        yield keyword, rest[0][1], start, conditional


def is_domain(path):
    parts = path.split("/")
    return len(parts) > 2 and parts[0] == "lib" and "domain" in parts[1:-1]


def normalize(path):
    """Resolves . and .. without the file system; None when it leaves the root."""
    if path.startswith("/"):
        return None
    normal = posixpath.normpath(path)
    return None if normal == ".." or normal.startswith("../") else normal


def check(file, package):
    """Checks every directive of file, a path relative to the root."""
    text = pathlib.Path(file).read_text(encoding="utf-8").removeprefix("\ufeff")
    if text.startswith("#!"):
        # The script tag: blanked, so line numbers stay right.
        text = text[text.find("\n") :] if "\n" in text else ""
    try:
        stream = tokens(text)
        found = list(directives(stream))
        previous = None
        for token in stream:
            if (
                token[0] == "str"
                and previous is not None
                and previous[:2] in (("id", "import"), ("id", "export"), ("id", "part"))
            ):
                raise Unreadable(
                    f"line {previous[2]}: {previous[1]} after the directives"
                )
            previous = token
    except Unreadable as error:
        fail(file, f"cannot read the directives: {error}")
        return
    for keyword, uri, line, conditional in found:
        where = f"{file}:{line}"
        if "%" in uri:
            fail(where, f"{uri} is percent-encoded")
            continue
        if conditional:
            fail(where, f"conditional {keyword} of {uri}")
            continue
        scheme = re.match(r"([A-Za-z][A-Za-z0-9+.-]*):", uri)
        if scheme is None:
            target = normalize(posixpath.join(posixpath.dirname(file), uri))
            if target is None or not is_domain(target):
                fail(where, f"{uri} is outside the domain layer")
        elif scheme.group(1) == "dart":
            if uri[len("dart:") :] not in ALLOWED_DART:
                fail(where, f"{uri} is not allowed in the domain")
        elif scheme.group(1) == "package":
            name, _, path = uri[len("package:") :].partition("/")
            path = normalize(path)
            if path is None:
                fail(where, f"{uri} leaves its package")
            elif name == package:
                if not is_domain(f"lib/{path}"):
                    fail(where, f"{uri} is outside the domain layer")
            elif name not in ALLOWED_PACKAGES or not ALLOWED_PACKAGES[name](path):
                fail(where, f"{uri} is not allowed in the domain")
        else:
            fail(where, f"{uri} is not allowed in the domain")


def main():
    pubspec = pathlib.Path("pubspec.yaml")
    match = re.search(r"^name:\s*(\S+)", pubspec.read_text(encoding="utf-8"), re.M)
    if match is None:
        sys.exit("error: no package name in pubspec.yaml")
    files = sorted(
        path
        for path in pathlib.Path("lib").rglob("*.dart")
        if is_domain(path.as_posix())
    )
    for file in files:
        check(file.as_posix(), match.group(1))
    if failures:
        print(
            f"error: {failures} directive(s) break the purity of the domain layer "
            "(docs/adr/0014-domain-layout-and-purity.md)",
            file=sys.stderr,
        )
        sys.exit(1)
    print("domain purity: ok")


main()
