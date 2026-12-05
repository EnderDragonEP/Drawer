#!/usr/bin/env python3
"""Takes the screenshots in the README, .asset/screenshot-*.png.

    python3 tool/make_screenshots.py                  # from the project folder
    python3 tool/make_screenshots.py --serial emulator-5554
    python3 tool/make_screenshots.py --only folder popup

The screenshots are of the app itself, playing its own scenes: tool/screenshots.dart is
Drawer, set up for the pictures (a wallpaper, a folder, some apps hidden), with a finger of
its own that drags the lens, opens the folder, pulls the index strip out and so on. This
script builds that file as an app, runs it on an Android emulator or phone, and takes a
picture of the screen each time the app says a scene is ready. What each scene shows is in
tool/screenshots.dart.

On the device:

  - The scenes are an app of their own (dev.ender.drawer.shots), beside Drawer, and removed
    again: the Drawer on the device and what is set up in it are left alone.
  - The apps the pictures show are installed, if they are not there (APPS below): a few
    open-source apps from F-Droid, and Brave. They are downloaded once, into
    build/screenshot-apps/, and checked against the SHA-256 kept here. They stay on the
    device. They are never opened. --no-apps takes the pictures with what is there.
  - While the script runs, the status bar is in Android's demo mode (9:41, Wi-Fi and a full
    battery, no notifications) and the device in dark mode; both are put back afterwards.

The pictures are saved 720 pixels wide. Settings and Appearance are taken from top to bottom:
the app scrolls them by whole pixels and says how far, and the pieces are joined by that.

Needs Pillow, Flutter (with `flutter pub get` run), adb, and a running emulator or a
connected phone. They were taken on an emulator of 1080 x 2400 pixels at 420 dpi.
"""

import argparse
import hashlib
import io
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
from pathlib import Path

from PIL import Image

sys.dont_write_bytecode = True  # or the import below leaves a tool/__pycache__
sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_banner import PLATFORMS, ROOT, build, device, sdk_places, tool  # noqa: E402

OUT = ROOT / ".asset"
WIDTH = 720  # of the saved pictures

# The scenes as an app: Drawer's id with a suffix (android/app/build.gradle.kts).
SUFFIX = ".shots"
APP = "dev.ender.drawer" + SUFFIX
ACTIVITY = APP + "/dev.ender.drawer.MainActivity"
ENTRY = "tool/screenshots.dart"

# The scenes, in the order tool/screenshots.dart plays them, and the file each is saved as.
SCENES = {
    "lens": "screenshot-lens.png",
    "folder": "screenshot-folder.png",
    "popup": "screenshot-popup.png",
    "search": "screenshot-search.png",
    "index": "screenshot-index.png",
    "menu": "screenshot-menu.png",
    "settings": "screenshot-settings-full.png",
    "appearance": "screenshot-appearance-full.png",
}

# The apps the pictures show besides the device's own: (name, package, version, where from,
# SHA-256, the ABI it is for or None for any). Versions are fixed, so that the pictures come
# out the same another day. Brave has a build for each kind of processor; the first that the
# device runs is taken (an x86_64 emulator runs arm64 apps too, and that build is half the
# size).
FDROID = "https://f-droid.org/repo/{package}_{code}.apk"
BRAVE = "https://github.com/brave/brave-browser/releases/download/v1.101.62/{file}"
APPS = [
    ("Aegis", "com.beemdevelopment.aegis", "3.4.3", FDROID.format(package="com.beemdevelopment.aegis", code=82),
     "0eecec45de0da3ff1358004b51e2960d9178551643a6ed44f6496ea9ec999c19", None),
    ("Catima", "me.hackerchick.catima", "2.46.1", FDROID.format(package="me.hackerchick.catima", code=1010),
     "51fc905c91fcd9ffa17ded84925355e9f2e79cf077f95890cb5055d5539ab3f5", None),
    ("File Manager", "org.fossify.filemanager", "1.6.5", FDROID.format(package="org.fossify.filemanager", code=17),
     "ba653eade09420992b7d0168febf2bf2b7c0b5392c0c1199a5c2a752d20dc9f4", None),
    ("KDE Connect", "org.kde.kdeconnect_tp", "1.37.5", FDROID.format(package="org.kde.kdeconnect_tp", code=13705),
     "a0dec0ccd84590814415b10d882d5932bad1d3307c00a3c48fd4b5a91a2ab07b", None),
    ("Notes", "org.fossify.notes", "1.7.0", FDROID.format(package="org.fossify.notes", code=13),
     "5a56e0e39cc488e1f3b947d3801006d3b7450ec73c67f03195c64c5fd3b6bced", None),
    ("Tasks", "org.tasks", "15.14.2", FDROID.format(package="org.tasks", code=151414),
     "fdd4218676647140275706018a5e8f7ef94047d73bd40a25c4db75cfc0a11611", None),
    ("Breezy Weather", "org.breezyweather", "6.2.2", FDROID.format(package="org.breezyweather", code=60202),
     "1369d817d426498715f8ccb6750baff19dadd78e85f707088e9bca43977570c0", None),
    ("Brave", "com.brave.browser", "1.101.62", BRAVE.format(file="Bravearm64Universal.apk"),
     "4a12887544e7f76e1b3cbaa03ebc11f6ee541aafac19a22233277f414bb64e70", "arm64-v8a"),
    ("Brave", "com.brave.browser", "1.101.62", BRAVE.format(file="BraveMonox64.apk"),
     "f2a6aa84fab65a42ca25e241fbf1218c67e289e36ca8285ab263a7fdd90d6e2c", "x86_64"),
]
DOWNLOADS = ROOT / "build/screenshot-apps"


