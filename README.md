# Drawer

An app drawer that works like Smart Launcher 6's App page, in Flutter, with an iOS-style
Liquid Glass look of its own (`lib/ui/glass.dart`). Android only, with no plugins and no
packages but Flutter's: the native side is a few Kotlin files.

## Layout and flow

- **Title bar:** each category's name, search, and the ⋯ menu. As in Smart Launcher, it sits
  right above the category's icons and moves with them: at the bottom when the category is
  short (with Move icons down on), and pinned to the top, with the icons scrolling under it,
  when it's long. Turn off **Title bar above the app list** in Settings to keep one bar at the
  top of the screen instead. Tap the name for the
  quick menu, a text popup as in Smart Launcher (a glass menu with iOS submenus here): Add (folder, category), Sorting, Category bar,
  Hidden apps and Settings. Long press the name to edit the category.
- **Grid:** the category's apps and folders. Two settings work as in Smart Launcher. **Move
  icons down** (on by default) puts a category that doesn't fill the screen at the bottom,
  near your thumb. **Stack apps from bottom** (off by default) mirrors the grid: the first row
  is at the bottom and the rows fill upward.
- **Category bar:** a glass bar of category icons along the bottom (or the left or right
  side, in ⋯ › Settings › Category bar position). The categories share its length evenly,
  however many there are, so it never scrolls: with many, their icons get smaller. The open
  one sits on a pill. Opening another lifts the pill off the bar as a lens of glass, carries it
  there on a spring (stretched as it sets off, squashed as it brakes) and sets it down; drag
  along the bar to carry it yourself, with a tick at each category, and let go to open the
  one under it.
  **Categories label** puts each name under its icon, cut short when it is long, smaller as
  the bar fills up, and left out when there is no room for it; the bar stays the same size.
  Tap a category to open it, long press it to rename it, change its icon or remove it.
  **⋯ › Add category** adds one. Swipe sideways on the grid to move to the next or previous
  category: the pill slides along under your finger, flat, and each icon takes the accent
  colour as the pill comes under it.
- The drawer is drawn over your wallpaper and opens on the last category you used.
- **Gesture support** (on by default): pull the drawer down to close it. Pull down at the top
  of a category, or on anything that doesn't scroll (the top bar, empty space, the category
  bar). The drawer follows your finger. Let go past about 100 dp, or flick down, and it
  closes. Otherwise it springs back.
- Back leaves it running in the background, so it opens again at once. When it does have to
  start, it shows the app list from last time right away, and refreshes it from Android
  behind the scenes (`apps.json`, beside `drawer.json`).

## Auto sorting

The first time it runs, every app is put into one of six broad categories: Communication,
Internet, Games, Media, Utilities and Settings, and only those that get apps are made, so the
bar starts short. Smart Launcher asks its server where apps go. This app works offline
instead (`lib/categories.dart`):

1. well-known apps, matched by a word of the package name or label (the most specific word
   first, so "YouTube Music" goes to Music, not Media);
2. the category the app declares to Android;
3. generic words ("camera", "bank", "weather", …);
4. Utilities for anything left.

Each app is first given its narrow category (Social, Photography, Music, Finance and so on).
While that one is not in the bar, the app goes to a broader one that is: Social to
Communication; Photography, Music, Entertainment and News & Reading to Media; Shopping to
Internet; Personalization and Wearables to Settings; anything else to Utilities.
**Add category › (a built-in one)** adds a narrow category and offers to move in the apps that
belong there; new apps of that kind go there from then on.

New apps are sorted as they are installed. A category you removed is not brought back.
**⋯ › Reorder apps in categories** sorts everything again, into the categories in the bar.

## Search by index

A strip of letters runs along the grid's edge (⋯ › Settings › Search apps by index, on by default). It
shows only the letters that have apps. Touch it or slide along it, and Drawer shows every app
under that letter, from all categories, with a bubble showing the letter under your finger.
As on a category page, the letter's title bar sits right above its apps. The apps stay on
screen after you lift your finger. Back, ✕, a category or launching an app
returns to the grid. Accented letters are filed under their plain letter (É under E). Anything
else, such as digits or Chinese names, goes under #.

## Sorting within a category (⋯ › Sorting)

