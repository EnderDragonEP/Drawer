# Working on Drawer

For coding agents. Drawer is an app drawer for Android, in Flutter, with a Kotlin side for what only Android can do. What it is and how it works is in [README.md](README.md): its "How it works" section lists every file, and "The interesting parts" under it explains the decisions that are not obvious from the code. This file is how to work on it.

## Check your work

```bash
flutter analyze
flutter test
dart format -l 110 <the files you edited>
```

- Both must be clean before a change is done. Run the tests after the last edit, not before it.
- Format at 110 columns, and only the files you edited. Plain `dart format` reflows at 80, and `dart format lib` rewrites the generated files below.
- A fix gets a test that fails without it. Run it once with the fix taken out, to see it fail.
- What only shows on a device (the glass, a gesture, what Android does when the app leaves and returns) is checked on an emulator: see the `check-on-emulator` skill.

## Rules

- **No text in the code.** Every piece of text the user reads is in `lib/l10n/app_en.arb` and its six translations, and is read as `tr.<key>`. `test/l10n_test.dart` fails on a string in the code that reads like text, on a key nothing uses, and on a translation that lacks a key. The `add-setting-or-text` skill has the steps.
- **Generated files are left alone.** `lib/l10n/app_localizations*.dart` come from `flutter gen-l10n`, which every build runs, and are committed as it writes them. Never edit or format them. A build on Windows marks them as changed by line endings alone: `git checkout -- lib/l10n/app_localizations*.dart` when `git diff` shows nothing in them.
- **Comments say what the code does and why**, in plain words, for someone who reads the file cold. Not how the code came to be, and not how another app does the same thing: other launchers are named only where Drawer reads their files (the Smart Launcher import).
- **No code from GPL projects.** Where another app does something Drawer should do, write it from what it does, not from its source.
- **No new permission, and no internet access**, without the user asking for it. The README's "Offline and privacy" lists what Drawer asks Android for, and says it cannot go online.
- **Secrets stay out.** `android/key.properties` and the release key are never committed, and neither is a path on the user's own computer.
- **A Glass widget comes from `liquid_glass_widgets`.** Read the `liquid-glass-widgets` skill before writing or changing one.

## With each change

- **CHANGELOG.md**: what a user would notice goes under `[Unreleased]`, in the same commit, as what they see or can do, not what the code does.
- **README.md**: keep it true. A feature is described where a user reads about it; a decision that explains the code goes under "How it works"; a new file goes in the list there.
- **The README's pictures**: a change to what the app looks like on a screen they show is followed by taking those pictures again, from code, and looking at them before keeping them (the `readme-pictures` skill).
- **Commits**: one for each change, as the history has them (`git log`). The subject is `feat:`, `fix:`, `perf:`, `docs:`, `test:` or `chore:` and what is now so, in lower case, without a full stop. The body says why, and what was checked. Commit when the user has asked for commits; push only when asked.
- **Branches**: the next version is made on its own branch from `main`, named for it (`1.2.0`). A change to a skill or to this file is committed on `main`, and the version's branch is then rebased onto `main`, so the change is there once, under the version's own commits. It stays on the version's branch only if it is about code that is only there. A branch that is already pushed is pushed again with `--force-with-lease` after a rebase, and a copy of it elsewhere (in Termux) is reset to the new one: a pull there would bring the old commits back.

## Where it is built

- **A computer** (Windows here) has the emulator, and the release key where the user keeps one.
- **The phone itself**, in Termux, with `./build.sh`. Its APK is signed with a debug key, so it does not install over a released Drawer, and nothing there can show the screen. Leave checks of the glass and of releases to the computer.

A release is made with the `release` skill, and only when the user asks for one.

## Things that bite

Each of these is explained where it is handled; this is only so that you know to look.

- Pushing a route cancels every finger that is down. What opens while a finger is still down (a long-press menu, a folder that closes around a dragged app) is drawn another way until the finger lifts: `MenuHold` in `lib/ui/popup.dart`, `FolderRoute` in `lib/ui/folder_view.dart`.
- Android keeps a picture of the app as it leaves, and shows it first when the app is back. README, "Opening, and Android's snapshot".
- Every read of what is behind a piece of glass costs the GPU a pass over the screen. README, "Keeping the glass fast"; `lib/ui/glass.dart`.
- The App page is one big widget. Building all of it again while something moves made swipes stutter: what changes often is a `ValueNotifier` that only its own part listens to (`_open` in `lib/ui/drawer_page.dart`), and the page's state depends on as little as it can (no `ModalRoute.of`, say).
- `flutter drive` uninstalls the app when it ends, with all that was set up in it, unless given `--keep-app-running`.
- The README and the skills write `python3`, as on Linux, macOS and Termux. On Windows the command is `python`: `python3` there is a stub that only offers to install Python from the Microsoft Store.

## Skills

In `.claude/skills/`, each a `SKILL.md` to read before the work it names:

| Skill | Read it before |
| --- | --- |
| `liquid-glass-widgets` | writing or reviewing anything made of glass |
| `check-on-emulator` | trying a change on a device, taking screenshots, recording a gesture |
| `add-setting-or-text` | adding a setting, or any text the user reads |
| `readme-pictures` | changing what a screen in the README's pictures looks like, or retaking or adding a picture |
| `release` | releasing a version |
| `orion-store` | changing what Drawer's listing in Orion Store says or shows |
