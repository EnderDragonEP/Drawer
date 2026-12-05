#!/usr/bin/env python3
"""Compares newly taken pictures with the README's, and says which really changed.

    python3 .claude/skills/readme-pictures/scripts/compare.py <folder of new pictures> [--into .asset]
    python3 .../compare.py <folder> --copy          # also copy those that changed into .asset/

A picture is "the same" when no pixel differs, "noise" when none differs by more than a few
steps (the GPU's rounding, from run to run), and "changed" otherwise, with where. Only
changed and new pictures are copied: noise would make a commit of pictures that look alike.

Needs Pillow.
"""

import argparse
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageChops

NOISE = 3  # steps of 255


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("new", type=Path, help="the folder the new pictures were saved in")
    parser.add_argument("--into", type=Path, default=Path(".asset"), help="the README's pictures (default .asset)")
    parser.add_argument("--copy", action="store_true", help="copy the changed and new pictures into --into")
    args = parser.parse_args()

    pictures = sorted(p for p in args.new.iterdir() if p.suffix.lower() in (".png", ".webp"))
    if not pictures:
        sys.exit(f"No pictures in {args.new}.")
    changed = []
    for new in pictures:
        old = args.into / new.name
        if not old.exists():
            print(f"{new.name}: new")
            changed.append(new)
            continue
        with Image.open(old) as a, Image.open(new) as b:
            a, b = a.convert("RGB"), b.convert("RGB")
            if a.size != b.size:
                print(f"{new.name}: changed, {a.size[0]} x {a.size[1]} -> {b.size[0]} x {b.size[1]}")
                changed.append(new)
                continue
            difference = ImageChops.difference(a, b)
            box = difference.getbbox()
            most = max(high for _, high in difference.getextrema())
        if box is None:
            print(f"{new.name}: same")
        elif most <= NOISE:
            print(f"{new.name}: noise (by {most} at most, in {box})")
        else:
            print(f"{new.name}: changed, in {box} (left, top, right, bottom), by {most} at most")
            changed.append(new)
    if args.copy:
        for new in changed:
            shutil.copy2(new, args.into / new.name)
            print(f"Copied {new.name} into {args.into}")


if __name__ == "__main__":
    main()
