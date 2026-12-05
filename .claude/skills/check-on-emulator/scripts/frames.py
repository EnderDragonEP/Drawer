#!/usr/bin/env python3
"""Records the device's screen while something happens on it, and lays the frames out on one
sheet, to look at a change of screen frame by frame.

    python3 .claude/skills/check-on-emulator/scripts/frames.py sheet.png --do "input keyevent KEYCODE_HOME"
    python3 .../frames.py sheet.png --do "am start -n dev.ender.drawer.try/dev.ender.drawer.MainActivity" --count 18

--do is run with `adb shell` a second into the recording. The sheet starts a little before
it, and reads from left to right, top to bottom. The recorder keeps a frame only when the
screen changes, so frames are not evenly spaced in time: a still screen gives none.

Needs Pillow, adb (on the PATH, or in the Android SDK) and ffmpeg.
"""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from PIL import Image

ON_DEVICE = "/sdcard/frames-recording.mp4"


def find_adb():
    found = shutil.which("adb")
    if found:
        return found
    places = [os.environ.get(name) for name in ("ANDROID_HOME", "ANDROID_SDK_ROOT")]
    if os.environ.get("LOCALAPPDATA"):
        places.append(os.path.join(os.environ["LOCALAPPDATA"], "Android", "Sdk"))
    places.append(os.path.expanduser("~/Android/Sdk"))
    places.append(os.path.expanduser("~/Library/Android/sdk"))
    for place in filter(None, places):
        for name in ("adb.exe", "adb"):
            adb = Path(place) / "platform-tools" / name
            if adb.is_file():
                return str(adb)
    sys.exit("adb was not found: put it on the PATH, or set ANDROID_HOME.")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("out", type=Path, help="the sheet of frames to write (a PNG)")
    parser.add_argument("--do", required=True, help="what to run on the device (with `adb shell`) while recording")
    parser.add_argument("--serial", help="the device, as `adb devices` lists it (default: the only one)")
    parser.add_argument("--before", type=float, default=1.0, help="seconds recorded before --do runs (default 1)")
    parser.add_argument("--after", type=float, default=1.5, help="seconds recorded after it (default 1.5)")
    parser.add_argument("--count", type=int, default=12, help="how many frames on the sheet (default 12)")
    parser.add_argument("--cols", type=int, default=6, help="frames in a row (default 6)")
    parser.add_argument("--width", type=int, default=180, help="width of a frame on the sheet (default 180)")
    args = parser.parse_args()

    if not shutil.which("ffmpeg"):
        sys.exit("ffmpeg was not found on the PATH.")
    adb = [find_adb()] + (["-s", args.serial] if args.serial else [])
    # Git Bash would turn /sdcard/... into a Windows path.
    env = dict(os.environ, MSYS_NO_PATHCONV="1")

    def shell(*command, **more):
        return subprocess.run(adb + ["shell", *command], env=env, **more)

    shell("rm", "-f", ON_DEVICE)
    recorder = subprocess.Popen(adb + ["shell", "screenrecord", "--bit-rate", "20000000", ON_DEVICE], env=env)
    try:
        time.sleep(args.before)
        shell(args.do, check=True)
        time.sleep(args.after)
    finally:
        # Interrupted, the recorder finishes its file. Killed, it leaves one that cannot be read.
        shell("pkill", "-INT", "screenrecord")
        recorder.wait()
    time.sleep(0.8)

    with tempfile.TemporaryDirectory() as tmp:
        video = os.path.join(tmp, "recording.mp4")
        subprocess.run(adb + ["pull", ON_DEVICE, video], env=env, check=True, capture_output=True)
        shell("rm", "-f", ON_DEVICE)
        # Every frame the recorder kept, from just before --do ran. (Quietly: frames that
        # share a time stamp are each warned about.)
        subprocess.run(
            ["ffmpeg", "-loglevel", "fatal", "-ss", str(max(0.0, args.before - 0.2)), "-i", video]
            + ["-fps_mode", "passthrough", "-frames:v", str(args.count), os.path.join(tmp, "frame%03d.png")],
            check=True,
        )
        frames = sorted(Path(tmp).glob("frame*.png"))
        if not frames:
            sys.exit("No frames: the screen did not change while recording.")
        with Image.open(frames[0]) as first:
            height = round(first.height * args.width / first.width)
        rows = (len(frames) + args.cols - 1) // args.cols
        sheet = Image.new("RGB", (args.cols * args.width, rows * height), "white")
        for i, frame in enumerate(frames):
            with Image.open(frame) as picture:
                small = picture.convert("RGB").resize((args.width, height))
            sheet.paste(small, ((i % args.cols) * args.width, (i // args.cols) * height))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.out)
    print(f"Wrote {args.out} ({len(frames)} frames, {sheet.width} x {sheet.height})")


if __name__ == "__main__":
    main()
