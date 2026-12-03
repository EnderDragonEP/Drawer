#!/usr/bin/env python3
"""Draws the banner at the top of the README, .asset/banner.webp.

    python3 tool/make_banner.py                  # from the project folder
    python3 tool/make_banner.py --html page/     # also keep the page it is drawn from

The banner is a web page: Drawer's icon, name and what it is, beside a slice of its App
page (a category's title bar, a grid of icons and the glass category bar with its lens
lifted) over an abstract wallpaper. Chrome or Edge, headless, takes a picture of it. The
fonts are the ones the app uses: Roboto and Material Icons from the Flutter SDK, and
Cupertino Icons from the pub cache. The icon is drawn by make_icon.py.

Needs Pillow, Flutter (with `flutter pub get` run) and Chrome, Chromium or Edge; set
BROWSER to the browser's path if it is somewhere else.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_icon import TILES, composite, masked  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / ".asset/banner.webp"

# The page's size in CSS pixels. It is drawn at twice that and saved at 1.5 times (1920 x
# 720): sharp on a phone's or a laptop's screen. A PNG of it is over a megabyte, so it is
# saved as WebP, which keeps the gradients smooth in a tenth of that.
WIDTH, HEIGHT = 1280, 480
SCALE = 2
SAVED = 1.5

# Material Icons and Cupertino Icons code points, as Flutter's Icons and CupertinoIcons
# have them.
MATERIAL = {
    "phone": 0xE4A2,
    "public": 0xE4F0,
    "play_circle_outline": 0xE4CE,
    "build_outlined": 0xEF06,
    "settings_outlined": 0xF36E,
    "podcasts": 0xE4D7,
    "photo_camera": 0xE4B6,
    "landscape": 0xE365,
    "music_note": 0xE415,
    "movie": 0xE40D,
    "graphic_eq": 0xE2E3,
    "menu_book": 0xE3DD,
    "headphones": 0xE2FF,
    "category_outlined": 0xEF37,
    "folder": 0xE2A3,
    "lock_outline": 0xE3B1,
}
CUPERTINO = {"search": 0xF4A5, "ellipsis": 0xF46A, "chevron_down": 0xF5D5}

# The open category's apps: a name, an icon and a colour each, the colours of Drawer's own
# icon (the drawer, sorted by colour).
APPS = [
    ("Podcasts", "podcasts"),
    ("Camera", "photo_camera"),
    ("Gallery", "landscape"),
    ("Music", "music_note"),
    ("Videos", "movie"),
    ("Recorder", "graphic_eq"),
    ("Books", "menu_book"),
    ("Radio", "headphones"),
]
APP_COLOURS = [TILES[i] for i in (0, 1, 2, 3, 4, 5, 6, 7)]

BAR = ["phone", "public", "play_circle_outline", "build_outlined", "settings_outlined"]
OPEN = 2  # Media

CHIPS = [
    ("category_outlined", "Auto sorting"),
    ("folder", "Folders"),
    ("lock_outline", "No internet access"),
]


def m(name):
    return f'<i class="m">&#x{MATERIAL[name]:x};</i>'


def c(name):
    return f'<i class="c">&#x{CUPERTINO[name]:x};</i>'


def page():
    apps = "\n".join(
        f'<div class="app"><div class="disc" style="--a:{colour}">{m(icon)}</div><span>{label}</span></div>'
        for (label, icon), colour in zip(APPS, APP_COLOURS)
    )
    bar = "\n".join(
        f'<div class="slot{" open" if i == OPEN else ""}">{m(icon)}</div>' for i, icon in enumerate(BAR)
    )
    chips = "\n".join(f'<span class="chip glass">{m(icon)}{label}</span>' for icon, label in CHIPS)
    return f"""<!doctype html>
