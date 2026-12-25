# SPDX-License-Identifier: GPL-3.0-or-later
"""Starts a finished APK on an emulator, as someone who just got it would.

The integration tests run the debug app. This runs the file that is shared, or
one built the same way: R8 shrank it, and what R8 removes wrongly is only missed
when the app runs (docs/adr/0065-android-signed-release.md). It goes through the
first launch into the empty journal, so the key store, SQLite3MultipleCiphers and
the bundled dataset all worked, then ends the app and starts it again: the
journal must open with the key that was stored.

It reads the screen as an accessibility service does (uiautomator) and looks for
the texts of lib/l10n/app_en.arb, so the emulator must be in English.

The app is removed before and after, with its journal. So it only runs on an
emulator, never on a phone.

Usage: python3 -I tool/android_smoke_test.py <apk>
Environment: DEVICE (the emulator, default the only one), ADB (default the adb
in PATH, in ANDROID_HOME or where Android Studio puts it on a Mac), SMOKE_LIMIT
(seconds for each screen, default 90).
"""

# The python3 of Apple is 3.9, which cannot evaluate "str | None".
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ElementTree
from pathlib import Path

APP_ID = "io.github.zadrya.app"
DUMP = "/data/local/tmp/zadrya-screen.xml"
MESSAGES = Path(__file__).parent.parent / "lib/l10n/app_en.arb"


class Failure(Exception):
    """Why the app does not work, or could not be tried."""


