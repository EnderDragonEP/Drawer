---
name: check-on-emulator
description: "How to try a change to Drawer on an Android emulator: install a build beside the Drawer that is there, drive it with adb, take screenshots, record a gesture frame by frame, and put the emulator back. Use when a change has to be seen to be believed: glass, animation, a gesture, leaving and coming back, the status bar, another language, or when asked to check, try, screenshot or record something in the running app."
---

# Checking a change on the emulator

The tests have no GPU and no Android. Glass, what a gesture looks like, and what Android does around the app (its snapshot, Home, the screen turning off, a file picker) only show on a device. This is how to look, without disturbing what the user has on the emulator.

All of it works on a phone too, but a phone holds the user's real setup: use one only when they name it.

## The device

```bash
adb devices                              # one emulator, running; else ask the user to start one
adb shell getprop ro.product.cpu.abi     # x86_64 -> android-x64, arm64-v8a -> android-arm64
```

`adb` is in the Android SDK's `platform-tools` (`$ANDROID_HOME`, or `%LOCALAPPDATA%\Android\Sdk` on Windows) when it is not on the PATH.

In Git Bash, a path that starts with a slash is rewritten into a Windows path before adb sees it. Set `MSYS_NO_PATHCONV=1` for any command with `/sdcard/…` or the like in it.

## Install beside Drawer, not over it

A Drawer is usually on the emulator already, set up, and signed with whatever key built it. A build signed with another key will not install over it (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`), and uninstalling it wipes what the user set up. So build the change as an app of its own:

```bash
flutter build apk --release --target-platform android-x64 -P idSuffix=.try
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n dev.ender.drawer.try/dev.ender.drawer.MainActivity
```

- `idSuffix` gives it the id `dev.ender.drawer.try` (`android/app/build.gradle.kts`). The activity keeps its name.
- A release build, always, to judge how something looks or moves: a debug build is several times slower.
- It starts as a first start does: no categories of the user's, no picture of the wallpaper, and the offer of one on screen ("Not now" is the top button).
- When done: `adb uninstall dev.ender.drawer.try`.

The build leaves `lib/l10n/app_localizations*.dart` marked as changed by line endings: `git checkout -- lib/l10n/app_localizations*.dart`.

## Look

```bash
adb exec-out screencap -p > shot.png
```

Read the picture, scaled down if it is big. Coordinates for the next step are in the device's own pixels, so measure on the unscaled one (or multiply back).

## Touch

```bash
adb shell input tap 918 1788
adb shell input swipe 540 1900 540 700 400      # from, to, milliseconds
adb shell input swipe 180 1431 180 1431 900     # the same point: a long press
adb shell input text gmail
adb shell input keyevent KEYCODE_HOME           # or KEYCODE_BACK, KEYCODE_SLEEP, KEYCODE_WAKEUP
adb shell wm dismiss-keyguard                   # after WAKEUP
```

`input text` types on the device's keyboard, as a user does, and the keyboard shows its suggestions for the word. Text put into a field any other way leaves the keyboard showing what was last copied, which on the emulator is the computer's clipboard: keep that out of any picture that is kept.

Take a screenshot after each step that changes the screen, and look at it before the next: a tap that missed, or a dialog that was not expected, makes everything after it mean something else. Wait a second or so after a tap that opens something.

`input` cannot hold a finger still and then move it, or keep one down while something else happens. For that, play the gesture from inside the app: `tool/screenshots.dart` is Drawer with a finger of its own (`_Finger`, pointer events put in where Flutter takes them from Android), built with its own `idSuffix` and told what to do in Dart. Copy its way of finding widgets and touching them.

## Record a change frame by frame

For anything that happens too fast to catch with a screenshot: what is on screen in the first frames after coming back, whether an animation jumps.

```bash
python3 .claude/skills/check-on-emulator/scripts/frames.py sheet.png --do "input keyevent KEYCODE_HOME"
python3 .claude/skills/check-on-emulator/scripts/frames.py sheet.png --count 18 \
  --do "am start -n dev.ender.drawer.try/dev.ender.drawer.MainActivity"
```

It records the screen, runs `--do` on the device a second in, and writes the frames from just before it as one sheet, left to right and top to bottom. The recorder keeps a frame only when the screen changes, so a still screen gives none, and the frames are not evenly spaced. Needs Pillow and ffmpeg.

## What Android does around the app

- **Leaving and coming back.** Home, another app (`am start` of one), and the screen off and on are three different ways out, and Drawer hears of them differently (`onUserLeaveHint`, `onStop`). Try each that the change could touch.
- **Both ways of navigating.** The Home gesture and the Home button go through different code in Android.

  ```bash
  adb shell settings get secure navigation_mode      # 0: three buttons, 2: gestures
  adb shell cmd overlay enable com.android.internal.systemui.navbar.threebutton
  adb shell cmd overlay enable com.android.internal.systemui.navbar.gestural
  ```

  The screen's layout moves with it (the buttons take room at the bottom): take a new screenshot before tapping by coordinates.
- **Another language**, for Drawer alone (Android 13 and later):

  ```bash
  adb shell cmd locale set-app-locales dev.ender.drawer.try --locales ja
  adb shell 'cmd locale set-app-locales dev.ender.drawer.try --locales ""'    # back to the phone's
  adb shell cmd locale get-app-locales dev.ender.drawer.try
  ```

- **Dark and light**: `adb shell cmd uimode night yes` (or `no`). Read what it was first, with `adb shell cmd uimode night`.
- **A clean status bar** for a picture to keep: `tool/make_screenshots.py` shows how (Android's demo mode), and puts it back. Pictures for the README are taken with that script, not by hand: see the `readme-pictures` skill.

## How fast it is

Looking tells whether something stutters badly, not how fast it is: the emulator draws with the computer's GPU, which is nothing like a phone's. For numbers, run the performance test (README, "Measuring performance on a phone"), and on an emulator compare render passes and layers per frame between two runs, not milliseconds, which vary by half between runs of the same code. Always with `--keep-app-running`.

## Leave it as you found it

Before saying the work is done:

- The trial app is uninstalled.
- Navigation, dark mode, language and anything else changed are back as they were. Read a setting before changing it, so that there is something to go back to.
- Nothing is left in `/sdcard/`.
- Tell the user what is different on the emulator if anything has to be: an app installed that stays, the Drawer that was there replaced.

## In the report

Say what was done on the device and what was seen, in words: "Home with Settings open, back: the apps from the first frame". A check that was not run is said to be not run.
