---
name: add-setting-or-text
description: "The places a new setting, or any new text the user reads, has to go in Drawer: the .arb files in seven languages, Android's own strings, the store's field with its saving and backup, the Settings row, and the tests that check each. Use when adding or renaming a setting, a toggle, a menu item, a dialog, a toast, or any wording in the app, and when a test in l10n_test.dart fails."
---

# Adding a setting, or text

Both are small changes that touch many files, and a test fails for each file that was forgotten. Do the parts in this order.

## Text

None of the app's text is in its code (README, "Translating"). It is read from `tr`: `tr.cancel`, `tr.itemCount(3)`.

1. **English**, in `lib/l10n/app_en.arb`: a key in camelCase and the text.

   ```json
   "hideFromRecents": "Hide from Recents",
   "hideFromRecentsDescription": "Keep Drawer out of Recents",
   "addToFolderNamed": "Add to {name}",
   "@addToFolderNamed": { "placeholders": { "name": { "type": "String" } } },
   "itemCount": "{count, plural, =1{1 item} other{{count} items}}",
   "@itemCount": { "placeholders": { "count": { "type": "int" } } }
   ```

   Text that takes a value needs its `@key` entry with the placeholders. Add a `"description"` there when the English alone does not say what the text is for (a single word that could be a verb or a noun, say).

2. **The six translations**, in `app_zh_Hant.arb` (Traditional Chinese, as written in Taiwan), `app_zh.arb` (Simplified), `app_ja.arb`, `app_de.arb`, `app_fr.arb` and `app_es.arb`: the same key, with the same placeholders. The `@` entries stay in the English file. Use the words the file already uses for the same thing (how it says "folder", "category", "wallpaper"), and what Android says in that language for a thing of Android's (Recents, Settings).

3. **Generate**: `flutter gen-l10n`. It writes `lib/l10n/app_localizations*.dart`, which are committed as written: do not format or edit them.

4. **Use it**: `tr.<key>` where the text is shown. A key that nothing uses fails a test, so do not add text "for later".

What Android itself shows (a notification, an error from Kotlin) is not in the `.arb` files. It is in `android/app/src/main/res/values/strings.xml`, with a translation in each `values-<language>/strings.xml` (`values-zh` is Simplified, `values-b+zh+Hant` Traditional), read with `getString(R.string.<name>)`.

Room is short in three places, in every language: a category's name as the page's title (about 227 dp beside its buttons), a row's title in Settings beside its switch, and the two big buttons at the top of the ⋯ menu. German and French tend to run longer than English.

## A setting

Most settings are a field of `DrawerStore` (`lib/store.dart`). Follow one that is like yours through the file: `gestures` for a switch, `barPosition` for a choice among a few.

1. **The field**, with what it is when nothing was saved: `bool gestures = true;`
2. **Loading**, in `_fromJson`: `gestures = (j['gestures'] as bool?) ?? true;`. The default again, for a file saved before the setting was there.
3. **Saving**, in `toJson`: `'gestures': gestures,`. A backup is this same map, so the setting is in backups from here on. Something that belongs to the phone and not to the user (a path, an id of Android's) is taken out again in `exportBackup`.
4. **The setter**: `void setGestures(bool v) { gestures = v; _changed(); }`. `_changed` tells the widgets and saves.
5. **The row**, in `lib/ui/settings_page.dart`, in the section it belongs to:

   ```dart
   toggle(
     tr.gestureSupport,
     store.gestures,
     store.setGestures,
     description: tr.gestureSupportDescription,
     icon: settingIcon(CupertinoIcons.hand_draw_fill, CupertinoColors.systemGreen),
   ),
   ```

   Give its icon a colour the rows next to it do not have.
6. **Where it acts**: read `store.<setting>` where the behaviour is.

How things look (the glass, the wallpaper, light and dark) is not in the store but in `Appearance` (`lib/appearance.dart`), a value that is replaced whole. A field there goes in every part of that class: the constructor, the field, `copyWith`, `withWallpaper`, `withoutWallpaper`, `toJson`, `fromJson`, `==` and `hashCode`. Its row is on the Appearance page.

A setting that Android has to know before Flutter runs (what colour the window is, whether the task is in Recents) is also sent to Kotlin, which keeps it for the next start: see `hideFromRecents` in `MainActivity.kt` and `Native.setHideFromRecents`.

## Tests

`flutter test` checks, without being asked:

- every key is used, and no text is in the code (`test/l10n_test.dart`);
- every translation has every key, with the same placeholders, and Android's strings likewise;
- the App page, its menus, Settings and Appearance lay out without overflowing in all seven languages on a small phone (`test/widget_test.dart`, "in every language, on a phone").

Add, for a setting:

- in `test/store_test.dart`, the setting in "saves and loads", and in "a backup holds the user's data and settings" if it should travel in one;
- in `test/widget_test.dart`, that its row changes it ("Settings in the menu holds the layout options" does this for the layout's), and a test of what it does.

When "the code holds no text of its own" fails on a string that is not text for the user (an id, a file name, a log message), the test lists what such strings look like: add a pattern there with a word on why, not a translation.

## And

- CHANGELOG.md, under `[Unreleased]`: the setting by the name the user sees, and what it does.
- README.md: where the feature is described, and the Settings screenshot's alt text if the row is on that page. The screenshots themselves are retaken with `python3 tool/make_screenshots.py` when Settings or Appearance gained a row.