class Device:
    """The emulator, through adb."""

    def __init__(self, adb: str, serial: str | None) -> None:
        self._command = [adb, *(["-s", serial] if serial else [])]

    def run(self, *arguments: str, limit: int = 60) -> tuple[int, str]:
        """The status and the output of adb. It never waits for ever."""
        try:
            done = subprocess.run(
                [*self._command, *arguments],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=limit,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return 124, f"adb did not end in {limit} seconds"
        except OSError as error:
            raise Failure(f"could not run adb: {error}") from error
        return done.returncode, done.stdout.decode("utf-8", "replace").strip()

    def shell(self, *arguments: str) -> str:
        """The output of a command of the emulator, whatever its status."""
        return self.run("shell", *arguments)[1]


class App:
    """The app on the emulator."""

    def __init__(self, device: Device, limit: float) -> None:
        self._device = device
        self._limit = limit
        self._pid = ""

    def start(self) -> None:
        """Starts it from its icon."""
        # An alias of the activity, which only the system knows (ADR 0059).
        found = self._device.shell(
            "cmd", "package", "resolve-activity", "--brief",
            "-a", "android.intent.action.MAIN",
            "-c", "android.intent.category.LAUNCHER", APP_ID,
        )  # fmt: skip
        icon = found.splitlines()[-1].strip() if found else ""
        if not icon.startswith(f"{APP_ID}/"):
            raise Failure(f"the app has no icon to start it from: {found[:300]}")
        self._device.shell("am", "start", "-W", "-n", icon)
        self._pid = self._device.shell("pidof", APP_ID)
        if not self._pid:
            raise Failure("the app ended while it started")

    def stop(self) -> None:
        """Ends it, as the system may at any time."""
        self._device.shell("am", "force-stop", APP_ID)

    def check_alive(self) -> None:
        """Fails when it crashed, also if the system started it again."""
        crash = self._device.shell("logcat", "-d", "-b", "crash")
        if APP_ID in crash:
            raise Failure("the app crashed")
        log = self._device.shell("logcat", "-d", "-b", "main", "-s", "flutter:E")
        if "Unhandled Exception" in log:
            raise Failure("the app has an unhandled exception")
        pid = self._device.shell("pidof", APP_ID)
        if pid != self._pid:
            raise Failure(f"the process {self._pid} of the app is gone")

    def screen(self) -> list[ElementTree.Element]:
        """What the app shows now, or nothing while that cannot be read."""
        # The file of an earlier try must not be taken for this one.
        self._device.shell("rm", "-f", DUMP)
        self._device.shell("uiautomator", "dump", DUMP)
        status, text = self._device.run("exec-out", "cat", DUMP)
        if status != 0:
            return []
        try:
            root = ElementTree.fromstring(text)
        except ElementTree.ParseError:
            return []
        return [n for n in root.iter("node") if n.get("package") == APP_ID]

    def wait_for(self, wanted: str, never: list[str]) -> ElementTree.Element:
        """The part of the screen with the line [wanted], scrolling down to it."""
        end = time.monotonic() + self._limit
        while True:
            nodes = self.screen()
            self.check_alive()
            for text in never:
                if _with_line(nodes, text) is not None:
                    raise Failure(f'the app says "{text}"')
            found = _with_line(nodes, wanted)
            if found is not None:
                print(f'the app shows "{wanted}"', flush=True)
                return found
            if time.monotonic() >= end:
                raise Failure(f'the app never showed "{wanted}"')
            if nodes:
                left, top, right, bottom = _bounds(nodes[0])
                middle = str((left + right) // 2)
                height = bottom - top
                self._device.shell(
                    "input", "swipe",
                    middle, str(top + height * 7 // 10),
                    middle, str(top + height * 4 // 10), "300",
                )  # fmt: skip
            time.sleep(0.5)

    def press(self, wanted: str, never: list[str]) -> None:
        """Taps the part with the line [wanted] until it is checked or gone.

        A slow emulator can lose a tap. Another one does no harm: the button is
        gone once it worked, and a box is only tapped while it is empty.
        """
        end = time.monotonic() + self._limit
        node = self.wait_for(wanted, never)
        while True:
            left, top, right, bottom = _bounds(node)
            self._device.shell(
                "input", "tap", str((left + right) // 2), str((top + bottom) // 2)
            )
            nodes = self.screen()
            while not nodes and time.monotonic() < end:
                self.check_alive()
                nodes = self.screen()
            found = _with_line(nodes, wanted)
            if found is None or found.get("checked") == "true":
                return
            if time.monotonic() >= end:
                raise Failure(f'"{wanted}" does nothing')
            node = found


def _lines(node: ElementTree.Element) -> list[str]:
    text = f"{node.get('text', '')}\n{node.get('content-desc', '')}"
    return [line.strip() for line in text.splitlines() if line.strip()]


def _with_line(
    nodes: list[ElementTree.Element], wanted: str
) -> ElementTree.Element | None:
    return next((node for node in nodes if wanted in _lines(node)), None)


def _bounds(node: ElementTree.Element) -> tuple[int, int, int, int]:
    numbers = re.findall(r"-?\d+", node.get("bounds", ""))
    if len(numbers) != 4:
        raise Failure("the screen has a part without bounds")
    left, top, right, bottom = (int(number) for number in numbers)
    return left, top, right, bottom


def _first_launch(app: App, messages: dict[str, str]) -> None:
    failed = messages["setupFailedTitle"]
    app.start()
    app.wait_for(messages["welcomeTitle"], [failed])
    app.press(messages["ageConfirmation"], [failed])
    app.press(messages["welcomeContinue"], [failed])
    app.press(messages["startFresh"], [failed])
    app.wait_for(messages["journalListEmpty"], [failed])


def _next_launch(app: App, messages: dict[str, str]) -> None:
    app.stop()
    app.start()
    app.wait_for(
        messages["journalListEmpty"],
        [messages["setupFailedTitle"], messages["welcomeTitle"]],
    )


def _print_evidence(device: Device, app: App) -> None:
    print("--- what the app shows")
    for node in app.screen():
        for line in _lines(node):
            print(line[:300])
    print("--- the crash log of the emulator (at most 100 lines)")
    print(device.shell("logcat", "-d", "-b", "crash", "-t", "100"))
    print("--- the app in the log of the emulator (at most 100 lines)")
    log = device.shell("logcat", "-d", "-b", "main,system,events")
    about = re.compile(rf"{re.escape(APP_ID)}|[EFW][ /](flutter|AndroidRuntime|DEBUG)")
    for line in [line for line in log.splitlines() if about.search(line)][-100:]:
        print(line[:300])
    print("--- end of the evidence", flush=True)


def _find_adb() -> str:
    # The same default as tool/release-apk.sh.
    sdk = os.environ.get("ANDROID_HOME") or Path.home() / "Library/Android/sdk"
    return (
        os.environ.get("ADB")
        or shutil.which("adb")
        or str(Path(sdk) / "platform-tools/adb")
    )


def main(arguments: list[str]) -> int:
    """Runs the test and says how it went."""
    if len(arguments) != 1:
        print("usage: python3 -I tool/android_smoke_test.py <apk>", file=sys.stderr)
        return 2
    apk = arguments[0]
    messages = json.loads(MESSAGES.read_text(encoding="utf-8"))
    adb = _find_adb()
    try:
        limit = float(os.environ.get("SMOKE_LIMIT") or 90)
        if not Path(apk).is_file():
            raise Failure(f"there is no file {apk}")
        chosen = Device(adb, os.environ.get("DEVICE") or None)
        chosen.run("start-server")
        serial = chosen.run("get-serialno")[1]
        if not re.fullmatch(r"emulator-\d+", serial):
            raise Failure(
                "the app and its journal are removed, which only an emulator "
                f"may lose, got '{serial[:300]}'"
            )
    except (Failure, ValueError) as failure:
        print(f"error: {failure}", file=sys.stderr)
        return 2

    device = Device(adb, serial)
    app = App(device, limit)
    # Fails when it is not there, as in a new emulator.
    device.run("uninstall", APP_ID)
    try:
        status, output = device.run("install", apk, limit=180)
        if status != 0:
            raise Failure(f"could not install the app: {output[-300:]}")
        device.run("logcat", "-b", "all", "-c")
        _first_launch(app, messages)
        _next_launch(app, messages)
    except Failure as failure:
        _print_evidence(device, app)
        print(f"error: {failure}", file=sys.stderr)
        return 1
    finally:
        device.shell("rm", "-f", DUMP)
        device.run("uninstall", APP_ID)
    print("the app starts, makes its journal and opens it again")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
