# Changelog

What changed in each version of Drawer. A version's number is the one in `pubspec.yaml`, which **⋯ › Settings › About** shows. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the version numbers follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed

- The quick menu, the ⋯ menu, an app's long-press menu, dialogs and folders open and close more smoothly when Drawer has a picture of your wallpaper behind its glass. They no longer stutter as they finish opening and as they start closing.

## [1.2.1] - 2026-12-08

### Fixed

- A long list of icons scrolls on under Android's navigation bar (its three buttons, or the gesture line), to the bottom of the screen. Before, the icons were cut off at the top of that bar, and the wallpaper under it stayed empty. At the end of the list, the last row still rests above it.
- Icon names and a category's title are white or black as the wallpaper behind them needs, not also as the strip under the bars below them does. With a picture that's dark but light along its bottom edge, a short category's names could turn black on the dark part.

## [1.2.0] - 2026-12-06

### Added

- A newly installed app has a dot at the top right of its icon, and so does its category in the bar, so you can see where Drawer sorted it. A folder holding it has the dot too. The dots go once you've had the category on screen and then opened another one or left Drawer. An app that's only updated gets no dot.
- Web apps your browser installs as apps are sorted into Internet, unless their name says where they belong, and their popup shows the site they open and **Web app**, instead of a made-up package name and version.
- Podcast and video apps that declare no category to Android, such as AntennaPod and NewPipe, are sorted into Media rather than Utilities, and podcast apps into Music if you have that category. Drawer knows a few of them by name, and otherwise by their offering their playback to Android's media controls. Apps it has already sorted stay where they are; **⋯ › Reorder apps** sorts them again.
- Archived apps (Android 15 and later) show **Archived** in their popup, and tapping one opens its App info, where Android offers to restore it. Before, tapping one did nothing: Android lets only the default launcher restore an app from its icon.

### Changed

- **Glass folders** is off when you first install Drawer, and its description now warns of its high performance impact ⚠️. If you've used Drawer before, your setting stays as it was.
- When Drawer starts after Android has closed it, iOS's loading spinner turns in the middle of the screen until your apps fade in, instead of the bare wallpaper. A start that's quick enough shows no spinner at all.

### Fixed

- When Drawer opens after it has been updated, or after any slow start, your apps fade and rise into place, instead of appearing all at once.
- Holding a letter on the index strip while another finger swipes its apps sideways no longer flips to the category and back: the letter is the holding finger's until it lets go.
- A page sliding in or out (Settings, Appearance, Icon pack, Edit categories) is rounded as much as your screen's corners are, instead of iPhone-round, which cut its corners off at the screen's own as it slid.

## [1.1.1] - 2026-12-06

### Fixed

- Going back from Settings or Edit categories to your apps, the bar's glass no longer goes missing over its right end, with its icons sitting off it, and the index strip's glass no longer disappears, until everything snaps into place at the end. The glass now slides back in with the page. Glass that moves with what's under it (in a swipe between categories, a scroll through glass folders, a pull down) keeps in step with it too, where it trailed a frame behind since 1.1.0.

## [1.1.0] - 2026-12-05

### Added

- The index strip files Chinese and Japanese names too, after A to Z: kana by its row (あ か さ…), Chinese by its first zhuyin symbol in Traditional Chinese in Taiwan, and by its first pinyin letter otherwise. In Japanese, names that begin with a kanji are under 他. They used to all be under #.
- Drawer in Traditional Chinese, Simplified Chinese, Japanese, German, French and Spanish. It follows your phone's language, and on Android 13 and later you can choose a language for Drawer alone in **Settings › Apps › Drawer › Language**. When the language changes, the apps' names change with it.
- Hold an icon you're dragging over a category in the bar for a moment to open that category, then drop the icon where you want it on its page. Dropped on the category straight away, it still just moves there.
- Drag an app out of an open folder to take it out. The folder closes as the app leaves it, and you drop the app on the page, on a category in the bar, or on another folder.
- In Custom order, icons make room for the one you're dragging: hold it over another icon for a moment, and the others slide apart to show where it will go. Let go anywhere on the page and it goes there. This works in an open folder too.
- Moving icons is animated, on springs. A picked-up icon grows, and its place shows a faint copy of it. Let go, it flies into its place, or shrinks into the folder or category that took it, or flies back if nothing did. When the order changes, the other icons slide to their new places, and the title above them follows when a row comes or goes. With **Remove animations** on in Android's settings, everything is in place at once.

### Changed

