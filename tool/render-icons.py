#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Renders the app icons from the SVG sources in design/app-icon/.

Nobody edits an icon of ios/ or android/ by hand: change the source and run
`make icons`. With --check nothing is written, and the script fails when a
file is not what the sources give (docs/adr/0059-app-icons.md).

It needs only the standard library and reads only the SVG the sources use: a
background with a vertical gradient, and paths of absolute M, L, C and Z that
are filled or stroked. A filled path may have a `fill-opacity`. Anything else is an error, never a wrong icon. The
arithmetic is basic operations and square roots, so every machine gets the same
pixels. The check compares pixels, not files: zlib versions compress
differently.

Usage: tool/render-icons.py [--check]
       tool/render-icons.py --png <source> <size> <file>
"""

import math
import re
import struct
import sys
import xml.etree.ElementTree as ElementTree
import zlib
from itertools import accumulate
from pathlib import Path

SOURCES = Path("design/app-icon")
IOS = Path("ios/Runner/Assets.xcassets")
PREVIEWS = Path("assets/app_icon")
ANDROID = Path("android/app/src/main/res/drawable")

VIEW = 1024
# Settings shows an icon at 56 points, at up to 3 pixels a point.
PREVIEW = 168
SVG = "{http://www.w3.org/2000/svg}"
CURVE_STEPS = 64

# Android shows the middle 72 of the 108 dp of an adaptive icon, before its
# mask: that part is the square of the SVG, and the rest is around it.
MARGIN = VIEW * 18 // 72

# The icons the user can choose in Settings instead of the main one.
ALTERNATES = ("light", "blue", "gold")


def pngs():
    """file: (source, color type, size)"""
    main = IOS / "AppIcon.appiconset"
    files = {
        main / "AppIcon.png": ("main", "rgb", VIEW),
        main / "AppIcon-dark.png": ("dark", "rgba", VIEW),
        main / "AppIcon-tinted.png": ("tinted", "gray", VIEW),
        PREVIEWS / "main.png": ("main", "rgb", PREVIEW),
    }
    for name in ALTERNATES:
        # An alternate looks the same in the dark look: it is the icon the user
        # chose. In the tinted one the system gives the color, so all share one.
        folder = IOS / f"AppIcon-{name}.appiconset"
        files[folder / f"AppIcon-{name}.png"] = (name, "rgb", VIEW)
        files[folder / f"AppIcon-{name}-dark.png"] = (name, "rgb", VIEW)
        files[folder / f"AppIcon-{name}-tinted.png"] = ("tinted", "gray", VIEW)
        files[PREVIEWS / f"{name}.png"] = (name, "rgb", PREVIEW)
    return files


def vectors():
    """file: (source, whether it is the background)"""
    files = {
        ANDROID / "ic_launcher_background.xml": ("main", True),
        ANDROID / "ic_launcher_foreground.xml": ("main", False),
        ANDROID / "ic_launcher_monochrome.xml": ("monochrome", False),
    }
    for name in ALTERNATES:
        files[ANDROID / f"ic_launcher_{name}_background.xml"] = (name, True)
        files[ANDROID / f"ic_launcher_{name}_foreground.xml"] = (name, False)
    return files


class Unsupported(Exception):
    """The source uses something this script does not draw."""


def color(text):
    if not re.fullmatch(r"#[0-9A-F]{6}", text or ""):
        raise Unsupported(f"color {text!r}: only #RRGGBB in capitals")
    return tuple(int(text[i : i + 2], 16) for i in (1, 3, 5))


class Icon:
    """What a source holds: `sky`, the two colors of the background or None,
    and `paths`, each (data, fill, stroke, stroke width, opacity)."""

    def __init__(self, path):
        root = ElementTree.parse(path).getroot()
        if root.tag != SVG + "svg" or root.attrib != {"viewBox": f"0 0 {VIEW} {VIEW}"}:
            raise Unsupported("the root is not an svg with only the viewBox 0 0 1024 1024")
        self.sky = None
        self.paths = []
        gradient = None
        for node in root:
            given = dict(node.attrib)
            given.pop("id", None)
            if node.tag == SVG + "defs" and gradient is None:
                gradient = self._gradient(node)
            elif node.tag == SVG + "rect" and not self.paths and gradient:
                size = {"width": str(VIEW), "height": str(VIEW)}
                if given != {**size, "fill": "url(#sky)"} or self.sky:
                    raise Unsupported(f"rect {given}")
                self.sky = gradient
            elif node.tag == SVG + "path":
                self.paths.append(self._path(given))
            else:
                raise Unsupported(f"element {node.tag}")
        if gradient and not self.sky:
            raise Unsupported("a gradient that nothing uses")

    @staticmethod
    def _gradient(defs):
        if len(defs) != 1 or defs[0].tag != SVG + "linearGradient":
            raise Unsupported("defs other than one linearGradient")
        vertical = {"id": "sky", "x1": "0", "y1": "0", "x2": "0", "y2": "1"}
        stops = [dict(stop.attrib) for stop in defs[0]]
        if defs[0].attrib != vertical or [s.get("offset") for s in stops] != ["0", "1"]:
            raise Unsupported("a gradient that is not from top to bottom")
        if any(set(stop) != {"offset", "stop-color"} for stop in stops):
            raise Unsupported("a stop with more than its color")
        return tuple(color(stop["stop-color"]) for stop in stops)

    @staticmethod
    def _path(given):
        data = given.pop("d", "")
        fill = given.pop("fill", None)
        if fill != "none":
            opacity = given.pop("fill-opacity", "1")
            if given or not re.fullmatch(r"1|0\.[0-9]*[1-9]", opacity):
                raise Unsupported(f"filled path with {given}, opacity {opacity!r}")
            return data, color(fill), None, None, float(opacity)
        if set(given) != {"stroke", "stroke-width"}:
            raise Unsupported(f"stroked path with {given}")
        return data, None, color(given["stroke"]), float(given["stroke-width"]), 1.0


def flatten(data):
    """The points of a path, each with the direction there (for a stroke)."""
    tokens = re.findall(r"[A-Za-z]|-?\d+(?:\.\d+)?", data)
    if re.sub(r"[\s,]+", "", data) != "".join(tokens):
        raise Unsupported(f"path data {data!r}")
    points = []
    at = None
    index = 0
    while index < len(tokens):
        command = tokens[index]
        count = {"M": 2, "L": 2, "C": 6, "Z": 0}.get(command)
        last = command == "Z" and index != len(tokens) - 1
        if count is None or (command == "M") != (index == 0) or last:
            raise Unsupported(f"path command {command!r} at {index}")
        numbers = [float(n) for n in tokens[index + 1 : index + 1 + count]]
        if len(numbers) != count:
            raise Unsupported(f"path command {command!r} without its numbers")
        index += 1 + count
        if command == "M":
            at = numbers
        elif command == "L":
            way = (numbers[0] - at[0], numbers[1] - at[1])
            points += [(*at, *way), (*numbers, *way)]
            at = numbers
        elif command == "C":
            x0, y0 = at
            x1, y1, x2, y2, x3, y3 = numbers
            for step in range(CURVE_STEPS + 1):
                t = step / CURVE_STEPS
                u = 1 - t
                a, b, c, d = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
                p, q, r = u * u, 2 * u * t, t * t
                points.append(
                    (
                        a * x0 + b * x1 + c * x2 + d * x3,
                        a * y0 + b * y1 + c * y2 + d * y3,
                        p * (x1 - x0) + q * (x2 - x1) + r * (x3 - x2),
                        p * (y1 - y0) + q * (y2 - y1) + r * (y3 - y2),
                    )
                )
            at = numbers[4:]
    return points


def outline(points, width):
    """The outline of a smooth stroke, whose ends are outside the picture."""
    sides = ([], [])
    for x, y, dx, dy in points:
        length = math.sqrt(dx * dx + dy * dy)
        nx, ny = -dy / length * width / 2, dx / length * width / 2
        sides[0].append((x + nx, y + ny))
        sides[1].append((x - nx, y - ny))
    return sides[0] + sides[1][::-1]


def coverage(polygon, size):
    """How much of each pixel the polygon covers, by rows: exact areas, summed
    from the edges."""
    scale = size / VIEW
    rows = [[0.0] * (size + 2) for _ in range(size)]
    for (x0, y0), (x1, y1) in zip(polygon, polygon[1:] + polygon[:1]):
        x0, y0, x1, y1 = x0 * scale, y0 * scale, x1 * scale, y1 * scale
        if y0 == y1:
            continue
        sign = 1.0
        if y0 > y1:
            x0, y0, x1, y1, sign = x1, y1, x0, y0, -1.0
        slope = (x1 - x0) / (y1 - y0)
        for row in range(max(0, math.floor(y0)), min(size, math.ceil(y1))):
            top, bottom = max(y0, row), min(y1, row + 1)
            if bottom <= top:
                continue
            left = x0 + (top - y0) * slope
            right = x0 + (bottom - y0) * slope
            if left > right:
                left, right = right, left
            _edge(rows[row], left, right, sign * (bottom - top), size)
    return [[min(abs(c), 1.0) for c in accumulate(row[:size])] for row in rows]


def _edge(row, left, right, height, size):
    """Adds an edge that goes from `left` to `right` within a row. All to the
    right of it is covered by `height`."""
    left = min(max(left, 0.0), float(size))
    right = min(max(right, 0.0), float(size))
    first, last = math.floor(left), math.floor(right)
    before = 0.0
    for cell in range(first, last + 1):
        if right == left:
            covered = cell + 1 - left
        else:
            # The area right of the edge, inside this cell.
            start, end = max(left, cell), min(right, cell + 1)
            crossed = (end - start) / (right - left)
            passed = (start - left) / (right - left)
            covered = passed + crossed * (cell + 1 - (start + end) / 2)
        row[cell] += height * (covered - before)
        before = covered
    row[last + 1] += height * (1 - before)


def render(icon, size):
    """Rows of (red, green, blue, alpha), not premultiplied, 0 to 255."""
    layers = []
    for data, fill, stroke, width, opacity in icon.paths:
        points = flatten(data)
        polygon = outline(points, width) if stroke else [p[:2] for p in points]
        layers.append((stroke or fill, opacity, coverage(polygon, size)))
    picture = []
    for y in range(size):
        if icon.sky:
            t = (y + 0.5) / size
            base = tuple(a + (b - a) * t for a, b in zip(*icon.sky)) + (1.0,)
        else:
            base = (0.0, 0.0, 0.0, 0.0)
        row = [base] * size
        for paint, opacity, rows in layers:
            for x, cover in enumerate(rows[y]):
                cover *= opacity
                if cover < 1e-9:
                    continue
                if cover > 1 - 1e-9:
                    row[x] = (*paint, 1.0)
                    continue
                r, g, b, a = row[x]
                alpha = cover + a * (1 - cover)
                rest = a * (1 - cover)
                row[x] = (
                    (paint[0] * cover + r * rest) / alpha,
                    (paint[1] * cover + g * rest) / alpha,
                    (paint[2] * cover + b * rest) / alpha,
                    alpha,
                )
        picture.append(
            [
                (int(r + 0.5), int(g + 0.5), int(b + 0.5), int(a * 255 + 0.5))
                for r, g, b, a in row
            ]
        )
    return picture


def scanlines(picture, kind):
    """The rows as PNG holds them before compression, each with filter 0."""
    data = bytearray()
    for row in picture:
        data.append(0)
        for r, g, b, a in row:
            if kind == "rgba":
                data += bytes((r, g, b, a))
            elif a != 255:
                raise Unsupported("a transparent pixel in an icon without alpha")
            elif kind == "rgb":
                data += bytes((r, g, b))
            elif r == g == b:
                data.append(r)
            else:
                raise Unsupported("a color in a gray icon")
    return bytes(data)


HEADER = b"\x89PNG\r\n\x1a\n"
COLOR_TYPES = {"gray": 0, "rgb": 2, "rgba": 6}


def chunk(name, data):
    crc = struct.pack(">I", zlib.crc32(name + data))
    return struct.pack(">I", len(data)) + name + data + crc


def png(size, kind, lines):
    shape = struct.pack(">IIBBBBB", size, size, 8, COLOR_TYPES[kind], 0, 0, 0)
    return (
        HEADER
        + chunk(b"IHDR", shape)
        + chunk(b"sRGB", b"\0")
        + chunk(b"IDAT", zlib.compress(lines, 9))
        + chunk(b"IEND", b"")
    )


def same_png(found, wanted):
    """Whether two PNGs have the same chunks and pixels, however compressed."""
    return unpacked(found) == unpacked(wanted)


def unpacked(data):
    """The chunks of a PNG, or None when anything in it is broken or follows its
    end."""
    if not data.startswith(HEADER):
        return None
    chunks = []
    at = len(HEADER)
    while at + 12 <= len(data):
        length = struct.unpack(">I", data[at : at + 4])[0]
        name, body = data[at + 4 : at + 8], data[at + 8 : at + 8 + length]
        if name == b"IDAT":
            try:
                body = zlib.decompress(body)
            except zlib.error:
                return None
        at += 12 + length
        if data[at - 4 : at] != struct.pack(">I", zlib.crc32(data[at - 8 - length : at - 4])):
            return None
        chunks.append((name, body))
        if name == b"IEND":
            return chunks if at == len(data) else None
    return None


def vector(icon, source, is_background):
    """An Android vector drawable of one layer of an adaptive icon."""
    aapt = '\n    xmlns:aapt="http://schemas.android.com/aapt"' if is_background else ""
    full = VIEW + 2 * MARGIN
    out = f"""<?xml version="1.0" encoding="utf-8"?>
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Written by tool/render-icons.py from design/app-icon/{source}.svg. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"{aapt}
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="{full}"
    android:viewportHeight="{full}">
    <group
        android:translateX="{MARGIN}"
        android:translateY="{MARGIN}">