<html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Roboto; font-weight: 400; src: url(roboto-regular.ttf); }}
@font-face {{ font-family: Roboto; font-weight: 500; src: url(roboto-medium.ttf); }}
@font-face {{ font-family: Roboto; font-weight: 700; src: url(roboto-bold.ttf); }}
@font-face {{ font-family: MaterialIcons; src: url(materialicons-regular.otf); }}
@font-face {{ font-family: CupertinoIcons; src: url(CupertinoIcons.ttf); }}
html, body {{ margin: 0; background: transparent; }}
* {{ box-sizing: border-box; }}
i {{ font-style: normal; line-height: 1; display: inline-block; }}
.m {{ font-family: MaterialIcons; }}
.c {{ font-family: CupertinoIcons; }}
.banner {{
  position: relative; width: {WIDTH}px; height: {HEIGHT}px; overflow: hidden;
  border-radius: 28px; font-family: Roboto; color: white;
  background:
    radial-gradient(55% 75% at 6% 0%, #1f7a74 0%, transparent 70%),
    radial-gradient(45% 70% at 52% 18%, #4b2b9c 0%, transparent 70%),
    radial-gradient(50% 75% at 96% 105%, #c26a35 0%, transparent 70%),
    radial-gradient(45% 60% at 26% 108%, #8f3a44 0%, transparent 70%),
    linear-gradient(160deg, #10283a 0%, #24145a 50%, #3b1c4c 100%);
}}
/* Out-of-focus lights in the wallpaper, for the glass to blur and bend. */
.orb {{ position: absolute; border-radius: 50%; filter: blur(10px); }}
.glass {{
  background: rgba(255, 255, 255, .11);
  backdrop-filter: blur(18px) saturate(1.3);
  border: 1px solid rgba(255, 255, 255, .20);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, .32), 0 8px 24px rgba(0, 0, 0, .18);
}}

.left {{ position: absolute; left: 76px; top: 92px; width: 560px; }}
.brand {{ display: flex; align-items: center; gap: 26px; }}
.brand img {{ width: 108px; height: 108px; filter: drop-shadow(0 10px 22px rgba(0, 0, 0, .35)); }}
.brand h1 {{ margin: 0; font-size: 100px; font-weight: 700; letter-spacing: -2px; line-height: 1;
  text-shadow: 0 4px 24px rgba(0, 0, 0, .25); }}
.tag {{ margin: 30px 0 0; font-size: 30px; font-weight: 500; line-height: 1.3; }}
.sub {{ margin: 10px 0 0; font-size: 20px; line-height: 1.4; color: rgba(255, 255, 255, .72); }}
.chips {{ display: flex; gap: 12px; margin-top: 30px; }}
.chip {{ display: inline-flex; align-items: center; gap: 8px; height: 42px; padding: 0 18px 0 14px;
  border-radius: 21px; font-size: 17px; font-weight: 500; }}
.chip .m {{ font-size: 21px; opacity: .9; }}

.app-page {{ position: absolute; left: 704px; top: 58px; width: 508px; }}
.title {{ display: flex; align-items: center; height: 60px; }}
.title h2 {{ margin: 0; font-size: 44px; font-weight: 700; letter-spacing: -.5px; }}
.title .chevron {{ font-size: 22px; margin: 8px 0 0 12px; opacity: .7; }}
.title .buttons {{ margin-left: auto; display: flex; gap: 14px; }}
.round {{ width: 58px; height: 58px; border-radius: 50%; display: grid; place-items: center;
  font-size: 26px; }}
.grid {{ display: grid; grid-template-columns: repeat(4, 1fr); row-gap: 14px; margin-top: 22px; }}
.app {{ display: flex; flex-direction: column; align-items: center; gap: 9px; }}
.disc {{ width: 66px; height: 66px; border-radius: 50%; display: grid; place-items: center;
  background: radial-gradient(120% 120% at 30% 20%, color-mix(in srgb, var(--a), white 22%), var(--a) 55%, color-mix(in srgb, var(--a), black 18%));
  box-shadow: 0 6px 16px rgba(0, 0, 0, .28), inset 0 1px 1px rgba(255, 255, 255, .45);
  font-size: 34px; }}
.app span {{ font-size: 16px; color: rgba(255, 255, 255, .95); text-shadow: 0 1px 6px rgba(0, 0, 0, .4); }}

.bar {{ position: relative; margin-top: 26px; height: 64px; border-radius: 32px;
  display: grid; grid-template-columns: repeat(5, 1fr); padding: 0 14px; }}
.slot {{ display: grid; place-items: center; font-size: 29px; color: rgba(255, 255, 255, .95); }}
.slot.open {{ color: #5aa8ff; position: relative; z-index: 2; }}
/* Under the lens: bigger, its edges split into colours. */
.slot.open .m {{ transform: scale(1.4);
  text-shadow: -1.5px 0 rgba(255, 90, 130, .6), 1.5px 0 rgba(90, 220, 255, .65), 0 0 14px rgba(90, 168, 255, .4); }}
/* The pill, lifted off the bar as a lens over the open category. */
.lens {{ position: absolute; z-index: 1; top: -11px; height: 86px; width: 128px; border-radius: 43px;
  left: calc(14px + (100% - 28px) / 5 * {OPEN + 0.5} - 64px);
  /* Clear, as the app's is: it bends what is under it rather than tinting it. */
  background: rgba(255, 255, 255, .035);
  backdrop-filter: blur(.6px) saturate(1.15) brightness(1.06);
  box-shadow: 0 12px 28px rgba(0, 0, 0, .30), 0 2px 6px rgba(0, 0, 0, .16),
    inset 0 1.5px .5px rgba(255, 255, 255, .75), inset 0 -1.5px 1px rgba(255, 255, 255, .35),
    inset 0 0 10px rgba(255, 255, 255, .12); }}
.lens::before {{
  /* Its edge splits the light, as thick glass does. */
  content: ""; position: absolute; inset: 0; border-radius: inherit; padding: 2.5px;
  background: conic-gradient(from 210deg, #ff7a7a, #ffd36b, #8dff9c, #6fe3ff, #8f86ff, #ff86e1, #ff7a7a);
  -webkit-mask: linear-gradient(#000 0 0) content-box, linear-gradient(#000 0 0);
  -webkit-mask-composite: xor; mask-composite: exclude; opacity: .45; filter: blur(.7px); }}
.lens::after {{
  /* Light caught along its top. */
  content: ""; position: absolute; left: 18%; right: 18%; top: 5px; height: 16px; border-radius: 8px;
  background: linear-gradient(rgba(255, 255, 255, .35), rgba(255, 255, 255, 0)); filter: blur(2px); }}
</style></head><body>
<div class="banner">
  <div class="orb" style="left:640px; top:-60px; width:230px; height:230px; background:#7a4fd6; opacity:.55"></div>
  <div class="orb" style="left:930px; top:40px; width:170px; height:170px; background:#d0704f; opacity:.75"></div>
  <div class="orb" style="left:690px; top:250px; width:150px; height:150px; background:#2f9e8c; opacity:.7"></div>
  <div class="orb" style="left:1090px; top:330px; width:200px; height:200px; background:#e0913f; opacity:.5"></div>
  <div class="orb" style="left:850px; top:360px; width:160px; height:160px; background:#9d4fd0; opacity:.6"></div>
  <div class="orb" style="left:-80px; top:330px; width:260px; height:260px; background:#b4544a; opacity:.35"></div>

  <div class="left">
    <div class="brand"><img src="icon.png" alt=""><h1>Drawer</h1></div>
    <p class="tag">Your apps, sorted for you,<br>in Liquid Glass.</p>
    <p class="sub">An app drawer for Android that works with any launcher.</p>
    <div class="chips">{chips}</div>
  </div>

  <div class="app-page">
    <div class="title">
      <h2>Media</h2><span class="chevron">{c("chevron_down")}</span>
      <div class="buttons"><div class="round glass">{c("search")}</div><div class="round glass">{c("ellipsis")}</div></div>
    </div>
    <div class="grid">{apps}</div>
    <div class="bar glass">{bar}<div class="lens"></div></div>
  </div>
</div>
</body></html>
"""


def flutter_fonts():
    flutter = shutil.which("flutter")
    if not flutter:
        sys.exit("Flutter is not on the PATH: its Roboto and Material Icons are needed.")
    fonts = Path(flutter).resolve().parent.parent / "bin/cache/artifacts/material_fonts"
    if not fonts.is_dir():
        sys.exit(f"No {fonts}: run `flutter precache` first.")
    return [fonts / n for n in ("roboto-regular.ttf", "roboto-medium.ttf", "roboto-bold.ttf", "materialicons-regular.otf")]


def cupertino_font():
    lock = (ROOT / "pubspec.lock").read_text()
    version = re.search(r"\n  cupertino_icons:\n(?:    .*\n)*?    version: \"([^\"]+)\"", lock).group(1)
    caches = [os.environ.get("PUB_CACHE"), Path.home() / "AppData/Local/Pub/Cache", Path.home() / ".pub-cache"]
    for cache in caches:
        if cache:
            font = Path(cache) / f"hosted/pub.dev/cupertino_icons-{version}/assets/CupertinoIcons.ttf"
            if font.is_file():
                return font
    sys.exit(f"No cupertino_icons {version} in the pub cache: run `flutter pub get` first.")


def browser():
    if os.environ.get("BROWSER"):
        return os.environ["BROWSER"]
    for name in ("google-chrome", "chromium", "chromium-browser", "chrome", "microsoft-edge", "msedge"):
        if shutil.which(name):
            return shutil.which(name)
    for path in (
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    ):
        if Path(path).is_file():
            return path
    sys.exit("No Chrome, Chromium or Edge found: set BROWSER to one.")


def render(out, keep_html=None):
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        for font in [*flutter_fonts(), cupertino_font()]:
            shutil.copy(font, tmp / font.name)
        masked(composite(432 * 3), "rounded").resize((108 * SCALE, 108 * SCALE), Image.LANCZOS).save(tmp / "icon.png")
        html = tmp / "banner.html"
        html.write_text(page(), encoding="utf-8")
        if keep_html:
            shutil.copytree(tmp, Path(keep_html), dirs_exist_ok=True)
        shot = tmp / "shot.png"
        subprocess.run(
            [
                browser(),
                "--headless=new",
                "--hide-scrollbars",
                "--default-background-color=00000000",
                f"--window-size={WIDTH},{HEIGHT}",
                f"--force-device-scale-factor={SCALE}",
                "--virtual-time-budget=3000",
                f"--user-data-dir={tmp / 'profile'}",
                f"--screenshot={shot}",
                html.as_uri(),
            ],
            check=True,
            capture_output=True,
        )
        image = Image.open(shot).convert("RGBA")
        if image.size != (WIDTH * SCALE, HEIGHT * SCALE):
            sys.exit(f"The browser drew {image.size}, not {(WIDTH * SCALE, HEIGHT * SCALE)}.")
        image = image.resize((round(WIDTH * SAVED), round(HEIGHT * SAVED)), Image.LANCZOS)
        out.parent.mkdir(parents=True, exist_ok=True)
        if out.suffix.lower() == ".webp":
            image.save(out, quality=92, method=6)
        else:
            image.save(out, optimize=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=OUT, help=f"where to save it (default {OUT.relative_to(ROOT)})")
    parser.add_argument("--html", help="also keep the page and its files in this folder")
    args = parser.parse_args()
    render(args.out, args.html)
    print(f"Wrote {args.out} ({args.out.stat().st_size // 1024} KB)")