By name · By install time (newest first) · By usage (launches from this drawer) · By icon
color · Custom. Icon colors are kept between sessions (`colors.json`), so a category sorted
by color is in order as soon as it opens, rather than shuffling as its icons load. Long press an icon and drag it onto another to take its place. If the drawer
is not in Custom order yet, it asks first, then starts the custom order from what is on
screen.

## Folders

- Long press an app, then **Add to folder** (a new folder or an existing one), or use
  **⋯ › Add folder** and the **+** at the top right of the open folder. The list it opens
  has a 🔍 button to search it, and apps stay ticked while you search.
- Drag an app onto a folder to put it in.
- Tap a folder to open it. It opens next to its icon, as in Smart Launcher: it sits over the
  icon, leans toward whichever edge the icon is near, and grows out of it. **Center folders**
  in Settings opens them in the middle instead. Tap its name to rename it, and drag inside it to reorder.
- Long press a folder to rename it, move it to another category, or remove it (its apps go
  back into the category).

## Importing from Smart Launcher

**⋯ › Settings › Import from Smart Launcher**, then pick a Smart Launcher 6 backup (`.slbk`, made in Smart
Launcher's backup settings). Its categories, folders, icon order and hidden apps replace the
ones here, and its launch counts are added, so By usage starts out useful. The order is taken
exactly as Smart Launcher shows it, and sorting becomes Custom. Apps the backup doesn't mention
are sorted automatically, and only into the backup's categories (Social goes to Communication,
Music to Media, and so on). Apps that are in the backup but not installed keep their place, in
case you install them again.

Apps in a work profile are imported to their places too. Not imported yet: pinned shortcuts,
web apps and archived apps, because Drawer doesn't list those.

`SmartLauncherBackup.kt` reads the database out of the backup, and `lib/smart_launcher.dart`
explains what its tables mean.

## Appearance (Liquid Glass)

The bars, buttons, menus, sheets, dialogs, toasts and folders are Liquid Glass, as on iOS 26:
glass that bends and blurs what is behind it, and turns light or dark with it. Settings are
solid pages with grouped lists, switches, sliders and segmented controls, as iOS's. **⋯ › Settings › Appearance** is laid out like iOS's
Display & Brightness:
- **Appearance:** Light or Dark (with a small picture of each), or **Automatic**, which
  follows the phone. Text, icons, glass and Settings follow it.
- **Liquid Glass:** a slider, as in iOS 27, from clear (more transparent) at the left to
  tinted (more opaque, adding contrast to content and controls) at the right, under a sample
  of real glass over your wallpaper. The middle, where the thumb settles, is the glass as it
  comes. It changes the glass itself (`Appearance.tint`); the Blur slider below it is a
  different thing, and blurs the wallpaper behind the drawer. From the middle toward the
  clear end, the dim behind sheets, popups and folders deepens, up to the 35% black Apple
  advises behind clear glass (50% in dark appearance), so their rows stay readable over a
  busy page.
- **Wallpaper:** Android draws the wallpaper outside Flutter, where the glass can't see it,
  and apps may not read it. So, as Smart Launcher does, Drawer captures it: **Capture** opens
  a screen with nothing on it but the wallpaper (not even the status and navigation bars),
  Android asks to let Drawer capture the screen, and one frame of the bare wallpaper is kept.
  **Choose a picture instead** takes a screenshot of your home screen or your wallpaper image.
  The drawer draws the picture behind the glass. **Blur** shows a blurred copy instead
  (Android blurs a small copy once; the slider blurs it again), and **Dark Appearance Dims
  Wallpaper** darkens it in dark mode. Without a picture the real wallpaper shows, toned down
  for light or dark by Android itself (`MainActivity.kt`), which keeps the colour for the
  next start so the drawer opens looking right before Flutter draws.
