#!/usr/bin/env python3
"""Draws Drawer's launcher icon and writes it into the Android resources.

    python3 tool/make_icon.py                    # from the project folder
    python3 tool/make_icon.py --preview out.png  # also save a sheet of how it looks

The icon is a 3x3 grid of rounded app tiles in rainbow order (the drawer, sorted by
colour) on a dark indigo gradient. It is an adaptive icon (Android 8+), so the launcher
picks its shape:

  res/drawable/ic_launcher_background.xml        the gradient (a vector shape, any size)
  res/mipmap-*/ic_launcher_foreground.png        the tiles, per screen density
  res/mipmap-*/ic_launcher_monochrome.png        the tiles in white, for themed icons
  res/mipmap-*/ic_launcher.png                   flat fallback for anything else
  res/mipmap-anydpi-v26/ic_launcher.xml          ties the layers together

Sizes are in dp of the adaptive icon's 108 x 108 layer, whose middle 66 x 66 is always
visible whatever the mask; the grid stays inside that circle.
"""

import argparse
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

RES = Path(__file__).resolve().parent.parent / "android/app/src/main/res"

# The layer is 108 dp; everything below is in dp.
LAYER = 108
TILE = 12.0
GAP = 5.0
RADIUS = 3.6
GRID = 3 * TILE + 2 * GAP  # 46: its corners stay inside the 66 dp safe circle
ORIGIN = (LAYER - GRID) / 2

# Hue order, left to right, top to bottom.
TILES = [
    "#FF5A5F", "#FF9F43", "#FFD43B",
    "#51CF66", "#20C997", "#339AF0",
    "#5C7CFA", "#9775FA", "#F06595",
]
BACKGROUND_TOP_LEFT = "#2E3478"
BACKGROUND_BOTTOM_RIGHT = "#121531"

# Pixels per dp for each density bucket.
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
SUPERSAMPLE = 4  # drawn this much larger, then scaled down, for smooth edges


def rgb(hex_colour):
    h = hex_colour.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def tile_boxes(scale):
    for row in range(3):
        for col in range(3):
            x = (ORIGIN + col * (TILE + GAP)) * scale
            y = (ORIGIN + row * (TILE + GAP)) * scale
            yield (x, y, x + TILE * scale, y + TILE * scale)


def foreground(size, monochrome=False):
    """The tiles on a transparent 108 dp layer, `size` pixels square."""
    big = size * SUPERSAMPLE
    scale = big / LAYER
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    if not monochrome:
        # A soft shadow under the tiles, for depth.
        shadow = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        draw = ImageDraw.Draw(shadow)
        for x0, y0, x1, y1 in tile_boxes(scale):
            off = 1.2 * scale
            draw.rounded_rectangle((x0, y0 + off, x1, y1 + off), RADIUS * scale, fill=(0, 0, 0, 110))
        layer = Image.alpha_composite(layer, shadow.filter(ImageFilter.GaussianBlur(1.4 * scale)))
    draw = ImageDraw.Draw(layer)
    for box, colour in zip(tile_boxes(scale), TILES):
        fill = (255, 255, 255, 255) if monochrome else rgb(colour) + (255,)
        draw.rounded_rectangle(box, RADIUS * scale, fill=fill)
    return layer.resize((size, size), Image.LANCZOS)


def background(size):
    """The gradient as pixels, top left to bottom right (for previews and the fallback)."""
    a, b = rgb(BACKGROUND_TOP_LEFT), rgb(BACKGROUND_BOTTOM_RIGHT)
    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            px[x, y] = tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)
    return img


def composite(size):
    return Image.alpha_composite(background(size), foreground(size))


