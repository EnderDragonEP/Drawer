# Drawer

An app drawer that works like Smart Launcher 6's App page, in Flutter, with an iOS-style
Liquid Glass look, drawn by [liquid_glass_widgets](https://pub.dev/packages/liquid_glass_widgets)
(`lib/ui/glass.dart` sets it up). Android only, with no plugins: the native side is a few
Kotlin files, and the one package is pure Dart and shaders.

## Layout and flow

- **Title bar:** each category's name, search, and the ⋯ menu. As in Smart Launcher, it sits
  right above the category's icons and moves with them: at the bottom when the category is
  short (with Move icons down on), and pinned to the top, with the icons scrolling under it,
  when it's long. Tap the name for the quick menu, a text popup as in Smart Launcher (a glass
  menu with iOS submenus here): Add (folder, category), Sorting, Category bar, Hidden apps and
  Settings. Long press the name to edit the category.
- **Search:** the 🔍 button in the title bar. The search field is at the bottom of the screen,
  right above the keyboard, and what it finds is right above the field, so both are within
  reach of your thumb. The best match comes first (in the bottom row with Stack apps from
  bottom, as in a category), and the keyboard's search key opens it. ✕ beside the field, or
  Back, leaves the search.
- **Grid:** the category's apps and folders. Two settings work as in Smart Launcher. **Move
  icons down** (on by default) keeps the icons within reach of your thumb: the top fifth of
  the screen, which it does not reach, is left free.
  - A category that fits below that sits at the bottom, its title right above its icons.
  - A taller one starts a fifth of the way down, with its last rows off the bottom. Scroll,
    and the title and the icons go up into that fifth together; once the title is at the
    top it stays there, and the icons go on under it. Back at the top of the list, it is a
    fifth of the way down again.
  - Turned off, a short category is at the top of the page, and a long one starts there.

  This is how Smart Launcher 6.6 does it, read from its app (its `DrawerPanel` gives the
  grid a fifth of the screen's height, less the system bars, as padding above, to scroll
  into, on an upright screen taller than 500 dp) and watched on a phone, with the setting on
  and off. One thing is not as there: Smart Launcher puts a short category at the bottom
  whether the setting is on or off, and Drawer only with it on. On a screen that lies on its
  side, or is not taller than 500 dp, and with Stack apps from bottom, nothing is kept
  free: a short category is at the bottom, and a long one fills the page (`_Lowered` in
  `lib/ui/drawer_page.dart`).
  **Stack apps from bottom** (off by default) mirrors the grid: the first row is at the
  bottom and the rows fill upward.
