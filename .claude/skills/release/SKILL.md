---
name: release
description: "Releases a new version of Drawer on GitHub: changelog, version, four signed APKs, an update test, the tag and the release page. Use when asked to release, publish, ship or cut a version of Drawer, to prepare a release, or to say what a release takes."
---

# Releasing Drawer

A release is a commit that names the version, an annotated tag on it, and a page on GitHub Releases with four APKs. Versions 1.0.0 and 1.1.0 were made this way; `gh release view v1.1.0` shows what the result looks like.

Steps 1 to 6 change only this computer and can be done as soon as a release is asked for. Steps 7 and 8 push and publish: do them when the user has asked for the release itself, not for a preparation or a question about it. If they gave no version or title, propose both (step 1 and step 8) before publishing.

## Before starting

Stop and say so if any of these fails:

- The working tree is clean, on `main`, and holds what the release is to have (`git status -sb`, `git log origin/main..HEAD`).
- `android/key.properties` exists. Without it Gradle signs with the debug key, and that APK will not install over a released Drawer. A machine without the release key (the phone's Termux build, say) cannot make a release. Never commit that file or the key.
- `gh auth status` is logged in.

## 1. The version

`pubspec.yaml` has `version: <name>+<code>`.

- **Name**: Semantic Versioning, as CHANGELOG.md says. New features with nothing broken is a minor version; only fixes is a patch.
- **Code**: one more than the last release's, every time. Android only installs an APK as an update when its code is higher.

## 2. The changelog

`[Unreleased]` in CHANGELOG.md is written as the work goes, but it misses things. Check it against the history:

```bash
git log --oneline v<last>..HEAD
```

Look for what a user would notice and the section lacks: speed-ups (`perf:` commits), and fixes that rode along inside a `feat:` commit. Write them as the rest is written: what you can do or what you see, not what the code does.

Then:

- Under `## [Unreleased]`, which stays, empty, add `## [<name>] - <yyyy-mm-dd>` over what was unreleased.
- At the bottom, point `[Unreleased]` at `compare/v<name>...HEAD` and add `[<name>]: …/compare/v<last>...v<name>`.
- In README.md, tick what is done in the to-do list, and look for the last version's number written out (`grep -n "<last>" README.md`).

## 3. Check

```bash
flutter analyze
flutter test
```

Both clean, or no release.

## 4. Build the four APKs

```bash
flutter build apk --release --split-per-abi -P force-version-code-ignoring-abi=true
flutter build apk --release
```

The first makes one APK for each kind of phone, all with the version code in `pubspec.yaml` (without the flag each ABI gets a code of its own, and an update would not install over another ABI's). The second makes the universal one. In `build/app/outputs/flutter-apk/`:

| Built | Released as |
| --- | --- |
| `app-arm64-v8a-release.apk` | `Drawer-<name>-arm64-v8a.apk` |
| `app-armeabi-v7a-release.apk` | `Drawer-<name>-armeabi-v7a.apk` |
| `app-x86_64-release.apk` | `Drawer-<name>-x86_64.apk` |
| `app-release.apk` | `Drawer-<name>-universal.apk` |

Copy them under their release names to a folder outside what git tracks: where the user keeps Drawer's builds if they have such a folder, else `build/release/`.

A build leaves `lib/l10n/app_localizations*.dart` marked as changed, by line endings alone. Put them back: `git checkout -- lib/l10n`.

## 5. Check each APK

```bash
BT=$(ls -d "$LOCALAPPDATA"/Android/Sdk/build-tools/* | sort -V | tail -1)
for f in <folder>/Drawer-<name>-*.apk; do
  "$BT/aapt2" dump badging "$f" | head -1              # versionCode and versionName
  "$BT/apksigner.bat" verify --print-certs "$f" | grep SHA-256
  sha256sum "$f"
done
```

All four must have the new name and code, and the release certificate:

```
79:82:C5:6A:5F:6E:39:47:4F:01:10:34:EC:54:E7:B1:EA:2E:89:24:91:D4:59:B1:CC:A3:E9:41:99:8A:94:A3
```

(apksigner prints it without the colons, in lower case.) Another digest means the debug key signed it: see "Before starting". Keep the four checksums for the release notes.

## 6. Try the update

The one check that shows a wrong key or version code before a user meets it. On the emulator, with the last release as it is on GitHub:

```bash
gh release download v<last> -p "Drawer-<last>-x86_64.apk" -D <scratch folder>
adb install <scratch folder>/Drawer-<last>-x86_64.apk
```

Open it, change something that shows (Settings › Columns), then:

```bash
adb install -r <folder>/Drawer-<name>-x86_64.apk
```

It must install without uninstalling, the change must still be there, and the last line of Settings must read `Drawer <name> (<code>)`.

Then retake the Settings picture, whose last line is the version: `--only settings`, as the `readme-pictures` skill says, and keep `.asset/screenshot-settings-full.png`. Only now: the scene app is not Drawer, and the version it shows is that of the Drawer installed on the device, which is the new one from here on.

A Drawer built for debugging is already on the emulator more often than not, signed with another key: the released one will not install over it. Uninstalling it wipes what was set up in it, so tell the user that it was done, or ask first if they may care. Or have the user install the arm64 APK over the release on their phone instead.

## 7. Commit, tag, push

```bash
git add CHANGELOG.md pubspec.yaml README.md .asset/screenshot-settings-full.png
git commit -m "chore: release <name>"        # with a body of what changed in these files
git tag -a v<name> -m "Drawer <name>: <a few words on what it brings>"
git push origin main
git push origin v<name>
```

The tag is annotated, on the release commit. The APKs were built before the commit: nothing in it changes what is built, as long as only these files are in it.

## 8. Publish

The notes follow one layout, so that a user finds the same things in the same place each time. Fill it in and save it to a scratch file:

```markdown
<Two or three sentences on what the version brings, for someone who uses Drawer.>

## Install

Download the APK for your phone below, on the phone, and open it. Drawer needs Android 8.0 or later.

| APK | For |
| --- | --- |
| **Drawer-<name>-arm64-v8a.apk** | nearly every phone from the last several years |
| Drawer-<name>-armeabi-v7a.apk | older 32-bit phones |
| Drawer-<name>-x86_64.apk | emulators and some Chromebooks |
| Drawer-<name>-universal.apk | any of them, if you're not sure (nearly three times as big) |

It installs over <last>, and keeps everything you've set up. If you have a Drawer you built yourself, it's signed with a different key, so this one won't install over it: export a backup in **⋯ › Settings › Backup**, uninstall the old one, install this one, then import the backup.

## What's new

<The version's section of CHANGELOG.md, as it is, headings and all.>

## Checking the download

Every APK is signed with the same certificate as <last>, SHA-256 `<the certificate above>`.

| APK | SHA-256 |
| --- | --- |
| Drawer-<name>-arm64-v8a.apk | `<checksum>` |
| Drawer-<name>-armeabi-v7a.apk | `<checksum>` |
| Drawer-<name>-x86_64.apk | `<checksum>` |
| Drawer-<name>-universal.apk | `<checksum>` |

**Full changelog**: [CHANGELOG.md](https://github.com/EnderDragonEP/Drawer/blob/v<name>/CHANGELOG.md) · [v<last>...v<name>](https://github.com/EnderDragonEP/Drawer/compare/v<last>...v<name>)
```

The title is `v<name> — <headline> <emoji>`, playful, as the user likes them: "v1.0.0 — First release 🎉", "v1.1.0 — Seven languages, and icons on springs 🌏".

```bash
gh release create v<name> --verify-tag --title "<title>" --notes-file <notes> \
  <folder>/Drawer-<name>-arm64-v8a.apk <folder>/Drawer-<name>-armeabi-v7a.apk \
  <folder>/Drawer-<name>-x86_64.apk <folder>/Drawer-<name>-universal.apk
```

`--verify-tag` refuses to make a tag of its own, should the push of step 7 not have gone through.

Then check what is there:

```bash
gh release view v<name> --json isDraft,assets -q '.isDraft, (.assets[] | "\(.name) \(.digest)")'
gh api repos/EnderDragonEP/Drawer/releases/latest -q .tag_name
```

Four APKs, their digests the checksums of step 5, not a draft, and the latest release.

## Afterwards

Tell the user where the release is, what was checked and how, and anything left changed on the emulator (step 6). Orion Store picks the new version up from GitHub Releases by itself; if the release changes what its listing should say (a feature worth naming, new screenshots), see the `orion-store` skill. If the release key and `android/key.properties` have no copy elsewhere, remind them: without both, no later version can install over this one.

## Mistakes to avoid

- A release with the version code of the last one: it installs on a new phone and fails as an update.
- A changelog copied without step 2's look at the history: 1.1.0's lacked its speed-up and a fix until it was checked.
- Rebuilding after the checksums were taken. The checksums in the notes are of the files that are uploaded: build once, then only copy.
- Adb paths in Git Bash: `/sdcard/…` is rewritten to a Windows path unless `MSYS_NO_PATHCONV=1` is set.