- Leave Drawer (Home, another app, the screen turned off) and it's on your apps when you come back: an open folder, Settings, the ⋯ menu, a popup, search or a letter's apps are closed. The category you were on stays. A screen Drawer opened for you (a file picker, the wallpaper capture, Share or Translate on selected text) keeps what you were in for when you're back, and so does a crash report or an offer of a wallpaper picture that you haven't answered yet.
- The glass takes less work: the bar, the index strip, the title bars' buttons and the folders share their copies of the screen, so swiping between categories is smoother. On a Galaxy S24 Ultra a swipe runs at about 105 frames a second, from 55 to 88.
- In a folder's long-press menu, **Remove folder (keep apps)** is now just **Remove folder**.
- An icon dropped on another in Custom order takes that icon's place, wherever it came from. An app dragged out of a folder onto an icon used to go after it.
- An icon dragged in Custom order no longer lights up what it's over: the gap the others make shows where it will go. A folder still lights up for an app.

### Fixed

- In Settings, the line under a row that opens a page (Appearance, the Backup rows, GitHub repository) starts after the row's icon, as it does under the other rows.
- In Settings, the title of **Category bar position** is the same size and weight as the titles around it, and lines up with them.
- Material You's description says "colors", spelled as in the rest of the app.
- The big buttons at the top of the ⋯ menu keep their label on one line, a little smaller where it's long, instead of wrapping out of the button.

## [1.0.0] - 2026-12-04

The first version. It needs Android 8.0 or later. [Releases](https://github.com/EnderDragonEP/Drawer/releases) has an APK for each kind of phone (64-bit ARM, 32-bit ARM and x86_64), and a universal one for any of them.

### Added

- **Automatic categories**: the first time Drawer runs, it sorts your apps offline into six broad categories: Communication, Internet, Games, Media, Utilities and Settings. New apps are sorted as they're installed. You can add narrower built-in categories, such as Social, Photography, Music or Finance, and Drawer offers to move their apps in.
- **Category bar**: along the bottom, or at the left or right side. It holds every category without scrolling, and it floats over the icons.
  - The open category sits on a pill. When you open another one, the pill lifts off as a lens of Liquid Glass.
  - Drag the lens along the bar to flip through the categories, or swipe sideways on the icons.
  - **Categories label** shows each name under its icon.
- **Search by index**: a strip of letters that shows every app under a letter, from all categories. With the bar at a side, you pull the strip out of the bar.
- **Search**: the field sits right above the keyboard, and the results sit right above the field.
- **Move icons down** (on by default) keeps the icons out of the top fifth of the screen, within reach of your thumb. Also **Stack apps from bottom**, **Columns** (3 to 7) and **Icon labels**.
- **Sorting** for each category: by name, install time, usage, icon color, or a custom order that you drag into place.
- **Folders**: Liquid Glass folder icons that open right next to themselves.
- **An app's popup**, on a long press: its name, package and version, then App info, Add to folder, Move to category, Hide and Uninstall. Hidden apps are listed under **⋯ › Hidden apps**.
- **Liquid Glass** bars, buttons, menus, sheets, dialogs and folders, from [liquid_glass_widgets](https://pub.dev/packages/liquid_glass_widgets).
  - The glass blurs and bends a picture of your wallpaper, made with **Capture** or **Choose a picture**.
  - Drawer asks for that picture the first time it opens, and again when your wallpaper changes.
- **Appearance**:
  - Light, Dark or Automatic, and Material You (on by default).
  - A Liquid Glass slider from clear to tinted, as in iOS 27.
  - Blur, Dark Appearance Dims Wallpaper, Glass quality (Best, Balanced or Fast) and Glass folders.
  - Text on the wallpaper is white or black, to suit the part of the wallpaper behind it.
- **Icon packs**: standard (ADW-style) packs, and generator packs such as Icon Pack Studio. A preview shows some of your apps in the pack you've chosen.
- **Import from Smart Launcher**: categories, folders, icon order, hidden apps and launch counts, from a Smart Launcher 6 backup (`.slbk`).
- **Backups**: export everything you've set up to a file, and import it again.
- **Work profile**: work apps are listed with the rest, with their badge.
- **Gesture support** (on by default) lets you pull the drawer down to close it. **Hide from Recents** (on by default) keeps it off the Recents screen once you leave it.
- **About**, in Settings, with the version and the notices for the open-source components.
- If Drawer crashes, it shows you the report at the next start, so you can copy it.
- None of the app's text is in its code, so it's ready to be translated. It's in English only so far.

[Unreleased]: https://github.com/EnderDragonEP/Drawer/compare/v1.2.1...HEAD
[1.2.1]: https://github.com/EnderDragonEP/Drawer/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/EnderDragonEP/Drawer/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/EnderDragonEP/Drawer/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/EnderDragonEP/Drawer/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/EnderDragonEP/Drawer/releases/tag/v1.0.0
