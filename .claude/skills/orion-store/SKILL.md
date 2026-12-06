---
name: orion-store
description: "How Drawer is listed in Orion Store (a third-party Android app store whose catalogue is the RookieEnough/Orion-Data repository on GitHub), and how to ask for its listing to be changed: an App Update issue for each field that changes, with the current and suggested value and a small JSON payload. Use when Drawer's description, screenshots, icon or name in Orion Store should change, after new README pictures or a release that changes what the listing says, or when asked how to update the store listing."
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

A request changes one field. While one for a field is open, change that one (below) rather than open another for the same field.

## The request

One issue at https://github.com/RookieEnough/Orion-Data/issues/new for each field that changes, in the layout the store's own requests have (#4080 there is one that went through):

- **Title**: `App Update - Drawer (Android)`. The workflow only picks up issues whose title has "App Update" in it.
- **Body**: the app's id and platform, the field and its current value (from `apps.json`, above), the suggested value, a reason for the maintainer, and the payload: one fenced `json` object with `"id": "drawer"`, `"platform": "Android"` and that field alone. The workflow merges it into Drawer's entry; what is not in it stays as it is.

Not `githubRepo` or `name` in the payload to say which app it is: the id does that, and the maintainers' automatic check flags any field it cannot check ("githubRepo: no automatic check; needs human review"), which holds the request up. Image URLs it checks: on a request with screenshots, a description and `githubRepo`, it flagged only the last two. A field it can't check, such as `description`, waits for a person: that is why each field goes in a request of its own, so that the others are not held up by it.

The fields an entry has: `description`, `screenshots` (a list of image URLs), `icon` (an image URL), `name`, `category`, `author`, `officialSite`, `repoUrl`, `packageName` (`dev.ender.drawer`). There is no banner field: the tall banner (`.asset/banner-vertical.png`, `python3 tool/make_banner.py --vertical`) goes first among the screenshots, where it is the listing's first picture.

For the screenshots:

````markdown
### App Update Request

- App ID: `drawer`
- Platform: **Android**
- Field: **Screenshot URLs**
- Current value: <the URLs in apps.json, one to a line>

### Suggested value
```text
https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/.asset/banner-vertical.png
https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/.asset/screenshot-lens.png
<…one to a line>
```

### Reason
<What changed, in a sentence or two, for the maintainer.>

### Automation payload
```json
{
  "id": "drawer",
  "platform": "Android",
  "screenshots": ["https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/.asset/banner-vertical.png","<…>"]
}
```
````

For another field, the same with its own name (**Description**, **Icon URL**…), its current and suggested value, and that field in the payload (`"description": "…"`).

Writing it:

- **Image URLs** are `https://raw.githubusercontent.com/EnderDragonEP/Drawer/main/<path>`, so the pictures must be pushed to `main` first. Check each gives a 200 (`curl -s -o /dev/null -w '%{http_code}' <url>`) before the request goes in: the first submission was sent back once for screenshot links that did not resolve.
- **The payload must parse**: check it with `python3 -c "import json,sys; json.load(sys.stdin)"` before posting.
- **The description** is for someone browsing a store, as README's opening is: what Drawer does for them, then what sets it apart (works with any launcher, the glass, the languages, no internet access). A short paragraph, plain text, no Markdown.
- **The screenshots** go in the order a visitor should see them: the tall banner, then the README's screenshots as its tables order them.

## Who sends it

The issue is posted under the user's GitHub account, in someone else's repository: it is theirs to send. Write the body and give it to them to paste; open it with `gh issue create -R RookieEnough/Orion-Data` only when they ask for that in so many words.

## After

- The automatic check comments on the issue first: what it could verify, and what needs a person or a fix. Then a maintainer labels it "approved", and a batch run changes the entry and comments again. That can take days.
- To change a request while it is open: edit its body, or post a comment with the new payload. The workflow uses the newest JSON block in the comments in place of the body's, so once a payload is in a comment, a later change goes in a comment too.
- Once it is applied, check the entry again as above.