def masked(icon, shape):
    """The icon as a launcher shows it: the middle 72 of 108 dp, cut to a shape."""
    n = icon.width
    inner = round(n * 72 / LAYER)
    cut = (n - inner) // 2
    icon = icon.crop((cut, cut, cut + inner, cut + inner))
    big = inner * SUPERSAMPLE
    mask = Image.new("L", (big, big), 0)
    draw = ImageDraw.Draw(mask)
    if shape == "circle":
        draw.ellipse((0, 0, big - 1, big - 1), fill=255)
    elif shape == "squircle":
        # |x|^4 + |y|^4 = 1, as many Android launchers use.
        r = big / 2
        points = []
        for i in range(720):
            t = 2 * math.pi * i / 720
            c, s = math.cos(t), math.sin(t)
            points.append((r + r * math.copysign(abs(c) ** 0.5, c), r + r * math.copysign(abs(s) ** 0.5, s)))
        draw.polygon(points, fill=255)
    else:  # rounded square
        draw.rounded_rectangle((0, 0, big - 1, big - 1), big * 0.22, fill=255)
    out = Image.new("RGBA", (inner, inner), (0, 0, 0, 0))
    out.paste(icon, (0, 0), mask.resize((inner, inner), Image.LANCZOS))
    return out


def write_resources():
    for bucket, ratio in DENSITIES.items():
        folder = RES / f"mipmap-{bucket}"
        folder.mkdir(parents=True, exist_ok=True)
        layer_px = round(LAYER * ratio)
        foreground(layer_px).save(folder / "ic_launcher_foreground.png", optimize=True)
        foreground(layer_px, monochrome=True).save(folder / "ic_launcher_monochrome.png", optimize=True)
        # The flat fallback is 48 dp: the rounded-square view, scaled.
        legacy_px = round(48 * ratio)
        flat = masked(composite(layer_px * 2), "rounded").resize((legacy_px, legacy_px), Image.LANCZOS)
        flat.save(folder / "ic_launcher.png", optimize=True)

    (RES / "drawable").mkdir(exist_ok=True)
    (RES / "drawable/ic_launcher_background.xml").write_text(
        f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Written by tool/make_icon.py. -->
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient
        android:angle="315"
        android:startColor="{BACKGROUND_TOP_LEFT}"
        android:endColor="{BACKGROUND_BOTTOM_RIGHT}" />
</shape>
"""
    )
    (RES / "mipmap-anydpi-v26").mkdir(exist_ok=True)
    (RES / "mipmap-anydpi-v26/ic_launcher.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<!-- Written by tool/make_icon.py. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
"""
    )


def write_preview(path):
    """Three launcher shapes, small sizes, and a themed (monochrome) version."""
    big = 432
    icon = composite(big)
    shapes = [masked(icon, s) for s in ("circle", "squircle", "rounded")]
    pad = 40
    w = shapes[0].width
    sheet = Image.new("RGBA", (pad + 3 * (w + pad), w + 2 * pad + 180), (236, 239, 244, 255))
    for i, s in enumerate(shapes):
        sheet.alpha_composite(s, (pad + i * (w + pad), pad))
    # As it would appear in a home screen grid, on a dark and a light wallpaper.
    y = w + 2 * pad
    sheet.paste((32, 36, 48, 255), (0, y, sheet.width // 2, sheet.height))
    x = pad
    for px in (48 * 3, 48 * 2):  # 48 dp at xxhdpi and xhdpi
        small = masked(composite(px * 108 // 72 + 1), "squircle").resize((px, px), Image.LANCZOS)
        sheet.alpha_composite(small, (x, y + 10))
        x += px + pad
    # Themed: the monochrome layer, tinted, on a pale circle.
    mono = foreground(big, monochrome=True)
    tint = Image.new("RGBA", mono.size, (34, 60, 120, 255))
    tint.putalpha(mono.getchannel("A"))
    disc = Image.alpha_composite(Image.new("RGBA", mono.size, (200, 215, 245, 255)), tint)
    themed = masked(disc, "circle").resize((144, 144), Image.LANCZOS)
    sheet.alpha_composite(themed, (sheet.width // 2 + pad, y + 10))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--preview", type=Path, help="also save a preview sheet here")
    parser.add_argument("--preview-only", action="store_true", help="do not write the resources")
    args = parser.parse_args()
    if not args.preview_only:
        write_resources()
        print(f"Wrote the icon into {RES}")
    if args.preview:
        write_preview(args.preview)
        print(f"Preview: {args.preview}")
