---
name: readme-pictures
description: "When and how to retake the README's pictures of Drawer (the screenshots in .asset/ and the banner), check them before keeping them, and add a new one. Use after any change to what the app looks like on a screen the pictures show, at each release (the Settings picture shows the version), and when asked to retake, add or fix a screenshot or the banner."
---

# The README's pictures

Every picture in the README is made by code, on the emulator, from the real app: none is taken by hand, and none is edited afterwards. So a picture is never fixed in an image editor: the app or the scene is changed, and the picture taken again.

| Picture | Made by | Shows |
| --- | --- | --- |
| `.asset/banner.webp` | `tool/make_banner.py` with `tool/banner.dart` | the name, what Drawer is, and a slice of the App page (Media) |
| `.asset/banner-vertical.png` | `tool/make_banner.py --vertical`, the same page laid out tall | the same, as tall as a phone's screen, for an app store; not shown in the README |
| `.asset/screenshot-lens.png` | `tool/make_screenshots.py` with `tool/screenshots.dart`, scene `lens` | the bar's lens dragged from Media to Utilities |
| `.asset/screenshot-folder.png` | scene `folder` | the Google folder open in Utilities |
| `.asset/screenshot-popup.png` | scene `popup` | the long-press popup of Notes |
| `.asset/screenshot-search.png` | scene `search` | search with "ma" typed, and the keyboard |
| `.asset/screenshot-index.png` | scene `index` | the bar at the right, the strip pulled out of it, held on C |
| `.asset/screenshot-menu.png` | scene `menu` | the ⋯ menu |
| `.asset/screenshot-settings-full.png` | scene `settings` | Settings, top to bottom, with the version on its last line |
| `.asset/screenshot-appearance-full.png` | scene `appearance` | Appearance, top to bottom |

The README's "Run from source › Build" part says what each script does and needs (Pillow, Flutter, adb, a running emulator of 1080 × 2400 at 420 dpi). Each installs an app of its own beside Drawer and removes it again, and puts back what it changes on the emulator.

## When

- **A change to what a picture shows**: a screen's layout, the glass, the bar, the icons, a row in Settings or Appearance, a piece of text on one of these screens, a colour. Retake the pictures of the screens the change is on, in the same piece of work as the change.
- **A release**: the Settings picture's last line is the version (`Drawer 1.1.0 (3)`): that of the Drawer installed on the device (`dev.ender.drawer`), not of the scene app. Retake `settings` once the new version is installed there (the `release` skill says where in its steps).
- **A change to the scenes or the scripts**: retake all, to see that the others come out as before.
- **Orion Store's listing** has copies of the screenshots and the tall banner, by their URLs on `main`: a new picture, or one the listing should show in another order, is a listing update (the `orion-store` skill). A picture retaken under the same name needs none.
- **The two banners go together**: what one says or shows, the other does (`tool/banner.dart` draws both), so a change to one is a change to both.

A change that no picture shows (a fix in a gesture, a test, a setting on no pictured screen) needs none.

## How

Into a scratch folder first, never straight into `.asset/`:

```bash
python3 tool/make_screenshots.py --out <scratch folder>                    # all
python3 tool/make_screenshots.py --out <scratch folder> --only settings    # some
python3 tool/make_banner.py --out <scratch folder>/banner.webp
python3 tool/make_banner.py --vertical --out <scratch folder>/banner-vertical.png
python3 .claude/skills/readme-pictures/scripts/compare.py <scratch folder>
```

`--only` still plays every scene (they follow on from each other) and saves only those named. The scene app is built each time, which takes a minute or two.

`compare.py` says of each picture whether it is the same as the README's, differs by noise (the GPU's rounding: a step or two in a few pixels, from run to run), or changed, and where. Keep the old picture when it is the same or noise: a commit of pictures that look alike is no use. With `--copy`, it copies only the changed and new ones into `.asset/`, once you have looked at them.

The builds leave `lib/l10n/app_localizations*.dart` marked as changed by line endings: `git checkout -- lib/l10n/app_localizations*.dart`.

## Look at every picture before keeping it

Read each changed picture, the whole of it. A picture goes into a public repository, and stays in its history.

- **The right scene**: what the README's alt text says is in it is there, and nothing was mid-way (a sheet half open, a toast).
- **The status bar**: 9:41, Wi-Fi, a full battery, and nothing else. An icon there means demo mode did not hold.
- **The long pages** (Settings, Appearance) are joined from several pictures: look at them where they are joined (every 960 rows of the screen's 2400, scaled to the picture's 720 wide), for a row cut or shown twice.
- **Nothing private**: no clipboard text in the keyboard's suggestion bar, no notification, no file name, path, account, or app of the user's that is not among those the script installs. The emulator shares the computer's clipboard, and the keyboard shows what was last copied: this is how a path from the computer once got into a picture, before it was looked at.

When something is wrong, fix the scene or the app and take it again. Say in the report what was looked at.

## Alt texts and the README

Each picture's `alt` in README.md says what is in it, in words, for someone who cannot see it: the scene, the apps by name, what is open. Change it with the picture when what is in the picture changes (another app in a list, a new row in Settings). The long pages' alt texts list their sections and rows.

## Adding a picture

1. **A scene** in `tool/screenshots.dart`, a method of `_Scenes`, called from `play()` in the order it should be taken. It starts from the page as the scene before it left it (the App page on Utilities, nothing open), and leaves it so for the next.
   - Find what to touch in the widget tree (`_find`, `_text`, `_icon`, `_rect`), touch it with `_tap` or a `_Finger`, and wait with `_still` for what moves to rest.
   - `_shot('<scene>')` tells the script to take the picture, and holds still while it does.
   - Text is typed with `_say('type <text>')`, which the script types on the device's own keyboard (`adb shell input text`), and then waits until the field has it. Text put into the field by the app instead leaves the keyboard showing the clipboard, not its suggestions for the word.
   - A page longer than the screen is told piece by piece: see `_whole`.
2. **The file** it is saved as, in `SCENES` in `tool/make_screenshots.py`, in the order the scenes are played.
3. **The README**: the picture in one of the Screenshots tables, with its heading and alt text, and the scene named in the paragraph on how the screenshots are taken. A row of the table holds three pictures at most.
4. Take all of them (not `--only`), and compare: the pictures that were there must come out the same, which shows the new scene leaves the page as the others expect it.

What a scene needs set up (apps hidden, the folder, the letter the strip is held on, what is searched for) is in constants at the top of `tool/screenshots.dart`, and the apps the pictures show are installed by `tool/make_screenshots.py` at fixed versions (`APPS`).
