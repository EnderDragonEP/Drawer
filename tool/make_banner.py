#!/usr/bin/env python3
"""Draws the banner at the top of the README, .asset/banner.webp, or the tall one for an app store.

    python3 tool/make_banner.py                  # from the project folder
    python3 tool/make_banner.py --vertical       # .asset/banner-vertical.png
    python3 tool/make_banner.py --serial emulator-5554

The banner is a page of the app's own widgets, tool/banner.dart: Drawer's name and what it
is, beside a slice of its App page (a category's title bar, a grid of icons and the glass
category bar with its lens lifted) over an abstract wallpaper. Its glass is the real one,
liquid_glass_widgets', which is a shader that runs on a device's GPU. So this script builds
that page as an app, runs it on an Android emulator or phone, and takes a picture of the
screen. It then draws Drawer's icon (make_icon.py's) beside the name and rounds the corners.
What the banner says and shows is at the top of tool/banner.dart.

--vertical draws the same banner as tall as a phone's screen (1080 x 1920, 9:16), for an app
store: the icon, the name and the words at the top, the App page under them, larger. It is
saved as a PNG with square corners and nothing see-through, as stores want; they round the
corners themselves.

On the device, the page is an app of its own (dev.ender.drawer.banner), beside Drawer, and
is removed again. While the script runs, the display is set to 1.5 pixels a dp, and turned
on its side for the wide banner (upright for the tall one), which is put back afterwards; a
launcher may rearrange its home screen for that, so an emulator is the device to use. A
phone is used only when --serial names it.

Needs Pillow, Flutter (with `flutter pub get` run), adb, and a running emulator or a
connected phone whose screen is at least 1920 x 720 pixels (1080 x 1920 for --vertical).
"""

import argparse
import io
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import NamedTuple

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_icon import composite, masked  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent

# The pixels a dp the banner is drawn and saved at: sharp on a phone's or a laptop's screen.
SCALE = 1.5
DENSITY = round(160 * SCALE)  # Android's name for 1.5 pixels a dp


class Shape(NamedTuple):
    """One shape of the banner, with the numbers tool/banner.dart has for it (`_Layout`)."""

    size: tuple  # the page, in dp
    icon: tuple  # the room kept for Drawer's icon: left, top, size, in dp
    corner: int  # how round the corners are, in dp; 0 for square ones and nothing see-through
    rotation: int  # Android's user_rotation while it is drawn: 1 on its side, 0 upright
    define: str  # what tool/banner.dart is built with, to draw this shape
    out: Path


SHAPES = {
    # The README's: 1920 x 720. A PNG of it is over a megabyte, so it is saved as WebP, which
    # keeps the gradients smooth in a tenth of that.
    "wide": Shape((1280, 480), (76, 92, 108), 28, 1, "BANNER=wide", ROOT / ".asset/banner.webp"),
    # An app store's: 1080 x 1920, as a phone's screen. A PNG, as stores take.
    "vertical": Shape((720, 1280), (288, 104, 144), 0, 0, "BANNER=vertical", ROOT / ".asset/banner-vertical.png"),
}

# The page as an app: Drawer's id with a suffix (android/app/build.gradle.kts).
SUFFIX = ".banner"
APP = "dev.ender.drawer" + SUFFIX
ACTIVITY = APP + "/dev.ender.drawer.MainActivity"
# Around the page on the screen (tool/banner.dart): its edges are found by it.
SURROUND = (255, 0, 255)

PLATFORMS = {"x86_64": "android-x64", "arm64-v8a": "android-arm64", "armeabi-v7a": "android-arm"}


def tool(name, *places):
    """The path of a command line tool: on the PATH, or in one of [places]."""
    found = shutil.which(name)
    if found:
        return found
    for place in places:
        for file in (Path(place) / name, Path(place) / (name + ".exe")):
            if file.is_file():
                return str(file)
    sys.exit(f"No {name} found: put it on the PATH.")


