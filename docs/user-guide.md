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

The shelves cover the whole screen. A click on an empty place closes them. They also open when the pointer rests at the top edge of the screen. ⌘-click and ⇧-click select several cards. A right click on a card opens the same menu as ⌘K. ⌘Z takes back a change.

Drag a card along its line to move it; the blue bar shows where it goes. Pinned cards stay in front, and new copies still come first. Drag cards to another app or to the desktop to put them there: the shelves fade as soon as you leave the line. If several cards are selected, all of them go along, and each picture becomes its own file. These files are **not** encrypted.

## Library

Open it from the menu bar. Select a record to give it a name, a note, tags or a folder. Deleted records stay in the trash for 30 days. Exported files are **not** encrypted.

A record that is not pinned, tagged or in a folder moves to the trash after 7 days. Settings > Capture changes this for each kind.

## Pictures and screenshots

**Mark Up or Crop** saves a new picture. What you cover is gone from the new one but is still in the original, so delete the original if it shows a secret.

In Settings > Capture you can choose the folder where macOS puts screenshots. Only new screenshots are read. Your files are never changed or deleted.

On the shelves your copies hang on a line. A red peg marks a pinned card. The desktop stays visible behind them. To get a panel behind the cards, switch off **See-through background** in Settings > General. The panel is always there when macOS is set to reduce transparency.

## Privacy

Settings > Privacy has the checks for sensitive data, your own rules, ignored apps, the lock and **Erase Everything**, which also destroys the key.

## If something is not saved

Open the menu of the app: it shows why the last copy was not saved. While an app uses secure input, such as a password field, nothing is saved. The Event Log shows more and never contains your content.

## Update

There is no automatic update. Quit the app and replace it with the new one. What you saved stays.

After every update macOS asks for your login password, so that the new version may use the key. The app is not signed with a paid Apple certificate, so macOS takes each version for a different app. Choose **Always Allow**. If you refuse, nothing is deleted, but the app cannot open what you saved until you allow it. Be careful if this question appears when you did not install or update the app.

## Remove

1. Choose Settings > Privacy > **Erase Everything**. This deletes what you saved and the key.
2. Switch off **Open when you log in**, if it is on, and quit the app.
3. Move the app from Applications to the Trash.
