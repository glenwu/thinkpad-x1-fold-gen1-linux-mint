#!/usr/bin/python3
"""Upper-screen desktop for the magnetic Lenovo Fold Mini Keyboard on X11."""
from pathlib import Path
import re
import select
import subprocess
import sys
import time


HERE = Path(__file__).resolve().parent
DOCK = Path("/sys/bus/platform/devices/LEN009E:00")
MONITOR = "X1FoldUpper"
WIDTH, HEIGHT, EXPOSED = 1536, 2048, 1006


def run(*args):
    return subprocess.check_output(args, text=True, timeout=8).strip()


def rotate(direction):
    return run(sys.executable, HERE / "rotate-screen.py", direction)


def sole_panel():
    active = re.findall(r"^(\S+) connected (?:primary )?\d+x\d+[+-]\d+[+-]\d+",
                        run("xrandr", "--current"), re.M)
    return active == ["DSI-1"]


def millimeters():
    match = re.search(r"dimensions:\s+\d+x\d+ pixels \((\d+)x(\d+) millimeters\)", run("xdpyinfo"))
    if not match:
        raise RuntimeError("Cannot read X11 desktop dimensions")
    return tuple(map(int, match.groups()))


def refresh_desktop(mm):
    # RandR monitor creation alone does not notify the running Xfwm and Xfce panel.
    # Preserve physical size; only a single unused column is added momentarily.
    size = f"{mm[0]}x{mm[1]}"
    try:
        run("xrandr", "--fb", f"{WIDTH + 1}x{HEIGHT}", "--fbmm", size)
    finally:
        run("xrandr", "--fb", f"{WIDTH}x{HEIGHT}", "--fbmm", size)


def has_monitor():
    return any(re.search(rf": [*+]*{MONITOR}\s", line)
               for line in run("xrandr", "--listmonitors").splitlines())


class UpperScreen:
    def __init__(self):
        self.cover = None
        self.mm = None
        self.previous = None
        self.next_live = 0
        self.retry_at = 0
        if has_monitor():
            run("xrandr", "--delmonitor", MONITOR)
            if sole_panel() and rotate("status") == "inverted":
                refresh_desktop(millimeters())

    @property
    def active(self):
        return self.cover is not None

    def docked(self):
        try:
            now = time.monotonic()
            if now >= self.next_live:
                value = (DOCK / "dock_state").read_text().strip()
                self.next_live = now + 60
            else:
                value = (DOCK / "cached_state").read_text().strip()
            return value == "1"
        except OSError:
            return False

    def external_output(self):
        return any(path.parent.name.split("-", 1)[-1] != "DSI-1" and
                   path.read_text().strip() == "enabled"
                   for path in Path("/sys/class/drm").glob("card*-*/enabled"))

    def enable(self):
        if not sole_panel():
            return
        self.previous = rotate("status")
        try:
            rotate("inverted")
            self.mm = millimeters()
            geom = f"{WIDTH}/{self.mm[0]}x{EXPOSED}/{round(self.mm[1] * EXPOSED / HEIGHT)}+0+0"
            run("xrandr", "--setmonitor", MONITOR, geom, "DSI-1")
            refresh_desktop(self.mm)
            self.cover = subprocess.Popen([HERE / "lower-cover"], stdin=subprocess.PIPE,
                                          stdout=subprocess.PIPE, text=True)
            readable, _, _ = select.select([self.cover.stdout], [], [], 3)
            if not readable or self.cover.stdout.readline().strip() != "READY":
                raise RuntimeError("The lower screen cover and pointer barrier did not start")
            print("Keyboard attached: upper desktop 1536x1006", flush=True)
        except Exception:
            self.disable()
            raise

    def disable(self):
        if self.cover is not None:
            self.cover.stdin.close()
            try:
                self.cover.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.cover.terminate()
                self.cover.wait(timeout=2)
            self.cover.stdout.close()
            self.cover = None
        if has_monitor():
            run("xrandr", "--delmonitor", MONITOR)
            if self.mm and sole_panel() and rotate("status") == "inverted":
                refresh_desktop(self.mm)
        if self.previous and self.previous != "inverted" and sole_panel():
            rotate(self.previous)
        self.previous = None
        self.mm = None
        print("Full desktop restored", flush=True)

    def update(self):
        if time.monotonic() < self.retry_at:
            return False
        was_active = self.active
        try:
            desired = self.docked() and not self.external_output()
            if self.active and (not desired or self.cover.poll() is not None):
                self.disable()
            elif desired and not self.active:
                self.enable()
        except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
            print(f"X1 Fold upper screen: {exc}", file=sys.stderr, flush=True)
            self.retry_at = time.monotonic() + 5
        return was_active != self.active
