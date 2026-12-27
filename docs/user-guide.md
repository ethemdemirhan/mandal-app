# User guide

**English** · [Türkçe](tr/user-guide.md)

## Install

1. Open the disk image and drag the app to Applications.
2. Open it. macOS stops it, because it is not notarized by Apple.
3. If you trust the source, open System Settings > Privacy & Security and choose **Open Anyway**.

To check the download first, run `shasum -a 256 <file>` and compare the result with the published checksum.

## Start

The app lives in the menu bar. The first window asks what may be saved. Nothing is saved before that. Pictures wait until macOS has prepared text recognition, which can take a few minutes the first time.

## Shelves

| Key | Does |
|---|---|
| ⌃⌥V | Open or close. Can be changed in Settings |
| Type | Search |
| Arrow keys | Move |
| Enter | Copy and close. Then paste with ⌘V |
| Space | Preview |
| ⌘K | Everything else: pin, folder, tags, mark up, delete, Library |
| Esc | Back or close |

The shelves also open when the pointer rests at the top edge of the screen. ⌘-click and ⇧-click select several cards. ⌘Z takes back a change.

## Library

Open it from the menu bar. Select a record to give it a name, a note, tags or a folder. Deleted records stay in the trash for 30 days. Exported files are **not** encrypted.

A record that is not pinned, tagged or in a folder moves to the trash after 7 days. Settings > Capture changes this for each kind.

## Pictures and screenshots

**Mark Up or Crop** saves a new picture. What you cover is gone from the new one but is still in the original, so delete the original if it shows a secret.

In Settings > Capture you can choose the folder where macOS puts screenshots. Only new screenshots are read. Your files are never changed or deleted.

## Privacy

Settings > Privacy has the checks for sensitive data, your own rules, ignored apps, the lock and **Erase Everything**, which also destroys the key.

## If something is not saved

Open the menu of the app: it shows why the last copy was not saved. While an app uses secure input, such as a password field, nothing is saved. The Event Log shows more and never contains your content.

## Update

There is no automatic update. Quit the app and replace it with the new one. macOS may ask once for access to the key, because the app is not signed with a paid Apple certificate. This was not tested yet.