def sha256(file):
    digest = hashlib.sha256()
    with open(file, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def downloaded(name, url, sha):
    """The APK at [url], downloaded once and checked against [sha]."""
    DOWNLOADS.mkdir(parents=True, exist_ok=True)
    file = DOWNLOADS / f"{sha[:16]}-{url.rsplit('/', 1)[-1]}"
    if not file.is_file():
        print(f"Downloading {name} ({url})...", flush=True)
        part = file.with_suffix(".part")
        with urllib.request.urlopen(url, timeout=120) as response, open(part, "wb") as f:
            for block in iter(lambda: response.read(1 << 20), b""):
                f.write(block)
        part.replace(file)
    if sha256(file) != sha:
        file.unlink()
        sys.exit(f"{name}: what was downloaded from {url} is not the file expected (SHA-256). It was deleted.")
    return file


def install_apps(phone):
    """Puts the apps of the pictures on the device, those that are not there."""
    there = {line.split(":", 1)[1] for line in phone.shell("pm list packages").splitlines() if ":" in line}
    abis = phone.shell("getprop ro.product.cpu.abilist").split(",")
    done = set()
    for name, package, version, url, sha, abi in APPS:
        if package in there or package in done or (abi and abi not in abis):
            continue
        apk = downloaded(name, url, sha)
        print(f"Installing {name} {version}...", flush=True)
        said = subprocess.run(
            [phone.adb, "-s", phone.serial, "install", "-r", str(apk)],
            capture_output=True,
            text=True,
            errors="replace",
            check=False,
        )
        if said.returncode == 0 and "Success" in said.stdout:
            done.add(package)
        else:
            why = (said.stdout + said.stderr).strip().splitlines()
            print(f"  {name} was not installed, and is left out: {why[-1] if why else '?'}")


class Setting:
    """Something of the device set for the pictures, and put back as it was."""

    def __init__(self, phone, read, write, value):
        self.phone, self.write = phone, write
        self.before = read(phone)
        phone.shell(write.format(value), check=False)

    def restore(self):
        if self.before is not None:
            self.phone.shell(self.write.format(self.before), check=False)


def night_mode(phone):
    said = phone.shell("cmd uimode night", check=False)  # "Night mode: yes"
    mode = said.rsplit(":", 1)[-1].strip() if ":" in said else None
    return mode if mode in ("yes", "no", "auto") else None


def demo_allowed(phone):
    value = phone.shell("settings get global sysui_demo_allowed", check=False)
    return value if value.isdigit() else "0"


def demo(phone, *args):
    extras = " ".join(f"-e {key} {value}" for key, value in zip(args[::2], args[1::2]))
    phone.shell(f"am broadcast -a com.android.systemui.demo {extras}", check=False)


def clean_status_bar(phone):
    """9:41, Wi-Fi and a full battery, and nothing else."""
    demo(phone, "command", "enter")
    demo(phone, "command", "clock", "hhmm", "0941")
    demo(phone, "command", "battery", "level", "100", "plugged", "false")
    demo(phone, "command", "network", "mobile", "hide")
    demo(phone, "command", "network", "wifi", "show", "level", "4", "fully", "true")
    demo(phone, "command", "notifications", "visible", "false")
    # Demo mode leaves the icons of Android's own notifications. This takes them all away.
    phone.shell("cmd statusbar send-disable-flag notification-icons", check=False)


def usual_status_bar(phone):
    phone.shell("cmd statusbar send-disable-flag none", check=False)
    demo(phone, "command", "exit")


def capture(phone):
    return Image.open(io.BytesIO(phone.run("exec-out", "screencap", "-p", binary=True))).convert("RGB")


def play(phone):
    """Runs the scenes, and returns the pictures taken: for each scene, a list of
    (what the app said about it, the picture of the screen)."""
    phone.run("logcat", "-c", check=False)
    log = subprocess.Popen(
        [phone.adb, "-s", phone.serial, "logcat", "-v", "raw", "-s", "flutter:I"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    # A scene that never comes ends the wait.
    late = threading.Timer(240, log.kill)
    late.start()
    shots = {}
    try:
        phone.shell(f"am start -n {ACTIVITY}")
        print("Playing the scenes...", flush=True)
        for line in log.stdout:
            line = line.strip()
            if not line.startswith("shots: "):
                continue
            said = line[len("shots: "):].split()
            if said[0] == "done":
                return shots
            if said[0] == "failed":
                sys.exit(f"The scenes stopped: {' '.join(said[1:])}")
            if said[0] == "type":
                # On the keyboard, as a user types: the app can't type into Android's keyboard.
                phone.shell(f"input text {said[1]}")
                continue
            shots.setdefault(said[0], []).append((said[1:], capture(phone)))
            print(f"  {' '.join(said)}", flush=True)
        sys.exit("The scenes did not finish on the device (adb logcat -s flutter:I says why).")
    finally:
        late.cancel()
        log.kill()
        phone.shell(f"am force-stop {APP}", check=False)


def whole(pieces):
    """A page from top to bottom, of pictures of it scrolled further and further: each is
    said to be `at <pixels scrolled> inset <pixels of the screen's bottom edge>`."""
    def number(said, word):
        return int(said[said.index(word) + 1])

    first_said, first = pieces[0]
    height = first.height
    inset = number(first_said, "inset")
    rows = [first.crop((0, 0, first.width, height - inset))]
    at = number(first_said, "at")
    for said, picture in pieces[1:]:
        further = number(said, "at") - at
        at += further
        if further <= 0:
            continue
        if further > height - inset:
            sys.exit("The page was scrolled further than a screen between two pictures.")
        # What came up from under the bottom edge.
        rows.append(picture.crop((0, height - inset - further, picture.width, height - inset)))
    # The bottom edge itself, with Android's gesture bar, once.
    last = pieces[-1][1]
    rows.append(last.crop((0, height - inset, last.width, height)))
    page = Image.new("RGB", (first.width, sum(r.height for r in rows)))
    y = 0
    for r in rows:
        page.paste(r, (0, y))
        y += r.height
    return page


def save(picture, file):
    height = round(picture.height * WIDTH / picture.width)
    picture.resize((WIDTH, height), Image.LANCZOS).save(file, optimize=True)
    print(f"Wrote {file} ({WIDTH} x {height}, {file.stat().st_size // 1024} KB)")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--serial", help="the device, as `adb devices` lists it (default: the running emulator)")
    parser.add_argument("--only", nargs="+", choices=list(SCENES), metavar="SCENE", help=f"save only these ({', '.join(SCENES)})")
    parser.add_argument("--no-apps", action="store_true", help="do not install the apps of the pictures")
    parser.add_argument("--out", type=Path, default=OUT, help=f"the folder to save them in (default {OUT.relative_to(ROOT)})")
    args = parser.parse_args()

    adb = tool("adb", *sdk_places())
    phone = device(adb, args.serial)
    abi = phone.shell("getprop ro.product.cpu.abi")
    if abi not in PLATFORMS:
        sys.exit(f"{phone.serial} is a {abi} device, which Flutter does not build for.")
    if not args.no_apps:
        install_apps(phone)

    with tempfile.TemporaryDirectory() as tmp:
        apk = build(Path(tmp) / "shots.apk", PLATFORMS[abi], ENTRY, SUFFIX)
        phone.run("install", "-r", str(apk))
    phone.shell("input keyevent KEYCODE_WAKEUP")
    settings = [
        Setting(phone, night_mode, "cmd uimode night {}", "yes"),
        Setting(phone, demo_allowed, "settings put global sysui_demo_allowed {}", "1"),
    ]
    try:
        clean_status_bar(phone)
        time.sleep(1)
        shots = play(phone)
    finally:
        usual_status_bar(phone)
        for setting in reversed(settings):
            setting.restore()
        phone.run("uninstall", APP, check=False)

    args.out.mkdir(parents=True, exist_ok=True)
    for scene, file in SCENES.items():
        if args.only and scene not in args.only:
            continue
        pieces = shots.get(scene)
        if not pieces:
            print(f"No picture of {scene}.")
            continue
        save(whole(pieces) if "at" in pieces[0][0] else pieces[-1][1], args.out / file)


if __name__ == "__main__":
    main()
