---
name: orion-store
description: "How Drawer is listed in Orion Store (a third-party Android app store whose catalogue is the RookieEnough/Orion-Data repository on GitHub), and how to ask for its listing to be changed: an App Update issue with a JSON block. Use when Drawer's description, screenshots, icon or name in Orion Store should change, after new README pictures or a release that changes what the listing says, or when asked how to update the store listing."
---

# Drawer in Orion Store

Orion Store lists apps from a catalogue kept in a GitHub repository, [RookieEnough/Orion-Data](https://github.com/RookieEnough/Orion-Data): one JSON entry per app in its `apps.json`. Drawer's entry has the id `drawer`. It was added through an App Submission issue, and is changed through App Update issues. Both are read by the maintainers' workflows (`.github/workflows/app_submission.yml`, `app_update.yml` there).

## What updates by itself, and what doesn't

- **New versions need nothing.** The entry names the repository (`"githubRepo": "EnderDragonEP/Drawer"`) and `"releaseKeyword": "apk"`. The store reads the version and the APKs from Drawer's GitHub Releases, so a release made with the `release` skill shows up in the store without a request.
- **The listing does not follow the README.** Its description, screenshots, icon, name and category are copies in the store's `apps.json`, and change only through an App Update request.

So ask for an update when what the listing shows is out of date: a new or retaken screenshot that the listing should have (the `readme-pictures` skill), a feature worth naming in the description, a new icon, a rename.

## See what the listing says now

```bash
gh api repos/RookieEnough/Orion-Data/contents/apps.json -H "Accept: application/vnd.github.raw" > <scratch>/orion_apps.json
python3 -c "import json,sys; print(json.dumps([a for a in json.load(open(sys.argv[1], encoding='utf-8')) if a['id'] == 'drawer'], indent=2, ensure_ascii=False))" <scratch>/orion_apps.json
```

And what requests are open or were made before:

```bash
gh issue list -R RookieEnough/Orion-Data --state all --search "in:title Drawer" --json number,title,state,url
```

Do not open a new request while one for Drawer is still open: add to that one instead (below).

## The request

An issue at https://github.com/RookieEnough/Orion-Data/issues/new:

- **Title**: `App Update - Drawer (Android)`. The workflow only picks up issues whose title has "App Update" in it.
- **Body**: a sentence or two for the maintainer on what changes and why, then one fenced `json` block: a list with one object, which has `"id": "drawer"` and `"githubRepo": "EnderDragonEP/Drawer"` (how the entry is found), `"name": "Drawer"`, and only the fields that change. The workflow merges those fields into the entry; what is not in the block stays as it is.

The fields an entry has: `description`, `screenshots` (a list of image URLs), `icon` (an image URL), `name`, `category`, `author`, `officialSite`, `repoUrl`, `packageName` (`dev.ender.drawer`). There is no banner field: the tall banner (`.asset/banner-vertical.png`, `python3 tool/make_banner.py --vertical`) goes first among the screenshots, where it is the listing's first picture.

````markdown
### App Update Request

Please update the description and screenshots of Drawer (id `drawer`). <What changed, in a sentence.> Version and APKs already update from GitHub Releases.

```json
[
  {
    "id": "drawer",
    "name": "Drawer",
    "githubRepo": "EnderDragonEP/Drawer",
    "description": "<What Drawer is and does, for someone browsing a store: a short paragraph.>",
    "screenshots": [
      "https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/.asset/banner-vertical.png",
      "https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/.asset/screenshot-lens.png"
    ]
  }
]
```
````

Writing it:

- **Image URLs** are `https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/<path>`, so the pictures must be pushed to `main` first. Open each URL (or `curl -sI <url>` for a 200) before the request goes in: the first submission was sent back once for screenshot links that did not resolve.
- **The JSON must parse**: check it with `python3 -c "import json,sys; json.load(sys.stdin)"` before posting.
- **The description** is for someone browsing a store, as README's opening is: what Drawer does for them, then what sets it apart (works with any launcher, the glass, the languages, no internet access). A short paragraph, plain text, no Markdown.
- **The screenshots** go in the order a visitor should see them: the tall banner, then the README's screenshots as its tables order them.

## Who sends it

The issue is posted under the user's GitHub account, in someone else's repository: it is theirs to send. Write the body and give it to them to paste; open it with `gh issue create -R RookieEnough/Orion-Data` only when they ask for that in so many words.

## After

- A maintainer reviews it, and labels it "approved"; a batch run then changes the entry and comments on the issue. That can take days.
- Asked for a fix, or with something to add while it is open: post a comment with a new, whole JSON block. The workflow uses the newest JSON block in the comments, in place of the issue's.
- Once it is applied, check the entry again as above.