def sdk_places():
    homes = [os.environ.get("ANDROID_HOME"), os.environ.get("ANDROID_SDK_ROOT")]
    if os.environ.get("LOCALAPPDATA"):
        homes.append(Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk")
    homes += [Path.home() / "Android/Sdk", Path.home() / "Library/Android/sdk"]
    return [Path(home) / "platform-tools" for home in homes if home]


class Device:
    def __init__(self, adb, serial):
        self.adb, self.serial = adb, serial

    def run(self, *args, check=True, binary=False):
        done = subprocess.run([self.adb, "-s", self.serial, *args], capture_output=True, check=False)
        if check and done.returncode != 0:
            sys.exit(f"adb {' '.join(args)} failed:\n{done.stderr.decode(errors='replace').strip()}")
        return done.stdout if binary else done.stdout.decode(errors="replace").strip()

    def shell(self, command, check=True):
        return self.run("shell", command, check=check)


def device(adb, serial):
    """The device to draw on: [serial], or the one emulator that is running."""
    listed = subprocess.run([adb, "devices"], capture_output=True, text=True, check=True).stdout
    ready = [line.split()[0] for line in listed.splitlines()[1:] if line.split()[1:2] == ["device"]]
    if serial:
        if serial not in ready:
            sys.exit(f"{serial} is not connected (adb devices: {', '.join(ready) or 'none'}).")
        return Device(adb, serial)
    emulators = [s for s in ready if s.startswith("emulator-")]
    if len(emulators) == 1:
        return Device(adb, emulators[0])
    if emulators:
        sys.exit(f"Several emulators are running ({', '.join(emulators)}): name one with --serial.")
    if ready:
        sys.exit(
            f"No emulator is running. To draw on a phone ({', '.join(ready)}), name it with --serial:"
            " its display's density is changed while the script runs."
        )
    sys.exit("No device: start an Android emulator (or connect a phone and name it with --serial).")


def build(target, platform, entry="tool/banner.dart", suffix=SUFFIX, defines=()):
    """Builds [entry] as an app of its own (Drawer's id with [suffix]), with [defines]
    (`NAME=value`, for String.fromEnvironment), and returns its APK, moved to [target].
    tool/make_screenshots.py builds its page this way too."""
    flutter = shutil.which("flutter")
    if not flutter:
        sys.exit("Flutter is not on the PATH.")
    print(f"Building the page ({entry})...", flush=True)
    done = subprocess.run(
        [flutter, "build", "apk", "--release", "-t", entry, "--target-platform", platform]
        + ["-P", f"idSuffix={suffix}"]
        + [f"--dart-define={define}" for define in defines],
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )
    built = ROOT / "build/app/outputs/flutter-apk/app-release.apk"
    if done.returncode != 0 or not built.is_file():
        sys.exit(f"The build failed:\n{done.stdout[-3000:]}\n{done.stderr[-3000:]}")
    # Not left where Drawer's own APK is built: it is not Drawer.
    built.with_name(built.name + ".sha1").unlink(missing_ok=True)
    return Path(shutil.move(built, target))


def screenshot(phone, shape):
    """The page on the device's screen, as a picture of the screen."""
    width, height = (int(v) for v in phone.shell("wm size").splitlines()[-1].split()[-1].split("x"))
    need = [round(v * SCALE) for v in shape.size]
    # Either way up: the page is drawn the way up it needs.
    if any(have < needed for have, needed in zip(sorted((width, height)), sorted(need))):
        sys.exit(f"The screen is {width} x {height}: too small for {need[0]} x {need[1]}.")
    phone.shell("input keyevent KEYCODE_WAKEUP")
    # What to put back: a density that was set on the device already (or its own), and
    # which way up the screen was.
    set_before = [line.split()[-1] for line in phone.shell("wm density").splitlines() if "Override" in line]
    turning = {name: phone.shell(f"settings get system {name}") for name in ("accelerometer_rotation", "user_rotation")}
    phone.shell(f"wm density {DENSITY}")
    # On its side (or upright), whichever way the device is held. (At this density Android
    # takes a phone for a tablet, where an app's own wish to be on its side is not heard.)
    phone.shell("settings put system accelerometer_rotation 0")
    phone.shell(f"settings put system user_rotation {shape.rotation}")
    time.sleep(2)
    try:
        phone.run("logcat", "-c", check=False)
        phone.shell(f"am start -n {ACTIVITY}")
        print("Drawing it...", flush=True)
        # The page says when its glass has settled (tool/banner.dart).
        until = time.monotonic() + 90
        while "banner: ready" not in phone.run("logcat", "-d", "-s", "flutter:I", check=False):
            if time.monotonic() > until:
                sys.exit("The page did not come up on the device.")
            time.sleep(1)
        return Image.open(io.BytesIO(phone.run("exec-out", "screencap", "-p", binary=True))).convert("RGB")
    finally:
        phone.shell(f"am force-stop {APP}", check=False)
        phone.shell(f"wm density {set_before[0] if set_before else 'reset'}", check=False)
        for name, value in reversed(turning.items()):
            if value.isdigit():
                phone.shell(f"settings put system {name} {value}", check=False)


def page_of(screen, shape):
    """The page, cut out of the picture of the [screen]: all that is not the colour around it."""
    def around(x, y):
        return all(abs(a - b) <= 8 for a, b in zip(screen.getpixel((x, y)), SURROUND))

    # From the middle of the screen, which is on the page, out to the colour around it.
    cx, cy = screen.width // 2, screen.height // 2
    if around(cx, cy):
        sys.exit("The page is not in the middle of the screen.")
    left, right, top, bottom = cx, cx, cy, cy
    while left > 0 and not around(left - 1, cy):
        left -= 1
    while right < screen.width - 1 and not around(right + 1, cy):
        right += 1
    while top > 0 and not around(cx, top - 1):
        top -= 1
    while bottom < screen.height - 1 and not around(cx, bottom + 1):
        bottom += 1
    page = screen.crop((left, top, right + 1, bottom + 1))
    size = tuple(round(v * SCALE) for v in shape.size)
    if page.size != size:
        sys.exit(f"The page on the screen is {page.size}, not {size}.")
    return page.convert("RGBA")


def px(dp):
    return round(dp * SCALE)


def with_icon(page, shape):
    """Drawer's icon in the room kept for it, over its shadow."""
    left, top, size = (px(v) for v in shape.icon)
    icon = masked(composite(432 * 3), "rounded").resize((size, size), Image.LANCZOS)
    # Its shadow: 10 dp below, soft, at 35%.
    shadow = Image.new("RGBA", page.size, (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 255), (left, top + px(10)), icon.getchannel("A"))
    shadow = shadow.filter(ImageFilter.GaussianBlur(px(11)))
    shadow.putalpha(shadow.getchannel("A").point(lambda a: round(a * 0.35)))
    page = Image.alpha_composite(page, shadow)
    page.alpha_composite(icon, (left, top))
    return page


def rounded(page, corner):
    """The page with corners [corner] dp round, see-through outside them; with none, the page
    without anything see-through."""
    if not corner:
        return page.convert("RGB")
    smooth = 4  # drawn this much larger, then scaled down, for smooth edges
    mask = Image.new("L", (page.width * smooth, page.height * smooth), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, mask.width - 1, mask.height - 1), px(corner) * smooth, fill=255
    )
    page.putalpha(ImageChops.multiply(page.getchannel("A"), mask.resize(page.size, Image.LANCZOS)))
    return page