- **Category bar:** a glass bar of category icons along the bottom (or the left or right
  side, in ⋯ › Settings › Category bar position). The categories share its length, however
  many there are, so it never scrolls: their slots get narrower and their icons smaller. The
  open one sits on a pill. Opening another lifts the pill off the bar as a lens of glass,
  which bends what is under it, and carries it there; drag along the bar to carry it
  yourself: each category opens at once as the lens comes over it, without letting go, as
  the letters of the index strip do.
  **Categories label** puts each name under its icon, cut short when it is long, smaller as
  the bar fills up, and left out when there is no room for it.
  Tap a category to open it, long press it to rename it, change its icon or remove it.
  **⋯ › Add category** adds one. Swipe sideways on the grid to move to the next or previous
  category: the pill goes over to it once the swipe is past half way.
  At a side, the lens comes under your finger as soon as it is on the bar and follows it
  along the bar. A finger that only comes down and lets go opens the category it is on as
  it lets go; so does one pulled toward the icons (for the index strip), which opens none on
  its way. That bar is the app's own, with the package's lens as an element of its own in it
  (see [Which widget draws what](#which-widget-draws-what)).
  The package's bar along the bottom tells only where a drag ends, so there the app follows
  the finger itself, beside the bar (`_CategoryBarState` in `lib/ui/drawer_page.dart`), and
  keeps telling the bar the category that was open until the lens is let go of: told of
  another, the bar would put its lens there, away from the finger.
  **The bar at a side moves as the one along the bottom does.** That one's motion is the
  package's, which keeps it in its own bar, so the side bar does the same itself, to the
  package's measures (which are iOS's), in `lib/ui/side_bar.dart`:
  - The bar is 4% bigger under a finger, and springs back with one swing when let go of. It
    leans a little after a finger that drags along it, and more after one that goes past
    its end.
  - The lifted lens is bigger than the pill by 11 dp along the bar and 8 dp to each side
    (10.5 with Balanced or Fast), so it stands out past the bar's edges; along the bar it
    stops at the bar's end. The icon under it is 16% bigger.
  - The lens stretches as it sets off, is squeezed as it lands, and gives as a finger speeds
    it up or slows it down: the package's own springs for this (`IndicatorJellyBuilder`).
    The package does not hand that widget out with the rest, so it is imported from its own
    file, `package:liquid_glass_widgets/utils/indicator_jelly.dart`: the one place the app
    reaches past the package's front door. An update of the package that moves it shows as
    a build error there. Its jelly is for a bar that lies flat, so the side bar turns it a
    quarter.
  - With Best, the lens pulls what is around it into its rim, in the colours of a prism (the
    package's `IndicatorLensOptics`). Pulled out as the index strip it loses the colours.
  - The pill lifts off as the lens whenever it has somewhere to go along the bar, with or
    without a finger on it: let go of over another category, after a swipe between pages,
    or when a category is opened from a menu. It comes down as the pill once it is there.
  - When another category is opened while a finger is on the bar, and not by that finger
    (a swipe between pages with another finger), the lens stays under the finger for as
    long as it is down, and springs to the open category when it lets go, which then opens
    nothing. A finger that goes on to another category opens that one. This is what the
    bottom bar does, as recorded with two fingers on both.
  - A faint light follows the finger on the bar, kept to its strip of glass: the package's
    `GlassGlow`, with the figures its tab bar gives it when left to its own (a light 1.6
    times the bar's width across, softened by 16, white at 12% on dark glass and 15% on
    light). It goes out while the lens is pulled out as the index strip.
  What the side bar does not do: the bottom bar draws the open category's icon over its
  lens, folded back at the rim, with a widget the package keeps to itself; at a side the
  icon is under the lens.
  A bar at a side floats over the icons. At rest they are beside it, never under it; swiped
  to another category, they go all the way to that edge of the screen, under the bar, and
  show through its glass (blurred, with a picture of the wallpaper). The pages are as wide
  as the screen, and each keeps the bar's lane free inside itself (`atSide` and `_pager` in
  `lib/ui/drawer_page.dart`).
  With the bar along the bottom, the index strip at the right floats over the icons in the
  same way: the pages keep its width free at rest, and pass under it when swiped.
  So does the bar along the bottom itself. The pages run to the bottom of the screen, under
  it; a long list goes on under the bar, where its next row shows through the glass, so it
  is plain that there is more, and at its end its last row rests above the bar. A category
  that fits sits right above the bar, as before. The room is kept inside the list's
  scrolling (`_BarBelow` in `lib/ui/drawer_page.dart`, the bar's 62 dp and its margins).
- The drawer is drawn over your wallpaper and opens on the last category you used.
- **Gesture support** (on by default): pull the drawer down to close it. Pull down at the top
  of a category, or on anything that doesn't scroll (the top bar, empty space, the category
  bar). The drawer follows your finger. Let go past about 100 dp, or flick down, and it
  closes. Otherwise it springs back.
- Back closes it the same way: it goes down and fades away. Closed, it stays running in the
  background, so it opens again at once. When it does have to start, it shows the app list
  from last time right away, and refreshes it from Android behind the scenes (`apps.json`,
  beside `drawer.json`).
- **Hide from Recents** (⋯ › Settings, on by default): once you leave Drawer it is not on
  Android's Recents screen, as a launcher's app page is not. Android shows it there only
  while it is the app in front. It stays running in the background all the same
  (`setExcludeFromRecents` on its task, in `MainActivity.kt`).
- **It opens with an animation:** the page fades in over the wallpaper, the icons come up
  into place, growing a little, and the category bar slides in from its edge (`_enter` in
  `lib/ui/drawer_page.dart`). That is what is in Drawer's window; the window itself is
  animated by Android or by your launcher (the zoom out of its icon, say), which an app that
  is not the launcher has no say in. It plays when Drawer starts, and when it is back after
  it left by itself: closed by a pull or with Back, or left for an app you opened from it.
  It does not play when Drawer is back after Home or the recents screen, where it is shown as
  you left it (see [Opening, and Android's snapshot](#opening-and-androids-snapshot)).
  With animations removed in Android's accessibility settings, nothing moves.
- **Screens inside it open with a movement of their own:** a category opened from the bar
  slides in from its side, however far away it is; search, the apps under an index letter,
  and the categories again after either come into place; Settings pages slide in as cards
  with round corners, as on iOS 26 and later, over the page before (the package's
  `GlassPageTransitionsBuilder`), and swiping from the left edge goes back.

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
**⋯ › Reorder apps** sorts everything again, into the categories in the bar.

## Search by index

A strip of letters finds apps by their first letter (⋯ › Settings › Search apps by index, on
by default). It shows only the letters that have apps. With the category bar along the bottom
it runs along the right of the icons; with the bar at a side it is pulled out of the bar (see
below). Touch it or slide along it, and Drawer shows every app under that letter, from all
categories, with a bubble beside the strip, over the icons, showing the letter under your
finger.
As on a category page, the letter's title bar sits right above its apps. The apps stay on
screen after you lift your finger. Back, ✕, a swipe sideways over the apps (either way), a
category or launching an app returns to the grid. Accented letters are filed under their plain letter (É under E). Anything
else, such as digits or Chinese names, goes under #.

**With the category bar at a side, the strip is in the bar**, and the icons have all the
width beside it. To use the index, put a finger on
the bar, anywhere along it, and pull toward the icons: the lens under the finger comes out of
the bar, parts from it, and draws out into the strip of letters, around where the finger is.
Without lifting, slide along it to a letter, whose apps show at once, and let go: the apps
stay, and the strip goes back into the bar. Pull back to the bar instead, still holding, and
the strip is the lens again, on the bar under your finger, and the letter's apps are left;
let go there, and the category under the lens opens. With the bar along the bottom there is
nothing to pull the strip out of sideways, so it stays on screen.

- What comes out is the bar's lens itself, all the way to the strip: one piece of the
  package's glass for every pill it lifts, clear, bending what is under it and blurring
  nothing (`AnimatedGlassIndicator`, in `lib/ui/side_bar.dart`). In the package's own bars
  the lens cannot leave its bar. The side bar is the app's, and places the lens itself: on
  the bar under the finger, drawn in to a drop as it is pulled (up to 52 dp), and from there
  out into the strip. With Balanced or Fast glass quality, or without a picture of the
  wallpaper, it is the same clear shape with less of the bending.
- It is another glass than the bar's, so it lifts off the bar and slides out; the two do not
  run together as one piece, which glass in one of the package's layers can do, but only
  with one look for all of it.
- A category opens when the finger lets go of the bar or drags the lens along it, not when
  it comes down, so a pull opens none on its way. The strip is the lens again once the
  finger is back within 20 dp of where it came down, measured across the bar.
- The first letter's apps open a moment (160 ms) after the strip parts from the bar, or at
  once if you let go sooner: building their page would take the frames the strip draws out
  in.
- While the lens is out of the bar, and while a letter's apps show, the bar marks no category
  as the open one: no pill, and its icon as the others'. A lens held over a category marks
  that one.
- With gesture navigation, Android takes a swipe in from the screen's edge as Back. Drawer
  asks for the bar's edge to be left to it (`excludeBackGesture` in `MainActivity.kt`,
  Android 10 and later), which Android grants for 200 dp of an edge, counted from the bottom,
  where the bar is. While a letter's apps show, the edge is Android's again, so that the
  Back swipe leaves them; a pull for another letter then begins further in, on the bar's
  icons.
- A screen reader cannot hold a pull and slide along it. While one is on (TalkBack, say),
  the strip is on screen at a side too, to be touched (`atSide` in
  `lib/ui/drawer_page.dart`): the bar and the strip share one lane at that edge, the bar at
  the bottom, the strip right above it, in the room the bar leaves. When there are so many
  categories that the letters would get too small above the bar (less than 12 dp each), the
  strip goes to the other side of the icons instead, and the bar has the whole height.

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
  icon, leans toward whichever edge the icon is near, and grows out of it. Tap its name to
  rename it, and drag inside it to reorder.
- Long press a folder to rename it, move it to another category, or remove it (its apps go
  back into the category).
- A folder's icon is a rounded square of Liquid Glass with its first four apps on it.
  **⋯ › Settings › Appearance › Glass folders** (on by default) turns the glass off: the
  icon is then on a plain tinted square, which costs the GPU nothing, for a page with many
  folders. On a glass panel (the Add to folder sheet, a folder's menu) it always is.

## Importing from Smart Launcher

**⋯ › Settings › Backup › Import from Smart Launcher**, then pick a Smart Launcher 6 backup (`.slbk`, made in Smart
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

The bars, buttons, menus, sheets, dialogs, toasts and folders are Liquid Glass, as on iOS 27:
glass that bends and blurs what is behind it, and turns light or dark with it. Settings are
solid pages with grouped lists, switches, sliders and segmented controls, as iOS's. All of it
is liquid_glass_widgets' (see [Which widget draws what](#which-widget-draws-what)).
**⋯ › Settings › Appearance** is laid out like iOS's Display & Brightness:
- **Appearance:** Light or Dark (with a small picture of each), or **Automatic**, which
  follows the phone. Text, icons, glass and Settings follow it.
- **Material You** (on by default): tints the app (the open category, buttons, switches,
  checkmarks) with your phone's colours instead of iOS's blue. On Android 12 and later that is the palette
  Android makes of your wallpaper, or the one picked in its Wallpaper & style settings
  (`system_accent1`, tone 600 in light appearance and 200 in dark). On Android 8.1 to 11
  Android only tells the wallpaper's main colour, and on Android 8.0 nothing, where Drawer
  takes the main colour of the picture of the wallpaper behind the App page, if there is
  one: a palette is made of that colour as Material does (`Accent.fromSeed`). Blue when
  there is nothing to go by. The colours are looked up again each time Drawer comes to the
  front (`DrawerStore.refreshAccent`), and kept for the next start.
- **Liquid Glass:** a slider, as in iOS 27, from clear (more transparent) at the left to
  tinted (more opaque, adding contrast to content and controls) at the right, under a sample
  of real glass over your wallpaper. The middle, where the thumb settles, is the glass as it
  comes: the package's iOS 27 glass, untouched. The left end is its clear glass, and to the
  right the regular glass takes more and more of its own colour (`GlassLook.settingsFor`).
  The slider changes the glass itself (`Appearance.tint`); the Blur slider below it is a
  different thing, and blurs the wallpaper behind the drawer. From the middle toward the
  clear end, the dim behind sheets, popups and folders deepens, up to the 35% black Apple
  advises behind clear glass (50% in dark appearance), so their rows stay readable over a
  busy page.
- **Wallpaper:** Android draws the wallpaper outside Flutter, where the glass can't see it,
  and apps may not read it. So, as Smart Launcher does, Drawer captures it: **Capture** opens
  a screen with nothing on it but the wallpaper (not even the status and navigation bars),
  Android asks to let Drawer capture the screen, and one frame of the bare wallpaper is kept.
  **Choose a picture instead** takes a screenshot of your home screen or your wallpaper image.
  At its first start Drawer asks for the picture, once: Capture, Choose a picture, or Not now
  (`DrawerStore.askForWallpaper`).
  The drawer draws the picture behind the glass. **Blur** shows a blurred copy instead
  (Android blurs a small copy once; the slider under it blurs it again, and is greyed out
  while Blur is off), and **Dark Appearance Dims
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
- **Glass quality:** the package's three tiers. Best is its full glass, which bends what is
  behind it as a lens and frosts it. Balanced is its lighter glass: a blur under one small
  shader. Fast is a blur under a tint, with no shader at all, for slower phones.

`WallpaperCapture.kt` captures the wallpaper (the capture runs in a foreground service, as
Android 14 requires), and `WallpaperPicture.kt` keeps the picture (as big as the screen) and
its blurred copy.

## Icon packs

**⋯ › Settings › Icon pack** lists the installed icon packs, under a preview: five of your
apps (the most launched, then by name) at the drawer's size, in the pack chosen now, so
picking another shows them in that one. It reads the packs the way Smart Launcher does
(`IconPacks.kt`):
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

## Languages

Drawer is written in English, and none of its text is in its code, so that it can be
translated without touching it.

- **The app's text** is in `lib/l10n/app_en.arb`: one entry for each piece of text, with a
  key (`"cancel": "Cancel"`), a note for the translator where the English alone would not
  say what it is for, and `{placeholders}` where a value goes in (`"Add to {name}"`, and
  plurals as `{count, plural, =1{1 item} other{{count} items}}`).
- **A translation** is a copy of that file beside it, named for its language (`app_de.arb`,
  `app_zh.arb`, `app_zh_TW.arb`), with `"@@locale"` set to it and the same keys. The entries
  that start with `@` are notes and need not be copied. A key that a translation leaves out
  shows in English. The next build takes it in: nothing else has to change.
- **What Android itself shows or says** (the app's name, the notification while the
  wallpaper is captured, a few errors of its file pickers) is in
  `android/app/src/main/res/values/strings.xml`; its translation goes in
  `values-<language>/strings.xml`.
- Drawer uses the phone's language when there is a translation for it, and English
  otherwise. Flutter's own text (the copy and paste menu, say) follows the same language.
- In the code, text is read from `tr` (`lib/l10n/l10n.dart`): `tr.cancel`,
  `tr.itemCount(3)`. Flutter generates `AppLocalizations`, with a getter or a method for every
  key, from the `.arb` files (`l10n.yaml`; `flutter gen-l10n`, which every build runs). The
  names of the app's own kinds of things (sortings, the glass qualities, the built-in
  categories) are in `lib/l10n/labels.dart`. A built-in category is saved with its English
  name and shown in the phone's language for as long as it has not been renamed.
- `test/l10n_test.dart` checks that every key is used, and that the code holds no text of
  its own.

## Backup

**⋯ › Settings › Backup** saves and restores what you have set up.

- **Export backup** writes a file (`Drawer-backup-<date>-<time>.json`) where you choose with
  Android's file picker. It holds your categories, folders, icon order, hidden apps, usage
  counts and settings, as Drawer saves them (`DrawerStore.exportBackup`). Not the picture of
  the wallpaper, which belongs to the phone it was taken on.
- **Import backup** asks first, then replaces all of that with what a backup file holds
  (`DrawerStore.importBackup`). The phone keeps its own wallpaper picture. Apps the backup
  does not know are sorted into its categories; apps it knows that are not installed keep
  their place, in case you install them. A file that is not a Drawer backup, or one made by
  a newer Drawer, changes nothing and says so.
- **Import from Smart Launcher** is here too (see
  [Importing from Smart Launcher](#importing-from-smart-launcher)).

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
  icons down, Icon labels, Categories label),
  Search apps by index, Gesture support, Hide from Recents, Backup (see [Backup](#backup)),
  and About: links to this repository and to its
  [third-party notices](THIRD_PARTY_NOTICES.md), which open in the browser, and Drawer's
  version.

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
| `lib/l10n/` | The app's text: `app_en.arb` (and translations beside it), `l10n.dart` (`tr`, the text in the language in use) and `labels.dart` (what the app's own kinds of things are called). `app_localizations*.dart` are generated |
| `lib/ui/covering.dart` | Tells the App page while a sheet, menu or page moves over it, so it draws as one picture meanwhile |
| `lib/ui/folder_view.dart` | An open folder |
| `lib/appearance.dart` | The appearance settings, the app's tint (`Accent`) and themes, and the colours of text and of what is on glass |
| `lib/ui/glass.dart` | Where the app's settings meet liquid_glass_widgets: its glass settings from the Liquid Glass slider, its quality tier from the glass quality, and `Glass`, its container set up that way |
| `lib/ui/popup.dart` | The long press popup next to an icon, and the glass of menus and folders |
| `lib/ui/side_bar.dart` | The category bar at a side, its lens, and the index strip the lens is pulled out as |
| `lib/ui/sheets.dart` | Menus, sheets, dialogs, toasts, pickers and the quick menu, on the package's sheet, dialog, toast, list and field widgets |
| `lib/ui/settings_page.dart` | Settings, Appearance, Icon pack and Edit categories pages, on the package's grouped sections and controls |
| `android/.../WallpaperCapture.kt` | Captures the wallpaper: a bare screen, then one frame of it. Also Android's colours for Material You |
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

## Which widget draws what

The glass and the controls are liquid_glass_widgets' (`GlassStyle.ios27`, its default):

| In the app | The package's widget |
| --- | --- |
| Title bar buttons, Back and Add on Settings pages | `GlassIconButton` |
| Search field (with its Cancel button), the field in the app picker | `GlassSearchBar` |
| The ⋯ menu and every other sheet | `GlassModalSheet` (fitted to its content; the app picker is a large, solid one) |
| Rename, confirm, crash report and the other dialogs | `GlassDialog`, with a `GlassTextField` for a name |
| Toasts | `GlassToast` |
| Sorting capsules, Add folder and Add category in the ⋯ menu | `GlassToggle.button`, `GlassButton.custom` |
| Settings cards and rows | `GlassGroupedSection` (solid), `GlassListTile` |
| Switches, sliders, segmented controls, the Columns stepper | `GlassSwitch`, `GlassSlider`, `GlassSegmentedControl`, `GlassStepper` |
| Edit categories | `GlassReorderableList` |
| Glass coming in and going out (popups, folders, toasts) | `GlassMaterializeTransition` |
| Category bar | Along the bottom: `GlassTabBar.bottom`. At a side: the app's layout on a strip of glass (`Glass`), with the package's pill and lens (`AnimatedGlassIndicator`), its lens optics (`IndicatorLensOptics`) and its jelly springs (`IndicatorJellyBuilder`); the bar's swelling and leaning are the app's |
| The index strip, the popup and folder panels | `GlassContainer` (as `Glass`, in `lib/ui/glass.dart`) |

Where the package's widget does not do all that the app does, the app adds to it, or keeps a
layout of its own on the package's glass:

- **The category bar** along the bottom knows taps and drags along it. Dropping an icon on a
  category and long pressing one are the app's: a slot over each category (`CategorySlot`)
  that takes those two and lets every other touch through to the bar. Names are drawn by the
  app in each tab (`TabFace`), as the bar's own label is not cut short: a long name makes its
  whole tab smaller than the others. The bar places its pill itself, from the open category,
  so the pill cannot follow a swipe between pages under the finger.
- **At a side** the tab bar cannot simply be turned: the package's glass does not turn with
  it, and comes out bent out of shape. Its segmented control can stand upright, but takes
  six segments at most, and its vertical tab bar looks and works differently (no names, a
  nearly square lens that bends nothing). Each keeps its lens inside itself. So the side bar
  is the app's (`SideBar`, in `lib/ui/side_bar.dart`): a strip of glass (`Glass`) with the
  categories' slots in it, for any number of them, and over it the package's
  `AnimatedGlassIndicator`, which is the pill and the lens of its own bars: once as the pill
  under the icons, once as the lens over them. The app follows the finger and says where the
  lens is, how far it is lifted, and how fast it moves (which stretches it), on springs of
  its own. That is what lets the lens leave the bar as the index strip.
- **The long press popup and the quick menu** are not a `GlassMenu`, which grows out of a
  glass button: the popup opens while the finger is still down and gives way to a drag, and
  the quick menu opens from the title, which is text on the wallpaper.
- **Rows in a sheet** are `GlassListTile`s straight on the sheet's glass, with hairlines
  between them, not in a `GlassGroupedSection`, whose solid card would hide the glass.

`.claude/skills/liquid-glass-widgets/SKILL.md` is the package's guide for coding agents, as
it ships with the version in `pubspec.lock`.

## Opening, and Android's snapshot

When an app goes to the background Android keeps a snapshot of its screen, and shows that
snapshot first when the app is brought back, until the app has drawn a frame of its own. A
snapshot of the open drawer would show it open, then gone, then opening. So:

- **Before it leaves by itself, the drawer takes itself off screen**, and waits for that frame
  (`_leave`): the snapshot is then without it. For an app it opens, the picture of the
  wallpaper stays, drawn by itself under everything (`DrawerStore.backdrop`, `WallpaperBackdrop`
  in `lib/main.dart`), so the icons go and the app opens over what looks like the wallpaper.
  Closed by a pull or with Back, the picture has faded away with the page.
- **Back, it opens once Flutter's first frame on the new surface is on screen**
  (`onFlutterUiDisplayed` in `MainActivity.kt` tells Dart, `Native.onShown`), not when the
  activity resumes, which is while the snapshot still covers it. Should that never be told,
  it opens a moment later anyway; and if nothing covered the drawer at all (the app opened
  beside it in a split screen), it comes back by itself.
- **It opens over the picture of the wallpaper**, there from the first frame. As Android
  swaps its snapshot for the drawer, the real wallpaper is gone for a few frames, and what is
  see-through then shows black. (Without a picture there is nothing to put there, and that
  blink shows, as it does when the drawer is back after Home.)
- **Under a picture the window has no tone of its own** (`Appearance.windowColor`): the
  snapshot would carry that tone too, and darken the screen twice while it is over the drawer.
- **Left any other way (Home, the recents screen, a notification), the snapshot has the drawer
  in it**, and the drawer is shown as it was, with no opening: Android takes the snapshot
  before the app is told that it is leaving.
- **Glass is moved, not faded by itself** (`_arriving`): in a fade of its own, glass loses
  sight of what is behind it. The opening fades the whole page, the picture with it, over the
  same picture beneath.

In recents, Drawer's card is the picture alone after you opened an app from it, and empty
after you closed it.

## Rendering: keeping the glass fast and see-through

The package's glass reads the screen back to blur and bend what is behind it. On a phone's GPU
each read ends the render pass and copies the screen, so what matters is how many there are.

- **Flutter draws in a transparent SurfaceView** (`getRenderMode()` in `MainActivity.kt`).
  With a transparent background Flutter would use a TextureView, which Android draws into the
  window again on every frame.
- **The App page's glass reads what is behind it together** (`GlassBackdropGroup` in
  `lib/ui/drawer_page.dart`): the title bar buttons, index strip, category bar and search
  field share one read, rather than each making its own (the tab bar joins a group it is in).
  The group is inside the fade that follows a pull down, since glass under a fade stays out
  of a group around both.
- **The category bar reads for itself**, at a side or along the bottom (and so does the
  index strip at the right of the icons), in a group of its own, one read more. A group reads
  when the first of its glass is painted, which on the App page is in the icons' pages (a
  title's buttons, a folder): before the icons painted after it. The bar lies over the
  pages, and in their group its glass would not blur the icons that pass under it.
- **The App page is drawn as one picture of itself while something comes over it**
  (`CoverObserver` in `lib/ui/covering.dart`, `_frozen` in `lib/ui/drawer_page.dart`): the ⋯
  menu's sheet, the quick menu, a popup, a dialog, a folder or a Settings page, on its way
  in or out. The page under them does not change, but was drawn again, glass and all, on
  every frame of theirs, which is what made the ⋯ menu come up haltingly at any glass
  quality. A frame of the sheet over the page took 25 render passes with Best, 15 with
  Balanced and 39 with Fast (with a picture of the wallpaper); over the page's picture it
  takes 11, 7 and 13. Only for those frames, since nothing is drawn once the sheet is at
  rest, and only while nothing of the page's own moves; a change to the page meanwhile takes
  the picture anew.
- **Without a picture of the wallpaper, glass over it is its tint and rim alone, and reads
  nothing back** (`OverWallpaper`, `GlassLook.settings`): the real wallpaper is drawn by
  Android behind Flutter's surface, where nothing in Flutter can blur or bend it. Its blur is
  set to none, which leaves the package nothing to read.
- **Without a picture, Best is the package's lighter glass** (`glassTheme`, `GlassLook.of`):
  its full glass samples a copy of what is behind it, and over the window's own transparency
  there is nothing to sample. The lighter glass draws over whatever is there.
- **See-through glass is light or dark as the wallpaper behind it** (`glassBrightness`, given
  to the package as its brightness resolver; `Palette.onGlass`, `OnGlass` for what the app
  draws on it), whatever the appearance, as iOS's glass; tinted glass follows the appearance,
  and so does everything on a Settings page (`SolidPage`).
- **Never fade glass with a layer** (`Opacity`, `FadeTransition`, `AnimatedOpacity`): in a
  fading layer it sees only what is in the layer, so it goes flat and pops back when the fade
  ends. Fade it with `growGlass` (the package's `GlassMaterializeTransition`), which fades
  the glass itself.
- **Glass keeps what is on it to its bounds**: what must show past a glass surface (the index
  strip's letter bubble) is drawn beside the glass, not on it.
- **A folder's icon is a glass surface of its own, and many of them are slow**: each costs
  two render passes and three or four layers. On a Galaxy S10 (1440 x 3040, 60 Hz),
  scrolling a category of 40 folders over a picture of the wallpaper drew 31 frames with
  Best where the same page with Glass folders off drew 92, at 95 passes a frame against 22
  (78 against 110 frames with Balanced, 40 against 98 with Fast). It is left so: the glass
  is the package's, and making many small surfaces cheap is the package's to do. A drawing
  of the glass by the app, from the picture of the wallpaper, was as fast as plain squares
  but was not the real glass (commit `9752ddd`, since undone). Until then, **Glass folders** in
  Appearance turns the glass off for a drawer with many folders.

## Measuring performance (on a computer, with a phone or emulator over adb)

```
flutter drive --profile --no-dds --keep-app-running --driver=test_driver/perf_driver.dart \
  --target=integration_test/perf_test.dart
dart run tool/perf_report.dart [folder of an earlier run]
```

Keep `--keep-app-running`: without it `flutter drive` uninstalls Drawer from the phone when
the test ends, and its settings, categories and wallpaper picture go with it.

The test swipes between categories, opens the quick menu and the ⋯ menu, pulls the drawer down
part way, opens an icon's popup, drags the bar's lens along it and slides along the index
strip; then, with the bar at the right, swipes and drags the lens again; and last scrolls and
swipes a category of 40 folders it makes, with Glass folders on and off. All of it first over
the real wallpaper and then over a picture of one (`--dart-define=PERF_ONLY=sheet`, say, times
one of them alone). It runs on a copy of the drawer's saved state (`perf/` in its data
folder), so nothing it changes is saved over the real one, and it prints each scenario's name
as it starts (`perf: …`): if the drawer leaves the screen (a drag read as a pull to close),
no more frames come and the test waits for ever, and the last name printed is where. The
report gives each one's frame build and raster times, janky frames, how long a frame's drawing
took to encode, and how many render passes and layers each frame took. Copy `build/*.timeline*.json` somewhere to compare a later
run with it. Add `--dart-define=PERF_GLASS=balanced` (or `best`, `fast`) to time that glass
quality instead of the one in Settings. On a phone's GPU each render pass reads and writes
the whole screen, so fewer passes is what makes glass cheaper there; an emulator's desktop GPU
shows the passes but not their cost, and its raster time is mostly the wait for the emulator's
display, which changes from run to run: compare passes, layers and encode time. Runs kept from
before liquid_glass_widgets are of other glass (the App page's then drew a picture of the
wallpaper through a shader of the app's own, and read nothing back): take a new one to compare
with.