"""
    if is_background:
        top, bottom = ("#FF%02X%02X%02X" % c for c in icon.sky)
        edge = VIEW + MARGIN
        out += f"""        <path android:pathData="M-{MARGIN} -{MARGIN} L{edge} -{MARGIN} L{edge} {edge} L-{MARGIN} {edge} Z">
            <aapt:attr name="android:fillColor">
                <gradient
                    android:endColor="{bottom}"
                    android:endX="0"
                    android:endY="{VIEW}"
                    android:startColor="{top}"
                    android:startX="0"
                    android:startY="0"
                    android:type="linear" />
            </aapt:attr>
        </path>
"""
    else:
        for data, fill, stroke, width, opacity in icon.paths:
            paint = "#FF%02X%02X%02X" % (stroke or fill)
            out += f'        <path\n            android:pathData="{data}"\n'
            if stroke:
                out += f'            android:strokeColor="{paint}"\n'
                out += f'            android:strokeWidth="{width:g}" />\n'
            else:
                faded = f'            android:fillAlpha="{opacity:g}"\n'
                out += faded if opacity < 1 else ""
                out += f'            android:fillColor="{paint}" />\n'
    return out + "    </group>\n</vector>\n"


def source(name):
    path = SOURCES / f"{name}.svg"
    try:
        return Icon(path)
    except (Unsupported, ElementTree.ParseError, OSError) as error:
        raise SystemExit(f"error: {path}: {error}") from None


def main(arguments):
    if len(arguments) == 4 and arguments[0] == "--png":
        size = int(arguments[2])
        lines = scanlines(render(source(arguments[1]), size), "rgba")
        Path(arguments[3]).write_bytes(png(size, "rgba", lines))
        return 0
    if arguments not in ([], ["--check"]):
        print(__doc__, file=sys.stderr)
        return 2
    check = bool(arguments)

    icons = {path.stem: source(path.stem) for path in sorted(SOURCES.glob("*.svg"))}
    wanted = {}
    drawn = {}
    for path, look in pngs().items():
        if look not in drawn:
            name, kind, size = look
            lines = scanlines(render(icons.get(name) or source(name), size), kind)
            drawn[look] = png(size, kind, lines)
        wanted[path] = drawn[look]
    for path, (name, is_background) in vectors().items():
        icon = icons.get(name) or source(name)
        wanted[path] = vector(icon, name, is_background).encode()

    stale = 0
    for path, data in wanted.items():
        found = path.read_bytes() if path.is_file() else b""
        same = same_png(found, data) if path.suffix == ".png" else found == data
        if same:
            continue
        if check:
            print(f"error: {path} is not what design/app-icon/ gives: run 'make icons'", file=sys.stderr)
            stale += 1
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
            print(f"wrote {path}")
    if stale:
        return 1
    print(f"icons: {len(wanted)} file(s) match {len(icons)} source(s)")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Unsupported as error:
        sys.exit(f"error: {error}")