def render(shape, out, serial=None, keep_shot=None):
    adb = tool("adb", *sdk_places())
    phone = device(adb, serial)
    abi = phone.shell("getprop ro.product.cpu.abi")
    if abi not in PLATFORMS:
        sys.exit(f"{phone.serial} is a {abi} device, which Flutter does not build for.")
    with tempfile.TemporaryDirectory() as tmp:
        apk = build(Path(tmp) / "banner.apk", PLATFORMS[abi], defines=[shape.define])
        phone.run("install", "-r", str(apk))
        try:
            screen = screenshot(phone, shape)
        finally:
            phone.run("uninstall", APP, check=False)
    if keep_shot:
        screen.save(keep_shot)
    image = rounded(with_icon(page_of(screen, shape), shape), shape.corner)
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.suffix.lower() == ".webp":
        image.save(out, quality=92, method=6)
    else:
        image.save(out, optimize=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--vertical", action="store_true", help="the tall banner, for an app store (1080 x 1920)")
    parser.add_argument("--out", type=Path, help="where to save it (default .asset/banner.webp, or .asset/banner-vertical.png)")
    parser.add_argument("--serial", help="the device to draw on, as `adb devices` lists it (default: the running emulator)")
    parser.add_argument("--screen", type=Path, help="also keep the picture of the whole screen here (a PNG)")
    args = parser.parse_args()
    shape = SHAPES["vertical" if args.vertical else "wide"]
    out = args.out or shape.out
    render(shape, out, args.serial, args.screen)
    with Image.open(out) as saved:
        size = saved.size
    print(f"Wrote {out} ({size[0]} x {size[1]}, {out.stat().st_size // 1024} KB)")
