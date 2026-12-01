#!/usr/bin/python3
import argparse
import fcntl
import os
from pathlib import Path
import signal
import subprocess
import sys
import time

from gi.repository import Gio, GLib
from fold_layout import UpperScreen


NAME = "net.hadess.SensorProxy"
OBJECT = "/net/hadess/SensorProxy"
SENSOR = ("normal", "left-up", "bottom-up", "right-up")
DISPLAY = ("normal", "left", "inverted", "right")
STATE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "x1-fold-rotation" / "orientation"
HELPER = Path(__file__).resolve().with_name("rotate-screen.py")


def saved():
    config = STATE if STATE.is_file() else Path(__file__).with_name("orientation")
    try:
        anchor, step = config.read_text().split()
        if anchor in SENSOR and step in ("1", "-1"):
            return anchor, int(step)
    except (FileNotFoundError, ValueError):
        pass
    return None


def connect():
    return Gio.DBusProxy.new_for_bus_sync(Gio.BusType.SYSTEM, Gio.DBusProxyFlags.NONE,
                                          None, NAME, OBJECT, NAME, None)


def call(proxy, method):
    proxy.call_sync(method, None, Gio.DBusCallFlags.NONE, 3000, None)


def read_direction(proxy):
    v = proxy.get_connection().call_sync(
        NAME, OBJECT, "org.freedesktop.DBus.Properties", "Get",
        GLib.Variant("(ss)", (NAME, "AccelerometerOrientation")), None,
        Gio.DBusCallFlags.NONE, 3000, None)
    return v.unpack()[0]


def record_pose(proxy, message, permitted):
    while True:
        result = subprocess.run(["zenity", "--question", "--title=校准自动旋转",
            "--text=" + message, "--ok-label=记录", "--cancel-label=取消"])
        if result.returncode:
            return None
        time.sleep(0.8)
        direction = read_direction(proxy)
        time.sleep(0.8)
        if direction in permitted and direction == read_direction(proxy):
            return direction
        subprocess.run(["zenity", "--info", "--text=还没读到这个姿势。请将屏幕立起来，停稳后再记录。"])


def calibrate(proxy):
    call(proxy, "ClaimAccelerometer")
    try:
        first = record_pose(proxy, "请把机器展开，像相框一样立着横放，摄像头在上边，停稳后点“记录”。", SENSOR)
        if not first:
            return
        index = SENSOR.index(first)
        neighbors = (SENSOR[(index + 1) % 4], SENSOR[(index - 1) % 4])
        second = record_pose(proxy, "面对屏幕，将整台机器顺时针转 90°，让摄像头在右边。停稳后点“记录”。", neighbors)
        if not second:
            return
        STATE.parent.mkdir(parents=True, exist_ok=True)
        temp = STATE.with_name(f".orientation-{os.getpid()}")
        step = 1 if second == neighbors[0] else -1
        temp.write_text(f"{first} {step}\n")
        temp.replace(STATE)
        subprocess.run([sys.executable, HELPER, "inverted"], check=True)
        print("Camera-up landscape:", first, flush=True)
    finally:
        call(proxy, "ReleaseAccelerometer")


class Rotation:
    def __init__(self, proxy):
        self.proxy = proxy
        self.owner = None
        self.timer = 0
        self.upper = UpperScreen()
        self.upper.update()
        GLib.timeout_add_seconds(1, self.check_dock)
        proxy.connect("notify::g-name-owner", self.refresh)
        proxy.connect("g-properties-changed", self.properties_changed)
        self.refresh()

    def check_dock(self):
        if self.upper.update() and not self.upper.active:
            self.refresh()
        return True

    def properties_changed(self, proxy, changed, invalidated):
        keys = set(changed.unpack()).union(invalidated)
        if keys.intersection(("HasAccelerometer", "AccelerometerOrientation")):
            self.refresh()

    def refresh(self, *_):
        owner = self.proxy.get_name_owner()
        has = self.proxy.get_cached_property("HasAccelerometer")
        if not owner or not has or not has.unpack():
            self.owner = None
            if self.timer:
                GLib.source_remove(self.timer)
                self.timer = 0
            return
        if owner != self.owner:
            try:
                call(self.proxy, "ClaimAccelerometer")
            except GLib.Error as exc:
                print(exc, file=sys.stderr, flush=True)
                return
            self.owner = owner
        if self.timer:
            GLib.source_remove(self.timer)
        self.timer = GLib.timeout_add(550, self.apply)

    def apply(self):
        self.timer = 0
        if self.upper.active:
            return False
        try:
            direction = read_direction(self.proxy)
            config = saved()
            if direction not in SENSOR or not config:
                print(f"sensor={direction} calibrated={bool(config)}", flush=True)
                return False
            anchor, step = config
            index = (DISPLAY.index("left") + step * (SENSOR.index(direction) - SENSOR.index(anchor))) % 4
            target = DISPLAY[index]
            subprocess.run([sys.executable, HELPER, target], check=True)
            print(f"sensor={direction} screen={target}", flush=True)
        except (OSError, GLib.Error, subprocess.SubprocessError) as exc:
            print(exc, file=sys.stderr, flush=True)
        return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--calibrate", action="store_true")
    args = parser.parse_args()
    proxy = connect()
    if args.calibrate:
        calibrate(proxy)
        return
    lock = Path(os.environ["XDG_RUNTIME_DIR"]) / "x1-fold-auto-rotate.lock"
    with lock.open("a") as stream:
        try:
            fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        rotation = Rotation(proxy)
        loop = GLib.MainLoop()
        for sig in (signal.SIGTERM, signal.SIGINT):
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, sig, loop.quit)
        try:
            loop.run()
        finally:
            if rotation.upper.active:
                rotation.upper.disable()


if __name__ == "__main__":
    try:
        main()
    except (OSError, GLib.Error, subprocess.SubprocessError) as exc:
        print(exc, file=sys.stderr)
        sys.exit(1)
