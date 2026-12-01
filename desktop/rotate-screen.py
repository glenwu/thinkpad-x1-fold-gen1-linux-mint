#!/usr/bin/python3
import argparse
import fcntl
import os
from pathlib import Path
import re
import subprocess
import sys


# X11 rotations relative to this Fold's measured Wacom orientation.
MATRICES = {
    "left": (0, 1, 0, -1, 0, 1, 0, 0, 1),
    "normal": (-1, 0, 1, 0, -1, 1, 0, 0, 1),
    "right": (0, -1, 1, 1, 0, 0, 0, 0, 1),
    "inverted": (1, 0, 0, 0, 1, 0, 0, 0, 1),
}
OUTPUT = "DSI-1"
PROP = "Coordinate Transformation Matrix"
WACOM = "Wacom Intel Touch Host Controller"


def run(*args):
    return subprocess.check_output(args, text=True, timeout=8).strip()


def panel():
    text = run("xrandr", "--current")
    active = re.findall(r"^(\S+) connected (?:primary )?\d+x\d+[+-]\d+[+-]\d+([^\n]*)", text, re.M)
    if len(active) != 1 or active[0][0] != OUTPUT:
        raise RuntimeError("The built-in DSI-1 must be the only active display.")
    options = active[0][1].split("(")[0].split()
    if len(options) > 1 or options and options[0] not in MATRICES:
        raise RuntimeError("Unsupported reflected display configuration.")
    return options[0] if options else "normal"


def get_matrix(device):
    for line in run("xinput", "list-props", device).splitlines():
        if line.strip().startswith(PROP + " ("):
            values = tuple(float(n) for n in line.split(":", 1)[1].split(","))
            if len(values) == 9:
                return values
    raise RuntimeError("Missing touch transformation on " + device)


def set_matrix(device, values):
    run("xinput", "set-prop", device, PROP, *map(str, values))


def rotate(wanted):
    old = panel()
    if wanted == "status":
        print(old)
        return
    if wanted == "toggle":
        wanted = "normal" if old in ("left", "right") else "left"
    if wanted != "inverted" and "X1FoldUpper " in run("xrandr", "--listmonitors"):
        print("键盘吸附期间使用上半屏。拿开键盘后即可旋转。")
        return
    devices = [name for name in run("xinput", "list", "--name-only").splitlines()
               if name in (WACOM + " Finger touch", WACOM + " Pen stylus", WACOM + " Pen eraser")]
    previous = {device: get_matrix(device) for device in devices}
    try:
        if old != wanted:
            run("xrandr", "--output", OUTPUT, "--rotate", wanted)
        for device in devices:
            set_matrix(device, MATRICES[wanted])
        if panel() != wanted or any(get_matrix(d) != MATRICES[wanted] for d in devices):
            raise RuntimeError("The display or touch driver did not accept the rotation.")
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError):
        if old != wanted:
            run("xrandr", "--output", OUTPUT, "--rotate", old)
        for device, values in previous.items():
            set_matrix(device, values)
        raise
    print(f"{wanted} ({len(devices)} Wacom devices)")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("direction", choices=["toggle", "status", *MATRICES], default="toggle", nargs="?")
    args = parser.parse_args()
    lock = Path(os.environ["XDG_RUNTIME_DIR"]) / "x1-fold-rotate.lock"
    with lock.open("a") as stream:
        fcntl.flock(stream, fcntl.LOCK_EX)
        rotate(args.direction)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"X1 Fold rotation: {exc}", file=sys.stderr)
        sys.exit(1)