- **Text on the wallpaper** (the category title, icon labels, the status bar's icons) is
  white over a dark part of the picture and black over a light one, whatever the appearance,
  as iOS's Home Screen labels. The picture's lightness is measured once, in bands from its top
  to its bottom, and kept (`DrawerStore.darkWallpaper`); the title and icons of a page take
  the colour for the bands behind them (`WallpaperRegion`), the status bar's icons for the
  top one, so a wallpaper that is light at the top and dark at the bottom reads at both ends.
  Text on glass, and everything when there is no picture, follows the appearance.
- **Ask when the wallpaper changes** (on by default): Android gives each wallpaper an id, kept
  with the picture. When the drawer starts or comes back and the wallpaper is a different
  one, it asks, once for each new wallpaper, whether to capture it, as Smart Launcher does.
  **Don't ask again** turns this off.
- **Glass quality:** Best bends the wallpaper at the edges of the glass, as a lens. Balanced
  does not. Fast also leaves what is behind menus, sheets and folders unblurred, for slower
  phones.

`WallpaperCapture.kt` captures the wallpaper (the capture runs in a foreground service, as
Android 14 requires), and `WallpaperPicture.kt` keeps the picture (as big as the screen) and
its blurred copy.

## Icon packs

**⋯ › Settings › Icon pack** lists the installed icon packs. It reads them the way Smart
Launcher does (`IconPacks.kt`):
- **Standard (ADW-style) packs**, the kind most Play Store packs are: their `appfilter.xml`
  maps apps to the pack's icons. Apps the pack doesn't cover are drawn on its background
  image, shrunk, masked and overlaid, when the pack has those images.
- **Generator packs** such as Icon Pack Studio, which style each app's own icon: Drawer sends
  the icon to the pack's content provider and reads back the styled one, using Smart
  Launcher's protocol.

If a pack can't give an icon, the app's own is used. Work-profile apps keep their badge.

## Moving between categories

Drag an icon or folder onto a category in the bar, or long press it and choose
**Move to category**.

## Work profile

Apps in other profiles of your Android user, such as a work profile (Island makes one), are
listed with the rest. They carry Android's work badge, and they are sorted, put in folders,
hidden and searched like any other app. When work apps are paused, their icons turn grey,
and opening one asks you to turn work apps on. Their keys end in `@<user id>`, such as
`com.tencent.mm/com.tencent.mm.ui.LauncherUI@10`. Smart Launcher's backups use the same ids.
A private space (Android 15) is not listed: Android shows it only to the default launcher.

## Other

- Long press an app for a small popup next to it, as in Smart Launcher. The header has its name,
  package and version (each on its own line), with an App info button. Below are Add to folder, Move to category and
  Hide, then Uninstall, set apart. The popup opens while your finger is still down: lift it and
  the popup stays, move it and the popup closes so you can drag the icon. Folders have the same
  kind of popup (Rename, Move to category, Remove folder). **⋯ › Hidden apps** shows hidden
  apps again.
- **The ⋯ menu** is compact, so it all sits near the bottom of the screen. It has **Add
  folder** and **Add category** at the top, sorting capsules, then Edit categories, Reorder,
  Hidden apps and **Settings**. Settings is a set of pages as in iOS's Settings app: Appearance,
  Icon pack, the layout options (columns, category bar position, Stack apps from bottom, Move
  icons down, Title bar above the app list, Icon labels, Categories label, Center folders),
  Search apps by index, Gesture support, and Import from Smart Launcher.

## Code

| File | What it does |
| --- | --- |
| `android/.../MainActivity.kt` | The bridge to Dart: method and event channels, the backup file picker |
| `android/.../Apps.kt` | Lists apps in every profile, renders icons (cached on disk, with each icon's main color), launches apps, reports installs, removals and paused profiles |
| `lib/native.dart` | The platform channel, and the in-memory icon cache |
| `lib/categories.dart` | Built-in categories, category icons, and the auto sorter |
| `android/.../SmartLauncherBackup.kt` | Reads a Smart Launcher backup's App page database |
| `lib/smart_launcher.dart` | Applies a Smart Launcher backup: categories, folders, order, hidden apps |
| `lib/store.dart` | All state: categories, folders, sort modes, custom order, hidden apps. Saved to one JSON file |
| `lib/ui/drawer_page.dart` | The App page: top bar, category pager, category bar, search |
| `lib/ui/tiles.dart` | Icons, folder icons, draggable tiles, the grid |
| `lib/ui/folder_view.dart` | An open folder |
| `lib/appearance.dart` | The appearance settings, the app's themes, and the colours of text and of what is on glass |
| `lib/ui/glass.dart`, `shaders/glass.frag` | The Liquid Glass: over the wallpaper's picture (a shader), and over anything else (a blur) |
| `lib/ui/popup.dart` | The long press popup next to an icon, and the glass of menus and folders |
| `lib/ui/sheets.dart` | Menus, sheets, dialogs, toasts, pickers and the quick menu |
| `lib/ui/settings_page.dart` | Settings, Appearance, Icon pack and Edit categories pages |
| `android/.../WallpaperCapture.kt` | Captures the wallpaper: a bare screen, then one frame of it |
| `android/.../WallpaperPicture.kt` | Keeps the picture of the wallpaper and blurs a copy |

## Icon

`python3 tool/make_icon.py` draws the launcher icon with Pillow and writes it into
`android/app/src/main/res`. The icon is a 3×3 grid of rounded app tiles in rainbow order (the
drawer, sorted by color) on a dark indigo gradient. It's an adaptive icon, so the launcher picks
its shape, and it has a monochrome layer for themed icons. Add `--preview sheet.png` to see it in
several launcher shapes and sizes. Colors and sizes are at the top of the script.

## Build (on this phone, in Termux)

```
./build.sh            # release APK, copied to /sdcard/Download/Drawer.apk
./build.sh --test     # run the tests first
./build.sh --install  # open Android's installer afterwards
```

It uses the toolchain that `~/build.sh` sets up (`~/build.sh --setup`).

## Rendering: keeping the glass fast and see-through

Each of these was measured (see below); undoing one brings its cost back.

- **Flutter draws in a transparent SurfaceView** (`getRenderMode()` in `MainActivity.kt`).
  With a transparent background Flutter would use a TextureView, which Android draws into the
  window again on every frame.
- **The App page's glass draws a picture, and reads nothing back** (`lib/ui/glass.dart`,
  `shaders/glass.frag`). Behind that glass there is only the wallpaper's picture, so a blurred
  copy of it is made once, and each glass surface (title bar buttons, index strip, category
  bar, search field) draws its part of the copy through a shader: bent near the edge as a lens
  bends it, under the glass's tint and a rim of light. Reading the screen back instead
  (Flutter's `BackdropFilter`) ends the GPU's render pass for every
  surface and saves and reloads the whole screen. A frame of the App page is one render pass.
- **Glass over anything else blurs what is behind it** (a popup or folder over the icons, the
  sample in Settings): one `BackdropFilter`, for the one such surface there is at a time.
- **See-through glass is light or dark as the wallpaper behind it** (`Palette.onGlass`,
  `OnGlass`), with its text, whatever the appearance, as iOS's glass; tinted glass follows the
  appearance.
- **Never fade glass that blurs what is behind it with a layer** (`Opacity`,
  `FadeTransition`, `AnimatedOpacity`): in a fading layer it sees only what is in the layer, so
  it goes flat grey and pops back when the fade ends. Fade it with `GlassAppear` (`growGlass`
  in `popup.dart`), which fades the glass itself.
- **Without a picture of the wallpaper, glass is its tint and rim alone**: the real wallpaper
  is drawn by Android behind Flutter's surface, where nothing in Flutter can blur or bend it,
  and shows through the glass as it is.

The lens in `shaders/glass.frag` is adapted from [backdrop](https://github.com/Kyant0/backdrop)
by Kyant (Apache License 2.0).

## Measuring performance (on a computer, with a phone or emulator over adb)

```
flutter drive --profile --no-dds --driver=test_driver/perf_driver.dart \
  --target=integration_test/perf_test.dart
dart run tool/perf_report.dart [folder of an earlier run]
```

The test swipes between categories, opens the quick menu, pulls the drawer down part way and
opens an icon's popup, first over the real wallpaper and then over a picture of one. The
report gives each one's frame build and raster times, janky frames, how long a frame's drawing
took to encode, and how many render passes and layers each frame took. Copy `build/*.timeline*.json` somewhere to compare a later
run with it. Add `--dart-define=PERF_GLASS=balanced` (or `best`, `fast`) to time that glass
quality instead of the one in Settings. On a phone's GPU each render pass reads and writes
the whole screen, so fewer passes is what makes glass cheaper there; an emulator's desktop GPU
shows the passes but not their cost, and its raster time is mostly the wait for the emulator's
display, which changes from run to run: compare passes, layers and encode time.
