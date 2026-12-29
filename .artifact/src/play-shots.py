#!/usr/bin/env python3
"""Takes the Play screenshots of the app on an emulator that allows `adb root`.

    python3 .artifact/src/play-shots.py --serial emulator-5580 --form phone \\
        --photo tetons.jpg --out .artifact/play [--only hammered,photo]

The tablet sets are taken on the phone emulator at a tablet's size: the tablet
one's home screen has widgets that ask for an account.

Install the release build first. For each look this writes the look into the
app's files, opens the editor, applies it and sets it as the wallpaper through
Android's own preview, takes the home screen, then opens the editor again and
takes that. A force-stop unsets a live wallpaper, so every look is set anew.

The display and the status bar are put back at the end. Needs Pillow.
"""

import argparse
import io
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image

APP = "com.artifact.wallpaper"
FILES = f"/data/data/{APP}/files/wallpaper"
FORMS = {"phone": (1080, 2424, 420), "tablet7": (1200, 1920, 240), "tablet10": (1600, 2560, 320)}

# Lightness, chroma and hue of the top, bottom and middle colors, then the
# effects, as the app keeps them in color.txt.
SUNSET = "gradient 0.79722 0.15206 64.861 0.28430 0.12298 283.338 mid 0.71636 0.17917 352.045 0.500"
PRINT = "gradient 0.88895 0.06686 52.737 0.23899 0.10723 276.013 mid 0.69427 0.21107 2.572 0.500"
GREEN = "gradient 0.61059 0.13700 147.742 0.28024 0.05147 178.256 mid 0.45244 0.10629 157.755 0.500"
LOOKS = {
    "hammered": SUNSET + " texture hammered 0.600 1.000 reflect 0.900",
    "photo": PRINT + " wash duotone 1.000",
    "reeded": PRINT + " texture reeded 0.600 1.000 reflect 0.800 wash duotone 1.000",
    "damask": GREEN + " texture damask 0.600 1.000 reflect 0.200",
}

# What is shot: the look, the effect selected in the editor (None for the home screen), and the file.
SHOTS = {
    "phone": [("hammered", None, "phone-2-home"), ("hammered", "Color", "phone-1-hammered"),
              ("photo", "Image", "phone-3-photo"), ("reeded", None, "phone-4-reeded-home"),
              ("damask", None, "phone-6-damask-home"), ("damask", "Texture", "phone-5-damask")],
    "tablet7": [("photo", "Image", "tablet7-1-photo"), ("hammered", None, "tablet7-3-home"), ("hammered", "Color", "tablet7-2-hammered")],
    "tablet10": [("photo", "Image", "tablet10-1-photo"), ("hammered", None, "tablet10-3-home"), ("hammered", "Color", "tablet10-2-hammered")],
}


class Device:
    def __init__(self, serial):
        self.serial = serial

    def adb(self, *args):
        return subprocess.run(["adb", "-s", self.serial, *args], check=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT).stdout

    def sh(self, command):
        return self.adb("shell", command).decode()

    def nodes(self):
        for _ in range(5):
            if "dumped" in self.sh("uiautomator dump /sdcard/ui.xml 2>&1 || true"):
                break
            time.sleep(1)
        return list(ET.fromstring(self.sh("cat /sdcard/ui.xml; rm /sdcard/ui.xml")).iter("node"))

    def tap(self, pattern, wait=20):
        """Taps what is called [pattern], once it is there."""
        end = time.time() + wait
        while True:
            seen = []
            for node in self.nodes():
                for name in (node.get("text"), node.get("content-desc")):
                    seen.append(name)
                    if name and re.fullmatch(pattern, name):
                        a, b, c, d = map(int, re.findall(r"-?\d+", node.get("bounds")))
                        self.sh(f"input tap {(a + c) // 2} {(b + d) // 2}")
                        return
            if time.time() > end:
                sys.exit(f"error: no {pattern!r} on the screen, only {sorted(set(filter(None, seen)))}")
            time.sleep(1)

    def bar(self):
        demo = "am broadcast -a com.android.systemui.demo -e command "
        self.sh("settings put global sysui_demo_allowed 1")
        for words in ("enter", "clock -e hhmm 0941", "notifications -e visible false", "battery -e level 100 -e plugged false -e powersave false",
                      "network -e wifi show -e level 4 -e fully true", "network -e mobile hide", "status -e bluetooth hide -e alarm hide -e volume hide -e zen hide"):
            self.sh(demo + words)

    def shot(self, path):
        # A file, since exec-out can cut a large picture short.
        self.sh("screencap -p /sdcard/shot.png")
        image = Image.open(io.BytesIO(self.adb("exec-out", "cat", "/sdcard/shot.png"))).convert("RGB")
        self.sh("rm /sdcard/shot.png")
        image.save(path, optimize=True)
        print(path, *image.size)

    def keep(self, look, photo):
        """Makes [look] the wallpaper, on [photo] where it washes one."""
        self.sh(f"am force-stop {APP}; mkdir -p {FILES}; rm -f {FILES}/placed.txt {FILES}/picture.key {FILES}/picture.png")
        if "wash" in look:
            png = Path(photo).with_suffix(".play.png")
            Image.open(photo).convert("RGB").save(png)
            self.adb("push", str(png), f"{FILES}/picture.png")
        self.sh(f"echo '{look}' > {FILES}/color.txt; chown -R $(stat -c %u:%g /data/data/{APP}/files) {FILES}; chcon -R $(stat -c %C /data/data/{APP}/files) {FILES}")
        self.editor()
        self.tap("Apply")
        self.tap("Set wallpaper|Set Wallpaper")
        self.both()
        time.sleep(3)
        if APP not in self.sh("dumpsys wallpaper | grep mWallpaperComponent"):
            sys.exit("error: the wallpaper is not set")

    def both(self):
        """The home and lock screens, where Android asks which."""
        time.sleep(2)
        for node in self.nodes():
            if re.fullmatch("(?i)home( screen)? and lock screens?", node.get("text") or ""):
                self.tap("(?i)home( screen)? and lock screens?")
                return

    def editor(self):
        self.sh(f"am start -W -n {APP}/.app.MainActivity")
        time.sleep(3)
        # Once a wallpaper is applied the app is a button that opens the editor.
        if any(node.get("text") == "Edit wallpaper" for node in self.nodes()):
            self.tap("Edit wallpaper")
        time.sleep(3)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--serial", required=True)
    ap.add_argument("--form", required=True, choices=FORMS)
    ap.add_argument("--photo", required=True, help="The Tetons and the Snake River, as a JPEG")
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--only", help="looks to take, with commas between")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    device = Device(args.serial)
    if device.sh("whoami").strip() != "root":
        device.adb("root")
        time.sleep(2)
        device.adb("wait-for-device")
    width, height, density = FORMS[args.form]
    device.sh(f"wm size {width}x{height}; wm density {density}; input keyevent WAKEUP; wm dismiss-keyguard")
    time.sleep(5)
    try:
        kept = None
        for look, effect, name in SHOTS[args.form]:
            if args.only and look not in args.only.split(","):
                continue
            if look != kept:
                device.keep(LOOKS[look], args.photo)
                kept = look
            if effect is None:
                device.sh("input keyevent HOME")
            else:
                device.editor()
                device.tap(effect)
            device.bar()
            time.sleep(4)
            device.shot(args.out / f"{name}.png")
    finally:
        device.sh("am broadcast -a com.android.systemui.demo -e command exit; wm size reset; wm density reset")


if __name__ == "__main__":
    main()
